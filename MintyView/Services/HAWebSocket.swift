import Foundation

/// Minimal Home Assistant WebSocket API client (auth, request/response, event stream).
actor HAWebSocket {
    enum WSError: LocalizedError {
        case badURL
        case authFailed(String)
        case closed
        case server(String)
        case timeout

        var errorDescription: String? {
            switch self {
            case .badURL: return "Invalid Home Assistant URL."
            case .authFailed(let m): return "Home Assistant rejected the access token (\(m)). Create a new long-lived token in your HA profile and enter it again."
            case .closed: return "Connection closed."
            case .server(let m): return m
            case .timeout: return "Timed out connecting."
            }
        }
    }

    private var task: URLSessionWebSocketTask?
    private var nextId = 1
    private var pending: [Int: CheckedContinuation<Any, Error>] = [:]
    private var onEvent: (@Sendable ([String: Any]) -> Void)?
    private var onClose: (@Sendable () -> Void)?
    private let session = URLSession(configuration: .default)

    func connect(baseURL: URL,
                 token: String,
                 onEvent: @escaping @Sendable ([String: Any]) -> Void,
                 onClose: @escaping @Sendable () -> Void) async throws {
        guard var comps = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) else { throw WSError.badURL }
        comps.scheme = (comps.scheme == "https") ? "wss" : "ws"
        comps.path = comps.path + "/api/websocket"
        guard let url = comps.url else { throw WSError.badURL }

        let t = session.webSocketTask(with: url)
        t.maximumMessageSize = 32 * 1024 * 1024
        task = t
        t.resume()

        do {
            _ = try await receiveJSON(t, timeout: 8)  // auth_required
            try await t.send(.string(Self.encode(["type": "auth", "access_token": token])))
            let reply = try await receiveJSON(t, timeout: 8)
            guard reply["type"] as? String == "auth_ok" else {
                throw WSError.authFailed(reply["message"] as? String ?? "Invalid token")
            }
        } catch {
            t.cancel(with: .goingAway, reason: nil)
            if task === t { task = nil }
            throw error
        }

        self.onEvent = onEvent
        self.onClose = onClose
        Task { await self.receiveLoop(t) }
    }

    func disconnect() {
        onClose = nil
        task?.cancel(with: .goingAway, reason: nil)
        task = nil
        failAll(WSError.closed)
    }

    /// Sends a command and returns its `result` payload.
    func send(_ payload: [String: Any]) async throws -> Any {
        guard let t = task else { throw WSError.closed }
        let id = nextId
        nextId += 1
        var p = payload
        p["id"] = id
        let text = Self.encode(p)
        return try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Any, Error>) in
            pending[id] = cont
            Task {
                do { try await t.send(.string(text)) }
                catch { await self.fail(id, error) }
            }
        }
    }

    // MARK: - Private

    private static func encode(_ obj: [String: Any]) -> String {
        guard let d = try? JSONSerialization.data(withJSONObject: obj),
              let s = String(data: d, encoding: .utf8) else { return "{}" }
        return s
    }

    /// Like `receiveJSON`, but gives up after `timeout` seconds so an unreachable address fails quickly.
    private func receiveJSON(_ t: URLSessionWebSocketTask, timeout: TimeInterval) async throws -> [String: Any] {
        try await withThrowingTaskGroup(of: [String: Any].self) { group in
            group.addTask { try await self.receiveJSON(t) }
            group.addTask {
                try await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
                t.cancel(with: .goingAway, reason: nil)
                throw WSError.timeout
            }
            defer { group.cancelAll() }
            guard let first = try await group.next() else { throw WSError.timeout }
            return first
        }
    }

    private func receiveJSON(_ t: URLSessionWebSocketTask) async throws -> [String: Any] {
        let msg = try await t.receive()
        let data: Data
        switch msg {
        case .string(let s): data = Data(s.utf8)
        case .data(let d): data = d
        @unknown default: data = Data()
        }
        return (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
    }

    private func receiveLoop(_ t: URLSessionWebSocketTask) async {
        do {
            while true {
                let msg = try await receiveJSON(t)
                handle(msg)
            }
        } catch {
            failAll(error)
            let cb = onClose
            onClose = nil
            task = nil
            cb?()
        }
    }

    private func handle(_ msg: [String: Any]) {
        switch msg["type"] as? String {
        case "result":
            guard let id = msg["id"] as? Int, let cont = pending.removeValue(forKey: id) else { return }
            if msg["success"] as? Bool == true {
                cont.resume(returning: msg["result"] ?? NSNull())
            } else {
                let m = (msg["error"] as? [String: Any])?["message"] as? String ?? "Request failed"
                cont.resume(throwing: WSError.server(m))
            }
        case "event":
            if let e = msg["event"] as? [String: Any] { onEvent?(e) }
        default:
            break
        }
    }

    private func fail(_ id: Int, _ error: Error) {
        pending.removeValue(forKey: id)?.resume(throwing: error)
    }

    private func failAll(_ error: Error) {
        let all = pending
        pending.removeAll()
        for (_, c) in all { c.resume(throwing: error) }
    }
}
