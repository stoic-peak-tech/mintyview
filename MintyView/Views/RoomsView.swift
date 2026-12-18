import SwiftUI

struct RoomsView: View {
    @EnvironmentObject var store: HomeStore

    var body: some View {
        NavigationStack {
            List {
                ForEach(store.areas.filter { !store.entities(inArea: $0.id).isEmpty }) { area in
                    let items = store.entities(inArea: area.id)
                    NavigationLink(value: area) {
                        HStack {
                            Text(area.name)
                            Spacer()
                            Text("\(items.count) devices").foregroundStyle(.secondary)
                        }
                    }
                }
                let other = store.unassignedControllables()
                if !other.isEmpty {
                    NavigationLink(value: HAArea(id: "__other", name: "Other")) {
                        HStack {
                            Text("Other")
                            Spacer()
                            Text("\(other.count) devices").foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("Rooms")
            .navigationDestination(for: HAArea.self) { area in
                RoomDetailView(area: area)
            }
        }
    }
}

struct RoomDetailView: View {
    let area: HAArea
    @EnvironmentObject var store: HomeStore
    @Environment(\.dismiss) private var dismiss
    @State private var picking = false

    private var items: [HAEntity] {
        area.id == "__other" ? store.unassignedControllables() : store.entities(inArea: area.id)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 40) {
                HStack {
                    Button { dismiss() } label: {
                        Label("Rooms", systemImage: "chevron.left")
                    }
                    Spacer()
                    Text(area.name).font(.largeTitle.weight(.light))
                    Spacer()
                    Button { picking.toggle() } label: {
                        Label(picking ? "Done" : "Favorites", systemImage: picking ? "checkmark" : "star")
                    }
                }
                if items.isEmpty {
                    Text("No controllable devices in this room.")
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 60)
                } else {
                    if picking {
                        Text("Select the devices you want on your Home screen.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    EntityGrid(entities: items, pick: picking ? .favorite : nil)
                }
            }
            .padding(60)
        }
    }
}

struct ScenesView: View {
    @EnvironmentObject var store: HomeStore

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 40) {
                let scenes = store.all(domains: ["scene"])
                let scripts = store.all(domains: ["script"])
                if !scenes.isEmpty {
                    SectionTitle("Scenes")
                    EntityGrid(entities: scenes)
                }
                if !scripts.isEmpty {
                    SectionTitle("Scripts")
                    EntityGrid(entities: scripts)
                }
                if scenes.isEmpty && scripts.isEmpty {
                    Text("No scenes or scripts found.").foregroundStyle(.secondary)
                }
            }
            .padding(60)
        }
    }
}

struct SettingsView: View {
    @EnvironmentObject var store: HomeStore
    @State private var confirm = false

    var body: some View {
        VStack(spacing: 40) {
            Text("Minty View").font(.largeTitle.weight(.light))
            Text(ConnectionConfig.savedURLString).foregroundStyle(.secondary)
            Text("\(store.entities.count) entities · \(store.areas.count) rooms").foregroundStyle(.secondary)
            Toggle("Show hidden and unavailable devices", isOn: $store.showHidden)
                .frame(maxWidth: 800)
            if !store.userHidden.isEmpty {
                Button("Unhide \(store.userHidden.count) devices I hid") { store.resetHidden() }
            }
            Button("Test doorbell popup") { store.showDoorbell() }
            Button("Reconnect") { store.start() }
            Button("Sign Out", role: .destructive) { confirm = true }
        }
        .confirmationDialog("Remove saved connection?", isPresented: $confirm) {
            Button("Sign Out", role: .destructive) { store.signOut() }
            Button("Cancel", role: .cancel) {}
        }
    }
}
