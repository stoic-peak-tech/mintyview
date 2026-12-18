import Foundation
import Network
import Darwin

/// Tiny LAN web server so you can enter the HA address + token from a phone or computer
/// (where pasting works) instead of typing with the Siri remote. Protected by a PIN shown on the TV.
final class PairingServer: ObservableObject {
    @Published private(set) var address: String?
    @Published private(set) var pin: String = PairingServer.makePIN()
    var onCredentials: ((String, String) -> Void)?

    private var listener: NWListener?

    private static func makePIN() -> String { String(format: "%04d", Int.random(in: 0...9999)) }

    func start() {
        stop()
        pin = Self.makePIN()
        guard let l = try? NWListener(using: .tcp) else { return }
        l.stateUpdateHandler = { [weak self, weak l] state in
            guard case .ready = state, let port = l?.port?.rawValue else { return }
            DispatchQueue.main.async {
                if let ip = Self.localIPAddress() { self?.address = "http://\(ip):\(port)" }
            }
        }
        l.newConnectionHandler = { [weak self] conn in self?.handle(conn) }
        l.start(queue: .main)
        listener = l
    }

    func stop() {
        listener?.cancel()
        listener = nil
        address = nil
    }

    // MARK: - HTTP

    private struct Request {
        let method: String
        let body: String
    }

    private func handle(_ conn: NWConnection) {
        conn.start(queue: .main)
        read(conn, buffer: Data())
    }

    private func read(_ conn: NWConnection, buffer: Data) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, isComplete, error in
            guard let self else { conn.cancel(); return }
            var buf = buffer
            if let data { buf.append(data) }
            if let req = Self.parse(buf) {
                self.respond(to: req, on: conn)
                return
            }
            if isComplete || error != nil || buf.count > 100_000 {
                conn.cancel()
                return
            }
            self.read(conn, buffer: buf)
        }
    }

    private static func parse(_ buf: Data) -> Request? {
        guard let sep = buf.range(of: Data("\r\n\r\n".utf8)),
              let header = String(data: buf[..<sep.lowerBound], encoding: .utf8) else { return nil }
        let method = header.split(separator: " ").first.map(String.init) ?? "GET"
        var length = 0
        for line in header.components(separatedBy: "\r\n") where line.lowercased().hasPrefix("content-length:") {
            length = Int(line.dropFirst("content-length:".count).trimmingCharacters(in: .whitespaces)) ?? 0
        }
        let body = buf[sep.upperBound...]
        if method == "POST" && body.count < length { return nil }
        return Request(method: method, body: String(data: body, encoding: .utf8) ?? "")
    }

    private func respond(to req: Request, on conn: NWConnection) {
        guard req.method == "POST" else {
            send(Self.page(message: nil), status: "200 OK", on: conn)
            return
        }
        var comps = URLComponents()
        comps.query = req.body.replacingOccurrences(of: "+", with: " ")
        var fields: [String: String] = [:]
        for item in comps.queryItems ?? [] { fields[item.name] = item.value ?? "" }

        let url = (fields["url"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let token = (fields["token"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard fields["pin"] == pin else {
            send(Self.page(message: "Wrong PIN. Check the number on your TV."), status: "403 Forbidden", on: conn)
            return
        }
        guard !url.isEmpty, !token.isEmpty else {
            send(Self.page(message: "Enter both the address and the token."), status: "400 Bad Request", on: conn)
            return
        }
        send(Self.page(message: "Sent! Minty View is connecting. You can close this page.", done: true),
             status: "200 OK", on: conn)
        onCredentials?(url, token)
    }

    private func send(_ html: String, status: String, on conn: NWConnection) {
        let head = "HTTP/1.1 \(status)\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: \(html.utf8.count)\r\nConnection: close\r\n\r\n"
        conn.send(content: Data((head + html).utf8), completion: .contentProcessed { _ in conn.cancel() })
    }

    private static func page(message: String?, done: Bool = false) -> String {
        let note = message.map { "<p class=\"note\">\($0)</p>" } ?? ""
        let form = done ? "" : """
        <form method="POST">
          <label>Home Assistant address</label>
          <input name="url" placeholder="https://ha.example.com or http://192.168.1.10:8123" autocapitalize="off" autocorrect="off">
          <label>Long-lived access token</label>
          <textarea name="token" rows="6" autocapitalize="off" autocorrect="off"></textarea>
          <label>PIN shown on your TV</label>
          <input name="pin" inputmode="numeric" maxlength="4">
          <button type="submit">Connect</button>
        </form>
        """
        return """
        <!doctype html><html><head><meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <title>Minty View</title>
        <style>
          body{font-family:-apple-system,system-ui,sans-serif;background:#14181c;color:#eee;max-width:520px;margin:40px auto;padding:0 20px}
          h1{font-weight:300} label{display:block;margin:18px 0 6px;color:#9aa}
          input,textarea{width:100%;box-sizing:border-box;padding:12px;border-radius:10px;border:1px solid #333;background:#1d2227;color:#eee;font-size:16px}
          button{margin-top:24px;width:100%;padding:14px;border:0;border-radius:10px;background:#5cdcb3;color:#06281d;font-size:17px;font-weight:600}
          .note{background:#1d2227;border-left:4px solid #5cdcb3;padding:12px;border-radius:6px}
        </style></head><body>
        <h1>Minty View</h1>\(note)\(form)</body></html>
        """
    }

    // MARK: - Network helpers

    static func localIPAddress() -> String? {
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0 else { return nil }
        defer { freeifaddrs(ifaddr) }
        var ptr = ifaddr
        while let p = ptr {
            let i = p.pointee
            if let addr = i.ifa_addr, addr.pointee.sa_family == UInt8(AF_INET),
               String(cString: i.ifa_name).hasPrefix("en") {
                var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                getnameinfo(addr, socklen_t(addr.pointee.sa_len), &host, socklen_t(host.count),
                            nil, 0, NI_NUMERICHOST)
                return String(cString: host)
            }
            ptr = i.ifa_next
        }
        return nil
    }
}
