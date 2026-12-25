import Foundation

enum BarkError: LocalizedError {
    case invalidConfiguration
    case badStatus(Int, String)
    case network(Error)

    var errorDescription: String? {
        switch self {
        case .invalidConfiguration:
            return "请先填写正确的 Bark 服务器地址和 Device Key"
        case .badStatus(let code, let detail):
            return "Bark 返回异常 (\(code)): \(detail)"
        case .network(let err):
            return "网络请求失败: \(err.localizedDescription)"
        }
    }
}

final class BarkClient {
    static let shared = BarkClient()
    private let session: URLSession

    private init() {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 8
        config.timeoutIntervalForResource = 10
        session = URLSession(configuration: config)
    }

    func sendPush(
        settings: AppSettings,
        title: String,
        body: String,
        clickURL: String? = nil,
        completion: ((Result<Void, BarkError>) -> Void)? = nil
    ) {
        let server = settings.barkServerURL.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let key = settings.barkKey.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !server.isEmpty, !key.isEmpty, let endpoint = URL(string: "\(server)/push") else {
            completion?(.failure(.invalidConfiguration))
            return
        }

        var payload: [String: Any] = [
            "device_key": key,
            "title": title,
            "body": body,
            "group": "EyeBreak",
            "level": settings.barkLevel.rawValue
        ]
        if !settings.barkSound.trimmingCharacters(in: .whitespaces).isEmpty {
            payload["sound"] = settings.barkSound.trimmingCharacters(in: .whitespaces)
        }
        if let clickURL, !clickURL.isEmpty {
            payload["url"] = clickURL
        }

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONSerialization.data(withJSONObject: payload)

        session.dataTask(with: request) { data, response, error in
            if let error {
                DispatchQueue.main.async {
                    completion?(.failure(.network(error)))
                }
                return
            }
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            if (200..<300).contains(status) {
                DispatchQueue.main.async {
                    completion?(.success(()))
                }
            } else {
                let text = data.flatMap { String(data: $0, encoding: .utf8) } ?? ""
                DispatchQueue.main.async {
                    completion?(.failure(.badStatus(status, String(text.prefix(120)))))
                }
            }
        }.resume()
    }
}
