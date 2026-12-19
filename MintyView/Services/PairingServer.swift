import Foundation
import Network
import Darwin

/// Tiny LAN web server so you can enter the HA address + token from a phone or computer
/// (where pasting works) instead of typing with the Siri remote. Protected by a PIN shown on the TV.
final class PairingServer: ObservableObject {
    @Published private(set) var address: String?
    @Published private(set) var pin: String = PairingServer.makePIN()
    /// Called with (address, token, away address). Tests and saves the details; returns a message if they don't work, or nil on success.
    var onCredentials: (@MainActor (String, String, String) async -> String?)?
    /// When true the page only asks for the away address (used from Settings, where the token is already saved).
    var awayOnly = false
    var onAway: ((String) -> Void)?

    private var listener: NWListener?
    private var failedAttempts = 0
    private var expiry: DispatchWorkItem?
    private static let maxFailedAttempts = 5
    private static let lifetime: TimeInterval = 600   // a new PIN every 10 minutes

    private static func makePIN() -> String { String(format: "%05d", Int.random(in: 0...99999)) }

    func start() {
        stop()
        pin = Self.makePIN()
        failedAttempts = 0
        let item = DispatchWorkItem { [weak self] in self?.start() }
        expiry = item
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.lifetime, execute: item)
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
        expiry?.cancel()
        expiry = nil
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
            send(Self.page(message: nil, awayOnly: awayOnly), status: "200 OK", on: conn)
            return
        }
        // Form body is application/x-www-form-urlencoded: "+" is a space, %XX is a byte.
        func decode(_ s: Substring) -> String {
            let plain = String(s).replacingOccurrences(of: "+", with: " ")
            return plain.removingPercentEncoding ?? plain
        }
        var fields: [String: String] = [:]
        for pair in req.body.split(separator: "&") {
            let kv = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            guard let key = kv.first else { continue }
            fields[decode(key)] = kv.count > 1 ? decode(kv[1]) : ""
        }

        let url = (fields["url"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let token = (fields["token"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let away = (fields["away"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard fields["pin"] == pin else {
            failedAttempts += 1
            if failedAttempts >= Self.maxFailedAttempts {
                // Too many guesses: refuse and switch to a fresh PIN.
                send(Self.page(message: "Too many wrong PINs. A new PIN is now shown on your TV.", awayOnly: awayOnly),
                     status: "429 Too Many Requests", on: conn)
                DispatchQueue.main.async { [weak self] in self?.start() }
            } else {
                send(Self.page(message: "Wrong PIN. Check the number on your TV.", awayOnly: awayOnly), status: "403 Forbidden", on: conn)
            }
            return
        }
        if let problem = ConnectionConfig.addressError(away) ?? (awayOnly ? nil : ConnectionConfig.addressError(url))
                        ?? (awayOnly ? nil : ConnectionConfig.tokenError(token)) {
            send(Self.page(message: Self.esc(problem), awayOnly: awayOnly,
                           prefill: awayOnly ? [:] : ["url": ConnectionConfig.looksLikeToken(url) ? "" : url,
                                                      "away": ConnectionConfig.looksLikeToken(away) ? "" : away,
                                                      "token": token]),
                 status: "400 Bad Request", on: conn)
            return
        }
        if awayOnly {
            guard !away.isEmpty else {
                send(Self.page(message: "Enter the away address.", awayOnly: true), status: "400 Bad Request", on: conn)
                return
            }
            send(Self.page(message: "Sent! You can close this page.", done: true, awayOnly: true), status: "200 OK", on: conn)
            onAway?(away)
            return
        }
        guard !url.isEmpty, !token.isEmpty else {
            send(Self.page(message: "Enter both the address and the token.", awayOnly: false), status: "400 Bad Request", on: conn)
            return
        }
        // Test the details first, so a typo is shown here, on the page, instead of leaving the TV on a dead dashboard.
        Task { @MainActor in
            let problem = await self.onCredentials?(url, token, away)
            if let problem {
                let shown = Self.esc(problem).replacingOccurrences(of: "\n", with: "<br>")
                self.send(Self.page(message: shown, awayOnly: false,
                                    prefill: ["url": url, "away": away, "token": token]),
                          status: "200 OK", on: conn)
            } else {
                self.send(Self.page(message: "Connected! Minty View is loading your home. You can close this page.",
                                    done: true, awayOnly: false),
                          status: "200 OK", on: conn)
            }
        }
    }

    /// Escapes text for safe use inside HTML.
    private static func esc(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;")
         .replacingOccurrences(of: "<", with: "&lt;")
         .replacingOccurrences(of: ">", with: "&gt;")
         .replacingOccurrences(of: "\"", with: "&quot;")
         .replacingOccurrences(of: "'", with: "&#39;")
    }

    private func send(_ html: String, status: String, on conn: NWConnection) {
        let head = "HTTP/1.1 \(status)\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: \(html.utf8.count)\r\nConnection: close\r\n\r\n"
        conn.send(content: Data((head + html).utf8), completion: .contentProcessed { _ in conn.cancel() })
    }

    private static func page(message: String?, done: Bool = false, awayOnly: Bool = false,
                              prefill: [String: String] = [:]) -> String {
        let fu = esc(prefill["url"] ?? "")
        let fa = esc(prefill["away"] ?? "")
        let ft = esc(prefill["token"] ?? "")
        let note = message.map { "<p class=\"note\">\($0)</p>" } ?? ""
        let awayForm = """
        <form method="POST">
          <label>Away address (for when you travel, e.g. your Nabu Casa https address)</label>
          <input name="away" placeholder="https://xxxx.ui.nabu.casa" autocapitalize="off" autocorrect="off">
          <label>PIN shown on your TV</label>
          <input name="pin" inputmode="numeric" maxlength="5">
          <button type="submit">Save</button>
        </form>
        """
        let form = done ? "" : awayOnly ? awayForm : """
        <form method="POST">
          <label>Home Assistant address</label>
          <input name="url" list="ha-addresses" inputmode="url" value="\(fu)" placeholder="homeassistant.local or 192.168.1.10:8123" autocapitalize="off" autocorrect="off">
          <datalist id="ha-addresses">
            <option value="homeassistant.local">
            <option value="homeassistant.local:8123">
          </datalist>
          <label>Away address (optional, for when you travel, e.g. your Nabu Casa https address)</label>
          <input name="away" value="\(fa)" placeholder="https://xxxx.ui.nabu.casa" autocapitalize="off" autocorrect="off">
          <label>Long-lived access token</label>
          <textarea name="token" rows="6" autocapitalize="off" autocorrect="off">\(ft)</textarea>
          <label>PIN shown on your TV</label>
          <input name="pin" inputmode="numeric" maxlength="5">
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
