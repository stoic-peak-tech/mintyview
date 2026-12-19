import Foundation
import SwiftUI
import UIKit

@MainActor
final class HomeStore: ObservableObject {
    enum Status: Equatable {
        case disconnected
        case connecting
        case connected
        case failed(String)
    }

    @Published var entities: [String: HAEntity] = [:]
    @Published var areas: [HAArea] = []
    @Published var entityArea: [String: String] = [:]
    @Published var status: Status = .disconnected
    /// Drives the full-screen camera cover (opened from the Cameras tab or by a doorbell ring).
    @Published var liveView: LiveRequest?
    @Published var hasConfig: Bool = ConnectionConfig.load() != nil
    /// The address the app is currently connected through (home or away).
    @Published private(set) var activeBaseURL: URL?
    /// Disabled / hidden / diagnostic / config entities according to Home Assistant.
    @Published var hiddenEntities: Set<String> = []
    /// Entities the user hid from Minty View.
    @Published var userHidden: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "userHidden") ?? []) {
        didSet { UserDefaults.standard.set(Array(userHidden), forKey: "userHidden") }
    }
    /// Sensors the user chose to show on the Home tab.
    @Published var pinnedSensors: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "pinnedSensors") ?? []) {
        didSet { UserDefaults.standard.set(Array(pinnedSensors), forKey: "pinnedSensors") }
    }
    /// Devices the user starred; shown on the Home tab.
    @Published var favorites: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "favorites") ?? []) {
        didSet { UserDefaults.standard.set(Array(favorites), forKey: "favorites") }
    }
    @Published var showHidden: Bool = UserDefaults.standard.bool(forKey: "showHidden") {
        didSet { UserDefaults.standard.set(showHidden, forKey: "showHidden") }
    }

    /// Corner banner for motion / package events; cleared automatically.
    @Published var banner: Banner?
    @Published var bannersEnabled: Bool = (UserDefaults.standard.object(forKey: "bannersEnabled") as? Bool) ?? true {
        didSet { UserDefaults.standard.set(bannersEnabled, forKey: "bannersEnabled") }
    }
    private var bannerTask: Task<Void, Never>?
    private var lastBanner: [String: Date] = [:]

    private let socket = HAWebSocket()
    private var runTask: Task<Void, Never>?

    // MARK: - Lifecycle

    func start() {
        runTask?.cancel()
        ConnectionConfig.purgeTokenLikeAddresses()
        guard let cfg = ConnectionConfig.load() else {
            hasConfig = false
            return
        }
        hasConfig = true
        runTask = Task { await self.run(cfg) }
    }

    func stop() {
        runTask?.cancel()
        runTask = nil
        Task { await socket.disconnect() }
        status = .disconnected
    }

    func signOut() {
        stop()
        ConnectionConfig.clear()
        entities = [:]
        areas = []
        entityArea = [:]
        hasConfig = false
    }

    private func run(_ cfg: ConnectionConfig) async {
        while !Task.isCancelled {
            status = .connecting
            do {
                try await connectOnce(cfg)
            } catch let e as HAWebSocket.WSError {
                status = .failed(e.localizedDescription)
                if case .authFailed = e { return }  // don't hammer HA with a bad token
            } catch {
                status = .failed(ConnectionError.describe(error, url: cfg.baseURL))
            }
            if Task.isCancelled { return }
            try? await Task.sleep(nanoseconds: 5_000_000_000)
        }
    }

    private func connectOnce(_ cfg: ConnectionConfig) async throws {
        await socket.disconnect()  // drop any previous connection
        let (stream, continuation) = AsyncStream<Void>.makeStream()

        // Try the home address first, then the away address if there is one.
        var failures: [String] = []
        var connectedVia: URL?
        for url in cfg.candidates {
            do {
                try await socket.connect(
                    baseURL: url,
                    token: cfg.token,
                    onEvent: { [weak self] event in
                        Task { @MainActor in self?.handleEvent(event) }
                    },
                    onClose: { continuation.finish() }
                )
                connectedVia = url
                break
            } catch let e as HAWebSocket.WSError {
                if case .authFailed = e { throw e }  // the token is wrong everywhere; stop here
                failures.append(ConnectionError.describe(e, url: url))
            } catch {
                failures.append(ConnectionError.describe(error, url: url))
            }
        }
        guard let connectedVia else { throw HAWebSocket.WSError.server(failures.joined(separator: "\n")) }
        activeBaseURL = connectedVia
        detectAwayAddressIfNeeded(cfg, connectedVia: connectedVia)

        _ = try await socket.send(["type": "subscribe_events", "event_type": "state_changed"])
        try await loadStates()
        await loadRegistries()
        status = .connected

        for await _ in stream {}  // returns when the socket closes
        status = .disconnected
        activeBaseURL = nil
    }

    /// If no away address is saved yet, ask Home Assistant for its Nabu Casa remote address and save it,
    /// so it never has to be typed on the TV. Needs an admin token; failures are ignored.
    private func detectAwayAddressIfNeeded(_ cfg: ConnectionConfig, connectedVia: URL) {
        guard cfg.awayURL == nil, connectedVia == cfg.baseURL else { return }
        Task {
            guard let result = try? await socket.send(["type": "cloud/status"]) as? [String: Any],
                  let domain = result["remote_domain"] as? String, !domain.isEmpty else { return }
            if ConnectionConfig.setAway("https://" + domain) { objectWillChange.send() }
        }
    }

    // MARK: - Loading

    private func decode(_ obj: Any) -> HAEntity? {
        guard JSONSerialization.isValidJSONObject(obj),
              let data = try? JSONSerialization.data(withJSONObject: obj) else { return nil }
        return try? JSONDecoder().decode(HAEntity.self, from: data)
    }

    private func loadStates() async throws {
        let result = try await socket.send(["type": "get_states"])
        var dict: [String: HAEntity] = [:]
        for item in (result as? [Any]) ?? [] {
            if let e = decode(item) { dict[e.entityId] = e }
        }
        entities = dict
    }

    private func loadRegistries() async {
        // These need an admin token; if they fail we simply have no room grouping.
        let areaList = (try? await socket.send(["type": "config/area_registry/list"])) as? [[String: Any]] ?? []
        let deviceList = (try? await socket.send(["type": "config/device_registry/list"])) as? [[String: Any]] ?? []
        let entityList = (try? await socket.send(["type": "config/entity_registry/list"])) as? [[String: Any]] ?? []

        areas = areaList.compactMap { a in
            guard let id = a["area_id"] as? String, let name = a["name"] as? String else { return nil }
            return HAArea(id: id, name: name)
        }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }

        var deviceArea: [String: String] = [:]
        for d in deviceList {
            if let id = d["id"] as? String, let area = d["area_id"] as? String { deviceArea[id] = area }
        }

        var map: [String: String] = [:]
        var hidden: Set<String> = []
        for e in entityList {
            guard let entityId = e["entity_id"] as? String else { continue }
            if e["disabled_by"] is String || e["hidden_by"] is String || e["entity_category"] is String {
                hidden.insert(entityId)
                continue
            }
            if let area = e["area_id"] as? String {
                map[entityId] = area
            } else if let dev = e["device_id"] as? String, let area = deviceArea[dev] {
                map[entityId] = area
            }
        }
        entityArea = map
        hiddenEntities = hidden
    }

    private func handleEvent(_ event: [String: Any]) {
        guard event["event_type"] as? String == "state_changed",
              let data = event["data"] as? [String: Any] else { return }
        if let ring = DoorbellConfig.ring, data["entity_id"] as? String == ring,
           let new = data["new_state"] as? [String: Any], new["state"] as? String == "on",
           (data["old_state"] as? [String: Any])?["state"] as? String != "on" {
            showDoorbell()
        }
        if let id = data["entity_id"] as? String, let ev = DoorbellConfig.events[id],
           let new = data["new_state"] as? [String: Any], new["state"] as? String == "on",
           (data["old_state"] as? [String: Any])?["state"] as? String != "on" {
            postBanner(key: id, event: ev)
        }
        if let new = data["new_state"], !(new is NSNull), let e = decode(new) {
            entities[e.entityId] = e
        } else if let id = data["entity_id"] as? String {
            entities.removeValue(forKey: id)
        }
    }

    // MARK: - Queries

    func visible(_ e: HAEntity) -> Bool {
        showHidden || (!hiddenEntities.contains(e.entityId) && !userHidden.contains(e.entityId) && !e.isUnavailable)
    }

    func areaName(for e: HAEntity) -> String? {
        guard let id = entityArea[e.entityId] else { return nil }
        return areas.first { $0.id == id }?.name
    }

    func togglePin(_ e: HAEntity) {
        if pinnedSensors.contains(e.entityId) { pinnedSensors.remove(e.entityId) }
        else { pinnedSensors.insert(e.entityId) }
    }

    func toggleFavorite(_ e: HAEntity) {
        if favorites.contains(e.entityId) { favorites.remove(e.entityId) }
        else { favorites.insert(e.entityId) }
    }

    func favoriteEntities() -> [HAEntity] {
        favorites.compactMap { entities[$0] }
            .filter { visible($0) }
            .sorted { (areaName(for: $0) ?? "~", $0.name) < (areaName(for: $1) ?? "~", $1.name) }
    }

    func hide(_ e: HAEntity) { userHidden.insert(e.entityId) }
    func resetHidden() { userHidden = [] }

    func entities(inArea areaId: String) -> [HAEntity] {
        entities.values
            .filter { visible($0) && entityArea[$0.entityId] == areaId && ($0.isControllable || $0.isClimateSensor) }
            .sorted(by: Self.order)
    }

    func unassignedControllables() -> [HAEntity] {
        entities.values
            .filter { visible($0) && entityArea[$0.entityId] == nil && $0.isControllable
                && !["scene", "script", "automation"].contains($0.domain) }
            .sorted(by: Self.order)
    }

    func all(domains: [String]) -> [HAEntity] {
        entities.values.filter { visible($0) && domains.contains($0.domain) }.sorted(by: Self.order)
    }

    private static func order(_ a: HAEntity, _ b: HAEntity) -> Bool {
        a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
    }

    // MARK: - Cameras

    private func postBanner(key: String, event: DoorbellEvent) {
        guard bannersEnabled, liveView == nil else { return }
        if event.cooldown > 0, let last = lastBanner[key], Date().timeIntervalSince(last) < event.cooldown { return }
        lastBanner[key] = Date()
        show(Banner(icon: event.icon, title: event.title,
                    detail: Date.now.formatted(date: .omitted, time: .shortened)))
    }

    func show(_ b: Banner) {
        bannerTask?.cancel()
        banner = b
        bannerTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 8_000_000_000)
            guard !Task.isCancelled else { return }
            self?.banner = nil
        }
    }

    func testBanner() {
        show(Banner(icon: "shippingbox.fill", title: "Package delivered",
                    detail: Date.now.formatted(date: .omitted, time: .shortened)))
    }

    func showDoorbell() {
        guard let camera = DoorbellConfig.camera else { return }  // not set up yet
        if liveView?.entityId == camera { return }  // already watching it
        liveView = LiveRequest(entityId: camera,
                               title: "Someone's at the \(DoorbellConfig.title)",
                               autoDismiss: true)
    }

    /// Fetches one JPEG frame from a camera entity using the saved token.
    func cameraSnapshot(_ entityId: String) async -> UIImage? {
        guard let cfg = ConnectionConfig.load(),
              let url = URL(string: (activeBaseURL ?? cfg.baseURL).absoluteString + "/api/camera_proxy/" + entityId) else { return nil }
        var req = URLRequest(url: url)
        req.setValue("Bearer \(cfg.token)", forHTTPHeaderField: "Authorization")
        req.timeoutInterval = 8
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return UIImage(data: data)
    }

    /// Asks Home Assistant for an HLS stream URL for a camera.
    func streamURL(_ entityId: String) async -> URL? {
        guard let cfg = ConnectionConfig.load() else { return nil }
        let result = try? await socket.send(["type": "camera/stream", "entity_id": entityId, "format": "hls"])
        guard let path = (result as? [String: Any])?["url"] as? String else { return nil }
        return URL(string: path.hasPrefix("http") ? path : (activeBaseURL ?? cfg.baseURL).absoluteString + path)
    }

    // MARK: - Actions

    func call(_ domain: String, _ service: String, entity: String, data: [String: Any] = [:]) {
        Task {
            do {
                _ = try await socket.send([
                    "type": "call_service",
                    "domain": domain,
                    "service": service,
                    "service_data": data,
                    "target": ["entity_id": entity]
                ])
            } catch {
                status = .failed(error.localizedDescription)
            }
        }
    }

    func toggle(_ e: HAEntity) {
        switch e.domain {
        case "light", "switch", "fan", "input_boolean", "automation":
            call("homeassistant", "toggle", entity: e.entityId)
        case "lock":
            call("lock", e.isOn ? "lock" : "unlock", entity: e.entityId)
        case "cover":
            call("cover", "toggle", entity: e.entityId)
        case "scene":
            call("scene", "turn_on", entity: e.entityId)
        case "script":
            call("script", "turn_on", entity: e.entityId)
        case "media_player":
            call("media_player", "media_play_pause", entity: e.entityId)
        default:
            break
        }
    }
}
