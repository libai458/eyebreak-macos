import Foundation
import Darwin

struct LANAddress: Identifiable, Hashable {
    var interface: String
    var ip: String
    var id: String { "\(interface):\(ip)" }
}

enum NetworkInfo {
    /// Returns active non-loopback IPv4 addresses (prioritizing en0/Wi-Fi).
    static func lanIPv4Addresses() -> [LANAddress] {
        var results: [LANAddress] = []
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let firstAddr = ifaddr else {
            return []
        }
        defer { freeifaddrs(ifaddr) }

        for ptr in sequence(first: firstAddr, next: { $0.pointee.ifa_next }) {
            let flags = Int32(ptr.pointee.ifa_flags)
            let isUp = (flags & (IFF_UP | IFF_RUNNING)) == (IFF_UP | IFF_RUNNING)
            let isLoopback = (flags & IFF_LOOPBACK) != 0
            guard isUp && !isLoopback, let addr = ptr.pointee.ifa_addr else { continue }
            guard addr.pointee.sa_family == UInt8(AF_INET) else { continue }

            let name = String(cString: ptr.pointee.ifa_name)
            // Skip bridge/awdl/utun unless no physical interface exists
            if name.hasPrefix("utun") || name.hasPrefix("awdl") || name.hasPrefix("llw") {
                continue
            }

            var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            let status = getnameinfo(
                addr,
                socklen_t(addr.pointee.sa_len),
                &hostname,
                socklen_t(hostname.count),
                nil,
                0,
                NI_NUMERICHOST
            )
            if status == 0 {
                let ip = String(cString: hostname)
                if !ip.hasPrefix("169.254.") {
                    results.append(LANAddress(interface: name, ip: ip))
                }
            }
        }

        return results.sorted { a, b in
            if a.interface == "en0" && b.interface != "en0" { return true }
            if b.interface == "en0" && a.interface != "en0" { return false }
            return a.interface < b.interface
        }
    }

    static func primaryURL(settings: AppSettings) -> String {
        let host = lanIPv4Addresses().first?.ip ?? "127.0.0.1"
        if settings.syncRequireToken && !settings.syncToken.isEmpty {
            return "http://\(host):\(settings.syncPort)/?token=\(settings.syncToken)"
        }
        return "http://\(host):\(settings.syncPort)/"
    }

    static func bonjourURL(settings: AppSettings) -> String {
        let rawHost = ProcessInfo.processInfo.hostName
        let host = rawHost.hasSuffix(".local") ? rawHost : "\(rawHost).local"
        if settings.syncRequireToken && !settings.syncToken.isEmpty {
            return "http://\(host):\(settings.syncPort)/?token=\(settings.syncToken)"
        }
        return "http://\(host):\(settings.syncPort)/"
    }
}
