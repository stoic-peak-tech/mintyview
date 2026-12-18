import SwiftUI

struct DetailView: View {
    let entityId: String
    @EnvironmentObject var store: HomeStore
    @Environment(\.dismiss) private var dismiss

    private var e: HAEntity? { store.entities[entityId] }

    var body: some View {
        if let e {
            ScrollView {
                VStack(spacing: 36) {
                    Image(systemName: e.systemImage).font(.system(size: 80))
                    Text(e.name).font(.largeTitle).bold()
                    Text(e.stateText).font(.title2).foregroundStyle(.secondary)
                    controls(for: e)
                    attributeList(for: e)
                    Button("Close") { dismiss() }
                }
                .padding(60)
            }
        } else {
            Text("Entity no longer available")
        }
    }

    @ViewBuilder
    private func controls(for e: HAEntity) -> some View {
        switch e.domain {
        case "light":
            lightControls(e)
        case "climate":
            VStack(spacing: 28) {
                HStack(spacing: 40) {
                    Button("Cooler −") { adjustTemp(e, delta: -1) }
                    Button("Warmer +") { adjustTemp(e, delta: 1) }
                }
                let modes = e.attributes["hvac_modes"]?.stringArray ?? []
                if !modes.isEmpty {
                    HStack(spacing: 24) {
                        ForEach(modes, id: \.self) { m in
                            Button(m.capitalized) {
                                store.call("climate", "set_hvac_mode", entity: e.entityId, data: ["hvac_mode": m])
                            }
                        }
                    }
                }
            }
        case "cover":
            HStack(spacing: 40) {
                Button("Open") { store.call("cover", "open_cover", entity: e.entityId) }
                Button("Stop") { store.call("cover", "stop_cover", entity: e.entityId) }
                Button("Close") { store.call("cover", "close_cover", entity: e.entityId) }
            }
        case "media_player":
            HStack(spacing: 30) {
                Button("Prev") { store.call("media_player", "media_previous_track", entity: e.entityId) }
                Button("Play/Pause") { store.call("media_player", "media_play_pause", entity: e.entityId) }
                Button("Next") { store.call("media_player", "media_next_track", entity: e.entityId) }
                Button("Vol −") { store.call("media_player", "volume_down", entity: e.entityId) }
                Button("Vol +") { store.call("media_player", "volume_up", entity: e.entityId) }
            }
        case "fan":
            fanControls(e)
        case "switch", "input_boolean", "automation":
            Button(e.isOn ? "Turn Off" : "Turn On") { store.toggle(e) }
        default:
            EmptyView()
        }
    }

    @ViewBuilder
    private func lightControls(_ e: HAEntity) -> some View {
        VStack(spacing: 28) {
            Button(e.isOn ? "Turn Off" : "Turn On") { store.toggle(e) }
            LevelSlider(title: "Brightness", value: e.brightnessPercent ?? 0,
                        range: 1...100, step: 5, suffix: "%") { v in
                store.call("light", "turn_on", entity: e.entityId, data: ["brightness_pct": v])
            }
            HStack(spacing: 24) {
                ForEach([10, 25, 50, 75, 100], id: \.self) { p in
                    Button("\(p)%") {
                        store.call("light", "turn_on", entity: e.entityId, data: ["brightness_pct": p])
                    }
                }
            }
            if (e.attributes["supported_color_modes"]?.stringArray ?? []).contains("color_temp"),
               let lo = e.attributes["min_color_temp_kelvin"]?.doubleValue.map({ Int($0) }),
               let hi = e.attributes["max_color_temp_kelvin"]?.doubleValue.map({ Int($0) }),
               hi > lo {
                LevelSlider(title: "Warm  ←  →  Cool",
                            value: e.attributes["color_temp_kelvin"]?.doubleValue.map { Int($0) } ?? lo,
                            range: lo...hi, step: 200, suffix: "K") { v in
                    store.call("light", "turn_on", entity: e.entityId, data: ["color_temp_kelvin": v])
                }
            }
        }
    }

    @ViewBuilder
    private func fanControls(_ e: HAEntity) -> some View {
        let features = e.supportedFeatures
        let step = e.attributes["percentage_step"]?.doubleValue ?? 1
        let levels = Int((100 / max(step, 1)).rounded())
        VStack(spacing: 28) {
            Button(e.isOn ? "Turn Off" : "Turn On") { store.toggle(e) }

            if e.attributes["percentage"] != nil {
                LevelSlider(title: "Speed", value: e.fanPercentage ?? 0,
                            range: 0...100, step: max(1, Int(step.rounded())), suffix: "%") { v in
                    setFanSpeed(e, v)
                }
                if levels >= 1 && levels <= 8 {
                    HStack(spacing: 24) {
                        Button("Off") { setFanSpeed(e, 0) }
                        ForEach(1...levels, id: \.self) { i in
                            Button("\(i)") { setFanSpeed(e, min(100, Int((Double(i) * step).rounded()))) }
                        }
                    }
                }
            }

            let presets = e.attributes["preset_modes"]?.stringArray ?? []
            if !presets.isEmpty {
                HStack(spacing: 24) {
                    ForEach(presets, id: \.self) { m in
                        Button(m.capitalized) {
                            store.call("fan", "set_preset_mode", entity: e.entityId, data: ["preset_mode": m])
                        }
                    }
                }
            }

            HStack(spacing: 24) {
                if features & 2 != 0 {
                    let on = e.attributes["oscillating"].map { $0 == .bool(true) } ?? false
                    Button("Oscillate: \(on ? "On" : "Off")") {
                        store.call("fan", "oscillate", entity: e.entityId, data: ["oscillating": !on])
                    }
                }
                if features & 4 != 0 {
                    let dir = e.attributes["direction"]?.stringValue ?? "forward"
                    Button("Direction: \(dir.capitalized)") {
                        store.call("fan", "set_direction", entity: e.entityId,
                                   data: ["direction": dir == "forward" ? "reverse" : "forward"])
                    }
                }
            }
        }
    }

    private func setFanSpeed(_ e: HAEntity, _ percent: Int) {
        if percent <= 0 {
            store.call("fan", "turn_off", entity: e.entityId)
        } else {
            store.call("fan", "set_percentage", entity: e.entityId, data: ["percentage": percent])
        }
    }

    /// Attributes that the controls above already show, per domain.
    private func coveredAttributes(for domain: String) -> Set<String> {
        switch domain {
        case "light":
            return ["brightness", "color_temp", "color_temp_kelvin", "min_color_temp_kelvin",
                    "max_color_temp_kelvin", "min_mireds", "max_mireds", "effect_list", "effect",
                    "color_mode", "rgbw_color", "rgbww_color"]
        case "fan":
            return ["percentage", "percentage_step", "preset_modes", "oscillating", "direction"]
        case "climate":
            return ["hvac_modes", "temperature", "target_temp_step", "min_temp", "max_temp",
                    "target_temp_high", "target_temp_low", "preset_modes"]
        case "media_player":
            return ["source_list", "sound_mode_list", "media_content_type", "app_id"]
        default:
            return []
        }
    }

    private func attributeList(for e: HAEntity) -> some View {
        let common: Set<String> = ["friendly_name", "icon", "entity_picture", "supported_features",
                                   "supported_color_modes", "hs_color", "rgb_color", "xy_color",
                                   "attribution", "editable", "restored"]
        let hidden = common.union(coveredAttributes(for: e.domain))
        let rows = e.attributes
            .filter { key, value in
                guard !hidden.contains(key) else { return false }
                switch value {
                case .null, .object: return false
                case .array(let a): return !a.isEmpty && a.count <= 6
                case .string(let s): return !s.isEmpty
                default: return true
                }
            }
            .sorted { $0.key < $1.key }
            .prefix(10)
        return VStack(alignment: .leading, spacing: 12) {
            if !rows.isEmpty {
                SectionTitle("Details")
                ForEach(Array(rows), id: \.key) { row in
                    HStack {
                        Text(row.key.replacingOccurrences(of: "_", with: " ").capitalized)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(row.value.display).lineLimit(1)
                    }
                    .font(.callout)
                }
            }
        }
        .frame(maxWidth: 800)
    }

    private func adjustTemp(_ e: HAEntity, delta: Double) {
        let current = e.attributes["temperature"]?.doubleValue
            ?? e.attributes["current_temperature"]?.doubleValue ?? 70
        store.call("climate", "set_temperature", entity: e.entityId, data: ["temperature": current + delta])
    }
}
