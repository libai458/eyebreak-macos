import CryptoKit
import Foundation
import Network

struct ConnectedClientInfo: Identifiable, Equatable {
    var id: UUID
    var remoteAddress: String
    var connectedAt: Date
    var kind: String // "WebSocket"
}

/// Lightweight built-in HTTP/1.1 + RFC 6455 WebSocket server with Bonjour advertisement.
/// Serves the embedded iPhone PWA and streams real-time state updates with zero dependencies.
final class LocalSyncServer {
    private let queue = DispatchQueue(label: "com.eyebreak.syncserver", qos: .userInitiated)
    private var listener: NWListener?
    private var currentPort: Int = 8765
    private var requireToken: Bool = true
    private var authToken: String = ""

    private var wsClients: [UUID: WebSocketSession] = [:]
    private var latestSnapshotData: Data = Data("{}".utf8)
    private var pwaIconData: Data?

    var onAction: ((String, [String: Any]?) -> Void)?
    var onClientsChanged: (([ConnectedClientInfo]) -> Void)?
    var onServerError: ((String?) -> Void)?
    var statsExportCSVProvider: (() -> String)?

    private(set) var isRunning: Bool = false

    init() {
        loadPWAIcon()
    }

    private func loadPWAIcon() {
        if let url = Bundle.main.url(forResource: "pwa-icon", withExtension: "png"),
           let data = try? Data(contentsOf: url) {
            pwaIconData = data
        }
    }

    func updateAuth(requireToken: Bool, token: String) {
        queue.async {
            self.requireToken = requireToken
            self.authToken = token
        }
    }

    func start(port: Int, requireToken: Bool, token: String) {
        queue.async { [weak self] in
            guard let self else { return }
            self.requireToken = requireToken
            self.authToken = token
            if self.isRunning && self.currentPort == port {
                return
            }
            self.stopInternal()
            self.currentPort = max(1024, min(65535, port))

            guard let nwPort = NWEndpoint.Port(rawValue: UInt16(self.currentPort)) else {
                self.notifyError("无效端口: \(self.currentPort)")
                return
            }

            do {
                let params = NWParameters.tcp
                params.allowLocalEndpointReuse = true
                let listener = try NWListener(using: params, on: nwPort)
                listener.service = NWListener.Service(name: Host.current().localizedName ?? "EyeBreak", type: "_eyebreak._tcp")

                listener.stateUpdateHandler = { [weak self] state in
                    guard let self else { return }
                    switch state {
                    case .ready:
                        self.isRunning = true
                        self.notifyError(nil)
                    case .failed(let error):
                        self.isRunning = false
                        self.notifyError("同步服务启动失败: \(error.localizedDescription)")
                    case .cancelled:
                        self.isRunning = false
                    default:
                        break
                    }
                }

                listener.newConnectionHandler = { [weak self] conn in
                    self?.handleNewConnection(conn)
                }

                self.listener = listener
                listener.start(queue: self.queue)
            } catch {
                self.isRunning = false
                self.notifyError("无法监听端口 \(self.currentPort): \(error.localizedDescription)")
            }
        }
    }

    func stop() {
        queue.async {
            self.stopInternal()
        }
    }

    private func stopInternal() {
        listener?.cancel()
        listener = nil
        isRunning = false
        for session in wsClients.values {
            session.close()
        }
        wsClients.removeAll()
        notifyClientsChanged()
    }

    func broadcast(snapshot: SyncSnapshot) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(snapshot) else { return }

        queue.async {
            self.latestSnapshotData = data
            let deadIDs = self.wsClients.compactMap { id, session -> UUID? in
                session.sendText(data) ? nil : id
            }
            if !deadIDs.isEmpty {
                for id in deadIDs {
                    self.wsClients[id]?.close()
                    self.wsClients.removeValue(forKey: id)
                }
                self.notifyClientsChanged()
            }
        }
    }

    // MARK: - HTTP Handling

    private func handleNewConnection(_ conn: NWConnection) {
        conn.start(queue: queue)
        receiveHTTPRequest(on: conn, buffer: Data())
    }

    private func receiveHTTPRequest(on conn: NWConnection, buffer: Data) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            if error != nil || (isComplete && (data == nil || data!.isEmpty)) {
                conn.cancel()
                return
            }

            var buf = buffer
            if let data { buf.append(data) }

            guard let headerEndRange = buf.range(of: Data("\r\n\r\n".utf8)) else {
                if buf.count > 65536 {
                    self.sendHTTP(on: conn, status: "400 Bad Request", contentType: "text/plain", body: Data("Header too large".utf8))
                    return
                }
                self.receiveHTTPRequest(on: conn, buffer: buf)
                return
            }

            let headerData = buf[..<headerEndRange.lowerBound]
            guard let headerText = String(data: headerData, encoding: .utf8) else {
                conn.cancel()
                return
            }

            let lines = headerText.components(separatedBy: "\r\n")
            guard let requestLine = lines.first else {
                conn.cancel()
                return
            }
            let parts = requestLine.split(separator: " ")
            guard parts.count >= 2 else {
                conn.cancel()
                return
            }

            let method = String(parts[0])
            let rawTarget = String(parts[1])

            var headers: [String: String] = [:]
            for line in lines.dropFirst() {
                if let colon = line.firstIndex(of: ":") {
                    let k = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
                    let v = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
                    headers[k] = v
                }
            }

            let contentLength = Int(headers["content-length"] ?? "0") ?? 0
            let bodyStart = headerEndRange.upperBound
            let bodyAlready = buf.count - bodyStart
            if bodyAlready < contentLength && contentLength <= 262_144 {
                self.receiveHTTPRequest(on: conn, buffer: buf)
                return
            }

            let bodyData = buf.subdata(in: bodyStart..<min(buf.count, bodyStart + contentLength))
            self.routeRequest(conn: conn, method: method, rawTarget: rawTarget, headers: headers, body: bodyData)
        }
    }

    private func routeRequest(conn: NWConnection, method: String, rawTarget: String, headers: [String: String], body: Data) {
        let comps = URLComponents(string: "http://localhost\(rawTarget)")
        let path = comps?.path ?? rawTarget
        let queryToken = comps?.queryItems?.first(where: { $0.name == "token" })?.value
        let headerToken = headers["x-eyebreak-token"]
        let providedToken = headerToken ?? queryToken
        let isLocal = isLoopbackConnection(conn)

        // CORS preflight
        if method == "OPTIONS" {
            sendHTTP(on: conn, status: "204 No Content", contentType: "text/plain", body: Data())
            return
        }

        // Public PWA static routes
        switch (method, path) {
        case ("GET", "/"), ("GET", "/index.html"):
            sendHTTP(on: conn, status: "200 OK", contentType: "text/html; charset=utf-8", body: Data(PWAWebApp.indexHTML.utf8))
            return
        case ("GET", "/manifest.json"):
            sendHTTP(on: conn, status: "200 OK", contentType: "application/manifest+json; charset=utf-8", body: Data(PWAWebApp.manifestJSON.utf8))
            return
        case ("GET", "/sw.js"):
            sendHTTP(on: conn, status: "200 OK", contentType: "application/javascript; charset=utf-8", body: Data(PWAWebApp.serviceWorkerJS.utf8))
            return
        case ("GET", "/icon.png"), ("GET", "/apple-touch-icon.png"):
            if let icon = pwaIconData {
                sendHTTP(on: conn, status: "200 OK", contentType: "image/png", body: icon, cacheControl: "public, max-age=3600")
            } else {
                sendHTTP(on: conn, status: "200 OK", contentType: "image/svg+xml; charset=utf-8", body: Data(PWAWebApp.fallbackIconSVG.utf8))
            }
            return
        case ("GET", "/favicon.ico"):
            sendHTTP(on: conn, status: "204 No Content", contentType: "image/x-icon", body: Data())
            return
        case ("GET", "/api/ping"):
            let pong = Data("{\"ok\":true,\"service\":\"EyeBreak\"}".utf8)
            sendHTTP(on: conn, status: "200 OK", contentType: "application/json; charset=utf-8", body: pong)
            return
        default:
            break
        }

        // Authenticated routes
        if requireToken && !authToken.isEmpty && !isLocal && providedToken != authToken {
            let err = Data("{\"error\":\"unauthorized\",\"message\":\"配对口令无效或已更新，请重新扫描 Mac 上的二维码\"}".utf8)
            sendHTTP(on: conn, status: "401 Unauthorized", contentType: "application/json; charset=utf-8", body: err)
            return
        }

        if method == "GET" && path == "/ws" {
            if let upgrade = headers["upgrade"], upgrade.lowercased() == "websocket",
               let wsKey = headers["sec-websocket-key"] {
                upgradeToWebSocket(conn: conn, key: wsKey)
            } else {
                sendHTTP(on: conn, status: "400 Bad Request", contentType: "text/plain", body: Data("Expected WebSocket upgrade".utf8))
            }
            return
        }

        if method == "GET" && path == "/api/state" {
            sendHTTP(on: conn, status: "200 OK", contentType: "application/json; charset=utf-8", body: latestSnapshotData)
            return
        }

        if method == "GET" && path == "/api/export.csv" {
            let csv = statsExportCSVProvider?() ?? ""
            sendHTTP(
                on: conn,
                status: "200 OK",
                contentType: "text/csv; charset=utf-8",
                body: Data(csv.utf8),
                extraHeaders: ["Content-Disposition": "attachment; filename=\"eyebreak-stats.csv\""]
            )
            return
        }

        if method == "POST" && path == "/api/action" {
            guard let json = try? JSONSerialization.jsonObject(with: body) as? [String: Any],
                  let action = json["action"] as? String else {
                sendHTTP(on: conn, status: "400 Bad Request", contentType: "application/json; charset=utf-8", body: Data("{\"error\":\"invalid_payload\"}".utf8))
                return
            }
            DispatchQueue.main.async { [weak self] in
                self?.onAction?(action, json)
            }
            sendHTTP(on: conn, status: "200 OK", contentType: "application/json; charset=utf-8", body: Data("{\"ok\":true}".utf8))
            return
        }

        sendHTTP(on: conn, status: "404 Not Found", contentType: "application/json; charset=utf-8", body: Data("{\"error\":\"not_found\"}".utf8))
    }

    private func sendHTTP(
        on conn: NWConnection,
        status: String,
        contentType: String,
        body: Data,
        cacheControl: String = "no-store",
        extraHeaders: [String: String] = [:]
    ) {
        var header = "HTTP/1.1 \(status)\r\n"
        header += "Content-Type: \(contentType)\r\n"
        header += "Content-Length: \(body.count)\r\n"
        header += "Cache-Control: \(cacheControl)\r\n"
        header += "Access-Control-Allow-Origin: *\r\n"
        header += "Access-Control-Allow-Headers: Content-Type, X-EyeBreak-Token\r\n"
        header += "Access-Control-Allow-Methods: GET, POST, OPTIONS\r\n"
        header += "Connection: close\r\n"
        for (k, v) in extraHeaders {
            header += "\(k): \(v)\r\n"
        }
        header += "\r\n"

        var response = Data(header.utf8)
        response.append(body)
        conn.send(content: response, completion: .contentProcessed { _ in
            conn.cancel()
        })
    }

    private func upgradeToWebSocket(conn: NWConnection, key: String) {
        let magic = key.trimmingCharacters(in: .whitespaces) + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"
        let digest = Insecure.SHA1.hash(data: Data(magic.utf8))
        let accept = Data(digest).base64EncodedString()

        let handshake = "HTTP/1.1 101 Switching Protocols\r\n"
            + "Upgrade: websocket\r\n"
            + "Connection: Upgrade\r\n"
            + "Sec-WebSocket-Accept: \(accept)\r\n"
            + "\r\n"

        let sessionID = UUID()
        let remoteStr = endpointDescription(conn.endpoint)
        let session = WebSocketSession(id: sessionID, connection: conn, remoteAddress: remoteStr, queue: queue)

        session.onTextMessage = { [weak self] text in
            guard let data = text.data(using: .utf8),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let action = json["action"] as? String else { return }
            DispatchQueue.main.async {
                self?.onAction?(action, json)
            }
        }

        session.onClosed = { [weak self] id in
            guard let self else { return }
            self.wsClients.removeValue(forKey: id)
            self.notifyClientsChanged()
        }

        conn.send(content: Data(handshake.utf8), completion: .contentProcessed { [weak self] error in
            guard let self else { return }
            if error != nil {
                conn.cancel()
                return
            }
            self.wsClients[sessionID] = session
            self.notifyClientsChanged()
            _ = session.sendText(self.latestSnapshotData)
            session.startReceiving()
        })
    }

    private func isLoopbackConnection(_ conn: NWConnection) -> Bool {
        if case let .hostPort(host, _) = conn.endpoint {
            let s = "\(host)"
            return s == "127.0.0.1" || s == "::1" || s.contains("localhost") || s.contains("::ffff:127.0.0.1")
        }
        return false
    }

    private func endpointDescription(_ endpoint: NWEndpoint) -> String {
        if case let .hostPort(host, _) = endpoint {
            let raw = "\(host)"
            return raw.replacingOccurrences(of: "::ffff:", with: "")
        }
        return "iPhone"
    }

    private func notifyClientsChanged() {
        let list = wsClients.values
            .map { ConnectedClientInfo(id: $0.id, remoteAddress: $0.remoteAddress, connectedAt: $0.connectedAt, kind: "WebSocket") }
            .sorted { $0.connectedAt < $1.connectedAt }
        DispatchQueue.main.async { [weak self] in
            self?.onClientsChanged?(list)
        }
    }

    private func notifyError(_ message: String?) {
        DispatchQueue.main.async { [weak self] in
            self?.onServerError?(message)
        }
    }
}

// MARK: - RFC 6455 Minimal WebSocket Session

private final class WebSocketSession {
    let id: UUID
    let remoteAddress: String
    let connectedAt = Date()
    private let connection: NWConnection
    private let queue: DispatchQueue
    private var buffer = Data()
    private var isClosed = false

    var onTextMessage: ((String) -> Void)?
    var onClosed: ((UUID) -> Void)?

    init(id: UUID, connection: NWConnection, remoteAddress: String, queue: DispatchQueue) {
        self.id = id
        self.connection = connection
        self.remoteAddress = remoteAddress
        self.queue = queue
    }

    func startReceiving() {
        readNext()
    }

    private func readNext() {
        guard !isClosed else { return }
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, isComplete, error in
            guard let self, !self.isClosed else { return }
            if error != nil {
                self.terminate()
                return
            }
            if let data, !data.isEmpty {
                self.buffer.append(data)
                self.parseFrames()
            }
            if isComplete {
                self.terminate()
            } else {
                self.readNext()
            }
        }
    }

    private func parseFrames() {
        while buffer.count >= 2 {
            let b0 = buffer[buffer.startIndex]
            let b1 = buffer[buffer.startIndex + 1]
            let opcode = b0 & 0x0F
            let masked = (b1 & 0x80) != 0
            var payloadLen = UInt64(b1 & 0x7F)
            var headerLen = 2

            if payloadLen == 126 {
                guard buffer.count >= 4 else { return }
                let hi = UInt64(buffer[buffer.startIndex + 2])
                let lo = UInt64(buffer[buffer.startIndex + 3])
                payloadLen = (hi << 8) | lo
                headerLen = 4
            } else if payloadLen == 127 {
                guard buffer.count >= 10 else { return }
                var val: UInt64 = 0
                for i in 0..<8 {
                    val = (val << 8) | UInt64(buffer[buffer.startIndex + 2 + i])
                }
                payloadLen = val
                headerLen = 10
            }

            let maskLen = masked ? 4 : 0
            let totalLen = headerLen + maskLen + Int(min(payloadLen, 1_048_576))
            guard buffer.count >= totalLen else { return }

            let maskStart = buffer.startIndex + headerLen
            let payloadStart = maskStart + maskLen
            var payload = Data(buffer[payloadStart..<(buffer.startIndex + totalLen)])
            if masked {
                let mask = Array(buffer[maskStart..<(maskStart + 4)])
                for i in 0..<payload.count {
                    payload[i] ^= mask[i % 4]
                }
            }
            buffer.removeFirst(totalLen)

            switch opcode {
            case 0x01: // text
                if let text = String(data: payload, encoding: .utf8) {
                    onTextMessage?(text)
                }
            case 0x08: // close
                sendFrame(opcode: 0x08, payload: Data())
                terminate()
                return
            case 0x09: // ping
                sendFrame(opcode: 0x0A, payload: payload)
            default:
                break
            }
        }
    }

    @discardableResult
    func sendText(_ data: Data) -> Bool {
        guard !isClosed else { return false }
        sendFrame(opcode: 0x01, payload: data)
        return true
    }

    private func sendFrame(opcode: UInt8, payload: Data) {
        var frame = Data()
        frame.append(0x80 | opcode) // FIN = 1
        let len = payload.count
        if len < 126 {
            frame.append(UInt8(len))
        } else if len <= 65535 {
            frame.append(126)
            frame.append(UInt8((len >> 8) & 0xFF))
            frame.append(UInt8(len & 0xFF))
        } else {
            frame.append(127)
            let len64 = UInt64(len)
            for shift in stride(from: 56, through: 0, by: -8) {
                frame.append(UInt8((len64 >> shift) & 0xFF))
            }
        }
        frame.append(payload)
        connection.send(content: frame, completion: .contentProcessed { [weak self] error in
            if error != nil {
                self?.terminate()
            }
        })
    }

    func close() {
        guard !isClosed else { return }
        isClosed = true
        connection.cancel()
    }

    private func terminate() {
        guard !isClosed else { return }
        isClosed = true
        connection.cancel()
        onClosed?(id)
    }
}
