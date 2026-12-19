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
            ThermostatControls(entityId: e.entityId)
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
                    "target_temp_high", "target_temp_low", "preset_modes", "preset_mode",
                    "fan_modes", "fan_mode", "hvac_action", "current_temperature",
                    "current_humidity", "temperature_unit", "min_humidity", "max_humidity"]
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
}


/// Full thermostat panel: current temperature, target (single or heat/cool range), mode, fan and presets.
struct ThermostatControls: View {
    let entityId: String
    @EnvironmentObject var store: HomeStore

    @State private var localTarget: Double?
    @State private var localLow: Double?
    @State private var localHigh: Double?
    @State private var editing = false
    @State private var pending: Task<Void, Never>?

    var body: some View {
        if let e = store.entities[entityId] { panel(e) }
    }

    private func num(_ e: HAEntity, _ key: String) -> Double? { e.attributes[key]?.doubleValue }

    private func list(_ e: HAEntity, _ key: String) -> [String] { e.attributes[key]?.stringArray ?? [] }

    private func pretty(_ s: String) -> String {
        switch s {
        case "heat_cool": return "Heat/Cool"
        default: return s.replacingOccurrences(of: "_", with: " ").capitalized
        }
    }

    @ViewBuilder
    private func panel(_ e: HAEntity) -> some View {
        let isRange = num(e, "target_temp_low") != nil && num(e, "target_temp_high") != nil
        let low = localLow ?? num(e, "target_temp_low")
        let high = localHigh ?? num(e, "target_temp_high")
        let single = localTarget ?? num(e, "temperature")
        let step = num(e, "target_temp_step") ?? 1
        let action = e.attributes["hvac_action"]?.stringValue ?? e.state

        VStack(spacing: 36) {
            HStack(spacing: 50) {
                if let cur = num(e, "current_temperature") {
                    Text("\(Int(cur.rounded()))°")
                        .font(.system(size: 110, weight: .ultraLight))
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text(action == "off" ? "Off" : pretty(action == "heating" ? "Heating" : action == "cooling" ? "Cooling" : action))
                        .font(.title3.weight(.medium))
                        .foregroundStyle(action == "heating" ? Theme.warm : action == "cooling" ? Theme.mint : .secondary)
                    if let h = num(e, "current_humidity") {
                        Text("Humidity \(Int(h.rounded()))%").font(.callout).foregroundStyle(.secondary)
                    }
                }
            }

            if e.state != "off" {
                if isRange, let low, let high {
                    VStack(spacing: 20) {
                        stepper("Heat to", value: low) { rangeChange(e, lowDelta: -step, highDelta: 0) }
                            plus: { rangeChange(e, lowDelta: step, highDelta: 0) }
                        stepper("Cool to", value: high) { rangeChange(e, lowDelta: 0, highDelta: -step) }
                            plus: { rangeChange(e, lowDelta: 0, highDelta: step) }
                    }
                } else if let single {
                    stepper("Set to", value: single) { singleChange(e, delta: -step) }
                        plus: { singleChange(e, delta: step) }
                }
            }

            choiceRow("Mode", options: list(e, "hvac_modes"), current: e.state) { m in
                store.call("climate", "set_hvac_mode", entity: e.entityId, data: ["hvac_mode": m])
            }
            choiceRow("Fan", options: list(e, "fan_modes"), current: e.attributes["fan_mode"]?.stringValue) { m in
                store.call("climate", "set_fan_mode", entity: e.entityId, data: ["fan_mode": m])
            }
            choiceRow("Preset", options: list(e, "preset_modes"), current: e.attributes["preset_mode"]?.stringValue) { m in
                store.call("climate", "set_preset_mode", entity: e.entityId, data: ["preset_mode": m])
            }
        }
    }

    private func stepper(_ title: String, value: Double,
                         minus: @escaping () -> Void, plus: @escaping () -> Void) -> some View {
        HStack(spacing: 30) {
            Text(title).font(.title3).foregroundStyle(.secondary).frame(width: 200, alignment: .trailing)
            Button(action: minus) { Image(systemName: "minus").frame(width: 50) }
            Text("\(Int(value.rounded()))°").font(.largeTitle.weight(.light)).frame(width: 150)
            Button(action: plus) { Image(systemName: "plus").frame(width: 50) }
        }
    }

    @ViewBuilder
    private func choiceRow(_ title: String, options: [String], current: String?,
                           pick: @escaping (String) -> Void) -> some View {
        if options.count > 1 {
            VStack(spacing: 14) {
                Text(title).font(.callout).foregroundStyle(.secondary)
                HStack(spacing: 20) {
                    ForEach(options, id: \.self) { o in
                        Button { pick(o) } label: {
                            if o.lowercased() == current?.lowercased() {
                                Label(pretty(o), systemImage: "checkmark")
                            } else {
                                Text(pretty(o))
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - Editing targets

    private func bounds(_ e: HAEntity) -> ClosedRange<Double> {
        (num(e, "min_temp") ?? 40)...(num(e, "max_temp") ?? 95)
    }

    private func singleChange(_ e: HAEntity, delta: Double) {
        let current = localTarget ?? num(e, "temperature") ?? num(e, "current_temperature") ?? 70
        let r = bounds(e)
        localTarget = min(max(current + delta, r.lowerBound), r.upperBound)
        schedule(e, range: false)
    }

    private func rangeChange(_ e: HAEntity, lowDelta: Double, highDelta: Double) {
        guard let curLow = localLow ?? num(e, "target_temp_low"),
              let curHigh = localHigh ?? num(e, "target_temp_high") else { return }
        let r = bounds(e)
        let lo = min(max(curLow + lowDelta, r.lowerBound), r.upperBound)
        let hi = min(max(curHigh + highDelta, r.lowerBound), r.upperBound)
        guard hi - lo >= 2 else { return }   // keep a small gap between heat and cool targets
        localLow = lo
        localHigh = hi
        schedule(e, range: true)
    }

    /// Sends the new target shortly after the last press so repeated presses don't flood Home Assistant.
    private func schedule(_ e: HAEntity, range: Bool) {
        editing = true
        pending?.cancel()
        pending = Task {
            try? await Task.sleep(nanoseconds: 900_000_000)
            guard !Task.isCancelled else { return }
            editing = false
            if range, let lo = localLow, let hi = localHigh {
                store.call("climate", "set_temperature", entity: e.entityId,
                           data: ["target_temp_low": lo, "target_temp_high": hi])
            } else if let t = localTarget {
                store.call("climate", "set_temperature", entity: e.entityId, data: ["temperature": t])
            }
            // Drop the local values once Home Assistant has had time to report the change.
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            if !editing { localTarget = nil; localLow = nil; localHigh = nil }
        }
    }
}
