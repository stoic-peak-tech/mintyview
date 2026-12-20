import SwiftUI

struct DashboardView: View {
    @EnvironmentObject var store: HomeStore
    @State private var editingSensors = false

    var body: some View {
        let lights = store.all(domains: ["light"]).filter { !$0.isDeviceScreen }
        let lightsOn = lights.filter { $0.isOn }
        let unlocked = store.all(domains: ["lock"]).filter { $0.isOn }
        let openCovers = store.all(domains: ["cover"]).filter { $0.isOn }
        let people = store.all(domains: ["person"])
        let sensors = store.entities.values
            .filter { $0.isClimateSensor && store.visible($0) }
            .sorted { (store.areaName(for: $0) ?? "~", $0.name) < (store.areaName(for: $1) ?? "~", $1.name) }
        let players = store.all(domains: ["media_player"]).filter { $0.state == "playing" || $0.state == "paused" }

        ScrollView {
            VStack(alignment: .leading, spacing: 56) {
                // Focusable (but invisible to the focus effect) so Up from the first card scrolls back
                // to the top, which is what reveals the tab bar again.
                header
                    .focusable()
                    .focusEffectDisabled()

                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Theme.gridSpacing), count: 4), spacing: Theme.gridSpacing) {
                    SummaryTile(icon: "lightbulb.fill", title: "Lights on",
                                value: "\(lightsOn.count) of \(lights.count)",
                                footnote: lightsOn.isEmpty ? "All off" : "")

                    SummaryTile(icon: unlocked.isEmpty ? "lock.fill" : "lock.open.fill", title: "Locks",
                                value: unlocked.isEmpty ? "All locked" : "\(unlocked.count) unlocked",
                                footnote: unlocked.map(\.name).joined(separator: ", "))

                    SummaryTile(icon: "blinds.horizontal.open", title: "Covers",
                                value: openCovers.isEmpty ? "All closed" : "\(openCovers.count) open",
                                footnote: openCovers.map(\.name).joined(separator: ", "))

                    SummaryTile(icon: "person.2.fill", title: "Home",
                                value: people.filter { $0.state == "home" }.map(\.name).joined(separator: ", ").nonEmpty ?? "Nobody",
                                footnote: "")
                }

                let allFavs = store.favoriteEntities()
                let sceneFavs = allFavs.filter { ["scene", "script"].contains($0.domain) }
                    .sorted { $0.name < $1.name }
                let favs = allFavs.filter { !["scene", "script", "climate"].contains($0.domain) }
                let thermostats = store.all(domains: ["climate"])

                if !sceneFavs.isEmpty {
                    section("Scenes")
                    EntityGrid(entities: sceneFavs)
                }

                if !thermostats.isEmpty {
                    section("Thermostats")
                    EntityGrid(entities: thermostats, showArea: true)
                }

                if !favs.isEmpty {
                    section("Favorites")
                    EntityGrid(entities: favs, showArea: true)
                } else if sceneFavs.isEmpty {
                    Text("Tip: open a room and select Favorites to put devices here. Pick scenes on the Scenes tab.")
                        .font(.footnote).foregroundStyle(.secondary)
                }

                if !sensors.isEmpty {
                    let pinned = sensors.filter { store.pinnedSensors.contains($0.entityId) }
                    VStack(alignment: .leading, spacing: 20) {
                        section("Climate & Sensors")
                        Button(editingSensors ? "Done" : "Choose sensors") { editingSensors.toggle() }
                    }
                    if editingSensors {
                        Text("Select the sensors you want on this screen.")
                            .font(.footnote).foregroundStyle(.secondary)
                        EntityGrid(entities: sensors, showArea: true, pick: .sensor)
                    } else if pinned.isEmpty {
                        Text("No sensors chosen yet. Select Choose sensors to add some.")
                            .foregroundStyle(.secondary)
                    } else {
                        EntityGrid(entities: pinned, showArea: true)
                    }
                }

                if !players.isEmpty {
                    section("Media")
                    EntityGrid(entities: players)
                }

                let fansOn = store.all(domains: ["fan"]).filter { $0.isOn }
                let onNow = lightsOn + fansOn
                if !onNow.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        section("Lights and Fans Currently On")
                        Text("Select one to turn it off. It will disappear from this list.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    EntityGrid(entities: Array(onNow.prefix(12)))
                }
            }
            .padding(60)
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading) {
                Text(Date.now, style: .time).font(.system(size: 76, weight: .ultraLight))
                Text(greeting).font(.title3).foregroundStyle(.secondary)
                statusLine.font(.footnote)
            }
            Spacer()
            if let w = store.all(domains: ["weather"]).first {
                HStack(spacing: 16) {
                    Image(systemName: weatherSymbol(w.state, night: store.entities["sun.sun"]?.state == "below_horizon")).font(.largeTitle).foregroundStyle(Theme.mint)
                    VStack(alignment: .leading) {
                        if let t = w.attributes["temperature"]?.doubleValue {
                            Text("\(Int(t.rounded()))°").font(.title).bold()
                        }
                        Text(w.state.replacingOccurrences(of: "-", with: " ").capitalized)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var statusLine: some View {
        switch store.status {
        case .connected: Label("Connected", systemImage: "circle.fill").foregroundStyle(Theme.mint)
        case .connecting: Label("Connecting…", systemImage: "arrow.triangle.2.circlepath").foregroundStyle(.secondary)
        case .disconnected: Label("Disconnected", systemImage: "wifi.slash").foregroundStyle(.secondary)
        case .failed(let m): Label(m, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
        }
    }

    private var greeting: String {
        let h = Calendar.current.component(.hour, from: Date())
        switch h {
        case 5..<12: return "Good morning"
        case 12..<17: return "Good afternoon"
        default: return "Good evening"
        }
    }

    private func section(_ title: String) -> some View {
        SectionTitle(title)
    }
}

struct SummaryTile: View {
    let icon: String
    let title: String
    let value: String
    let footnote: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: icon).font(.title2).foregroundStyle(Theme.mint)
            Text(title).font(.footnote).foregroundStyle(.secondary)
            Text(value).font(.title3.weight(.medium)).lineLimit(2)
            Text(footnote).font(.caption).foregroundStyle(.secondary).lineLimit(2)
        }
        .frame(maxWidth: .infinity, minHeight: 180, alignment: .leading)
        .padding(20)
    }
}

private extension String {
    var nonEmpty: String? { isEmpty ? nil : self }
}
