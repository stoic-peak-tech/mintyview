import Foundation

/// Turns low-level network errors into short messages that say what to check.
enum ConnectionError {
    /// "host" or "host:port", for messages.
    static func label(_ url: URL) -> String {
        guard let host = url.host else { return url.absoluteString }
        if let port = url.port { return "\(host):\(port)" }
        return host
    }

    static func describe(_ error: Error, url: URL) -> String {
        let who = label(url)

        if let ws = error as? HAWebSocket.WSError {
            switch ws {
            case .authFailed(let m):
                return "Home Assistant rejected the access token (\(m)). Create a new long-lived token in your HA profile and enter it again."
            case .timeout:
                return "\(who): no answer after 8 seconds. Check the address and port (Home Assistant usually uses :8123) and that the Apple TV is on the same network."
            case .badURL:
                return "\(who): that address isn't valid."
            case .closed:
                return "\(who): the connection closed unexpectedly."
            case .server(let m):
                return "\(who): \(m)"
            }
        }

        let ns = error as NSError
        guard ns.domain == NSURLErrorDomain else { return "\(who): \(error.localizedDescription)" }

        switch ns.code {
        case NSURLErrorCannotFindHost, NSURLErrorDNSLookupFailed:
            return "\(who): that name can't be found. Check the spelling, or try the server's IP address."
        case NSURLErrorCannotConnectToHost:
            return "\(who): nothing is answering there. Check the port (Home Assistant usually uses :8123), that Home Assistant is running, and that Minty View is allowed Local Network access in the Apple TV's privacy settings."
        case NSURLErrorTimedOut:
            return "\(who): no answer. Check the address and port, and that the Apple TV is on the same network."
        case NSURLErrorNotConnectedToInternet, NSURLErrorNetworkConnectionLost:
            return "\(who): the Apple TV can't reach the network. Check its connection and the Local Network permission for Minty View."
        case NSURLErrorAppTransportSecurityRequiresSecureConnection:
            return "\(who): plain http only works on your local network. Use an https address for anything remote."
        case NSURLErrorSecureConnectionFailed:
            return "\(who): couldn't make a secure connection. Check that the address should be https, and that the server's certificate is valid."
        case NSURLErrorServerCertificateUntrusted, NSURLErrorServerCertificateHasUnknownRoot,
             NSURLErrorServerCertificateHasBadDate, NSURLErrorServerCertificateNotYetValid:
            return "\(who): the server's certificate isn't trusted (self-signed, expired, or for a different name). Self-signed certificates aren't supported yet. Use an address with a valid certificate, such as your Nabu Casa address."
        case NSURLErrorBadServerResponse, NSURLErrorCannotParseResponse:
            return "\(who): something answered, but it doesn't look like Home Assistant. Check the address and port."
        default:
            return "\(who): \(error.localizedDescription)"
        }
    }
}

/// Tries addresses with a throwaway connection, so setup can say what's wrong before anything is saved.
enum ConnectionTest {
    /// Returns nil if at least one address connects and accepts the token, otherwise a message for the user.
    static func run(urls: [URL], token: String) async -> String? {
        var problems: [String] = []
        for url in urls {
            let ws = HAWebSocket()
            do {
                try await ws.connect(baseURL: url, token: token, onEvent: { _ in }, onClose: {})
                await ws.disconnect()
                return nil
            } catch {
                await ws.disconnect()
                if let e = error as? HAWebSocket.WSError, case .authFailed = e {
                    return ConnectionError.describe(error, url: url)  // the token is wrong everywhere
                }
                problems.append(ConnectionError.describe(error, url: url))
            }
        }
        return problems.joined(separator: "\n")
    }
}
