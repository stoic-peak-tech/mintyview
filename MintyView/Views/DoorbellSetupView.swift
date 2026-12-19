import SwiftUI

/// Lets the person choose their doorbell camera, the ring sensor and the sensors that raise banners.
/// Suggestions come from Home Assistant, so nothing has to be typed.
struct DoorbellSetupSheet: View {
    @EnvironmentObject var store: HomeStore
    @Environment(\.dismiss) private var dismiss

    @State private var camera: String? = DoorbellConfig.camera
    @State private var ring: String? = DoorbellConfig.ring
    @State private var events: Set<String> = Set(DoorbellConfig.eventSensors)
    @State private var title = DoorbellConfig.title
    @State private var dual = DoorbellConfig.dualLens
    @State private var side = DoorbellConfig.sideBySide
    @State private var showAll = false

    private static let hints = ["doorbell", "bell", "ring", "button", "visitor", "person", "motion", "package",
                                "parcel", "porch", "door", "pet", "animal", "human"]
    private static let ringHints = ["doorbell", "bell", "ring", "button", "visitor"]

    private var cameras: [HAEntity] {
        store.entities.values.filter { $0.domain == "camera" }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private var sensors: [HAEntity] {
        store.entities.values.filter { $0.domain == "binary_sensor" }
            .sorted { $0.entityId < $1.entityId }
    }

    private func matches(_ e: HAEntity, _ hints: [String]) -> Bool {
        let text = (e.entityId + " " + e.name).lowercased()
        return hints.contains { text.contains($0) }
    }

    /// Sensors from the same device as the chosen camera, found by the camera's name (for example
    /// camera.front_porch_doorbell -> binary_sensor.front_porch_doorbell_motion).
    private var related: [HAEntity] {
        guard let camera, let slug = camera.split(separator: ".").last.map(String.init), slug.count > 3 else { return [] }
        return sensors.filter { $0.entityId.contains(slug) }
    }

    /// Short lists by default: related sensors, or else keyword matches. Offline sensors are left out unless chosen.
    private func choices(hints: [String], selected: (String) -> Bool) -> [HAEntity] {
        let base: [HAEntity]
        if showAll {
            base = sensors
        } else {
            let near = related.filter { matches($0, hints) }
            base = near.isEmpty ? sensors.filter { matches($0, hints) } : near
        }
        return base.filter { !$0.isUnavailable || selected($0.entityId) || showAll }
            + sensors.filter { selected($0.entityId) && !base.contains($0) }
    }

    private var ringChoices: [HAEntity] {
        choices(hints: Self.ringHints) { $0 == ring }
    }

    private var eventChoices: [HAEntity] {
        choices(hints: Self.hints) { events.contains($0) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 36) {
                Text("Doorbell").font(.title.weight(.light))
                HStack(spacing: 40) {
                    Button("Save") { save() }
                    Button("Cancel") { dismiss() }
                }
                Text("Choose your doorbell from Home Assistant. Everything here is optional. Other cameras always show on the Cameras tab.")
                    .font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                section("Doorbell camera") {
                    if cameras.isEmpty { Text("No cameras found in Home Assistant.").foregroundStyle(.secondary) }
                    ForEach(cameras) { cam in
                        row(cam.name, cam.entityId, camera == cam.entityId) { camera = cam.entityId }
                    }
                    if camera != nil { row("None", nil, false) { camera = nil } }
                }

                section("Name shown on screen") {
                    TextField("Front Door", text: $title)
                        .autocorrectionDisabled()
                        .frame(maxWidth: 700)
                }

                section("Doorbell button (opens the live popup when pressed)") {
                    ForEach(ringChoices) { s in
                        row(s.name, s.entityId, ring == s.entityId) { ring = s.entityId }
                    }
                    if ringChoices.isEmpty { Text("No matching sensors. Turn on \"Show all sensors\" to see every one.").foregroundStyle(.secondary) }
                    if ring != nil { row("None", nil, false) { ring = nil } }
                }

                section("Banners (a small notice when these turn on)") {
                    ForEach(eventChoices) { s in
                        row(s.name, s.entityId, events.contains(s.entityId)) {
                            if events.contains(s.entityId) { events.remove(s.entityId) } else { events.insert(s.entityId) }
                        }
                    }
                    if eventChoices.isEmpty { Text("No matching sensors. Turn on \"Show all sensors\" to see every one.").foregroundStyle(.secondary) }
                    Toggle("Show all sensors", isOn: $showAll).frame(maxWidth: 700)
                }

                section("Video") {
                    Toggle("Dual-lens doorbell (two views in one picture)", isOn: $dual).frame(maxWidth: 900)
                    if dual {
                        Toggle("Show the two views side by side", isOn: $side).frame(maxWidth: 900)
                    }
                }

                HStack(spacing: 40) {
                    Button("Save") { save() }
                    Button("Clear doorbell setup", role: .destructive) { clear() }
                    Button("Cancel") { dismiss() }
                }
                .padding(.top, 10)
            }
            .padding(60)
        }
        .onAppear { if DoorbellConfig.camera == nil { suggest() } }
    }

    private func section<C: View>(_ name: String, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle(name)
            content()
        }
    }

    private func row(_ name: String, _ id: String?, _ selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(name)
                    if let id { Text(id).font(.caption).foregroundStyle(.secondary) }
                }
                Spacer()
                if selected { Image(systemName: "checkmark").foregroundStyle(Theme.mint) }
            }
            .frame(maxWidth: 900)
        }
    }

    /// Pre-selects likely choices the first time: a camera with "doorbell" in its name (or the only camera), the
    /// sensor that looks like the button, and the other sensors from the same device.
    private func suggest() {
        let pick = cameras.first { matches($0, ["doorbell"]) } ?? (cameras.count == 1 ? cameras.first : nil)
        guard let pick else { return }
        camera = pick.entityId
        let slug = pick.entityId.split(separator: ".").last.map(String.init) ?? ""
        let related = sensors.filter { slug.count > 3 && $0.entityId.contains(slug) }
        ring = related.first { matches($0, Self.ringHints) && !matches($0, ["person", "motion", "package", "pet"]) }?.entityId
        events = Set(related.map(\.entityId)).subtracting(ring.map { [$0] } ?? [])
    }

    private func save() {
        DoorbellConfig.camera = camera
        DoorbellConfig.ring = ring
        DoorbellConfig.eventSensors = events.sorted()
        DoorbellConfig.title = title
        DoorbellConfig.dualLens = dual
        DoorbellConfig.sideBySide = side
        store.objectWillChange.send()
        dismiss()
    }

    private func clear() {
        DoorbellConfig.camera = nil
        DoorbellConfig.ring = nil
        DoorbellConfig.eventSensors = []
        store.objectWillChange.send()
        dismiss()
    }
}
