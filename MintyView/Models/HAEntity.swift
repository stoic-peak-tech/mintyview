import Foundation

struct HAArea: Identifiable, Hashable {
    let id: String
    let name: String
}

struct HAEntity: Identifiable, Decodable, Hashable {
    let entityId: String
    let state: String
    let attributes: [String: JSONValue]

    enum CodingKeys: String, CodingKey {
        case entityId = "entity_id"
        case state, attributes
    }

    var id: String { entityId }
    var domain: String { String(entityId.split(separator: ".").first ?? "") }
    var name: String { attributes["friendly_name"]?.stringValue ?? entityId }
    var deviceClass: String? { attributes["device_class"]?.stringValue }
    var unit: String { attributes["unit_of_measurement"]?.stringValue ?? "" }
    /// Scenes and scripts report "unknown" until they have been run, so that is a normal state for them.
    var isUnavailable: Bool {
        if state == "unavailable" { return true }
        return state == "unknown" && !["scene", "script", "button", "input_button"].contains(domain)
    }

    /// Tablet screens, voice-assistant LED rings and similar gadgets that Home Assistant files under "light".
    /// They are left out of the Home tab's light counts and "turn all off", but still appear in their rooms.
    var isDeviceScreen: Bool {
        domain == "light" && ["_screen", "_led_ring", "_led"].contains { entityId.hasSuffix($0) }
    }

    /// Tablet screen captures (for example from Kiosk Satellite) that Home Assistant files under "camera".
    var isScreenshotCamera: Bool {
        domain == "camera" && (entityId + " " + name).lowercased().contains("screenshot")
    }

    var isOn: Bool {
        switch domain {
        case "lock": return state == "unlocked"
        case "cover": return state == "open" || state == "opening"
        case "climate": return state != "off"
        case "media_player": return state == "playing"
        default: return state == "on"
        }
    }

    var brightnessPercent: Int? {
        guard let b = attributes["brightness"]?.doubleValue else { return nil }
        return Int((b / 255.0 * 100).rounded())
    }

    var fanPercentage: Int? {
        attributes["percentage"]?.doubleValue.map { Int($0.rounded()) }
    }

    var supportedFeatures: Int { Int(attributes["supported_features"]?.doubleValue ?? 0) }

    /// Entities the app can act on.
    var isControllable: Bool {
        ["light", "switch", "fan", "input_boolean", "lock", "cover",
         "climate", "scene", "script", "automation", "media_player"].contains(domain)
    }

    var isClimateSensor: Bool {
        domain == "sensor" && ["temperature", "humidity"].contains(deviceClass ?? "")
    }

    var systemImage: String {
        switch domain {
        case "light": return isOn ? "lightbulb.fill" : "lightbulb"
        case "switch": return isOn ? "power.circle.fill" : "power.circle"
        case "fan": return "fan.fill"
        case "input_boolean": return isOn ? "togglepower" : "togglepower"
        case "lock": return isOn ? "lock.open.fill" : "lock.fill"
        case "cover": return isOn ? "blinds.horizontal.open" : "blinds.horizontal.closed"
        case "climate": return "thermometer.medium"
        case "scene": return "sparkles"
        case "script": return "play.rectangle.fill"
        case "automation": return "gearshape.2.fill"
        case "media_player": return state == "playing" ? "play.tv.fill" : "tv"
        case "weather": return "cloud.sun.fill"
        case "person": return "person.fill"
        case "binary_sensor": return isOn ? "circle.fill" : "circle"
        case "sensor":
            switch deviceClass {
            case "temperature": return "thermometer.medium"
            case "humidity": return "humidity.fill"
            case "power", "energy": return "bolt.fill"
            case "battery": return "battery.75"
            default: return "gauge.medium"
            }
        default: return "square.grid.2x2"
        }
    }

    var stateText: String {
        if isUnavailable { return "Unavailable" }
        switch domain {
        case "light":
            if isOn, let p = brightnessPercent { return "On · \(p)%" }
            return state.capitalized
        case "fan":
            if isOn, let p = fanPercentage { return "On · \(p)%" }
            return state.capitalized
        case "climate":
            var parts = [state == "heat_cool" ? "Heat/Cool" : state.replacingOccurrences(of: "_", with: " ").capitalized]
            if let t = attributes["current_temperature"]?.doubleValue { parts.append("\(Int(t.rounded()))°") }
            if let t = attributes["temperature"]?.doubleValue {
                parts.append("→ \(Int(t.rounded()))°")
            } else if let lo = attributes["target_temp_low"]?.doubleValue,
                      let hi = attributes["target_temp_high"]?.doubleValue {
                parts.append("→ \(Int(lo.rounded()))–\(Int(hi.rounded()))°")
            }
            return parts.joined(separator: " · ")
        case "sensor":
            return unit.isEmpty ? state : "\(state) \(unit)"
        case "scene", "script":
            return "Activate"
        default:
            return state.replacingOccurrences(of: "_", with: " ").capitalized
        }
    }
}


/// SF Symbol for a Home Assistant weather condition. `night` swaps the sun for the moon where one exists.
func weatherSymbol(_ condition: String, night: Bool) -> String {
    switch condition {
    case "clear-night": return "moon.stars.fill"
    case "sunny": return night ? "moon.stars.fill" : "sun.max.fill"
    case "partlycloudy": return night ? "cloud.moon.fill" : "cloud.sun.fill"
    case "cloudy": return "cloud.fill"
    case "fog": return "cloud.fog.fill"
    case "hail": return "cloud.hail.fill"
    case "lightning": return "cloud.bolt.fill"
    case "lightning-rainy": return "cloud.bolt.rain.fill"
    case "pouring": return "cloud.heavyrain.fill"
    case "rainy": return "cloud.rain.fill"
    case "snowy": return "cloud.snow.fill"
    case "snowy-rainy": return "cloud.sleet.fill"
    case "windy", "windy-variant": return "wind"
    case "exceptional": return "exclamationmark.triangle.fill"
    default: return "cloud.sun.fill"
    }
}
