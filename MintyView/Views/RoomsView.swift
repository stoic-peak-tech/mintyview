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
    @State private var picking = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 40) {
                let scenes = store.all(domains: ["scene"]).sorted { $0.name < $1.name }
                let scripts = store.all(domains: ["script"]).sorted { $0.name < $1.name }
                if !scenes.isEmpty || !scripts.isEmpty {
                    VStack(alignment: .leading, spacing: 20) {
                        SectionTitle("Scenes")
                        Button(picking ? "Done" : "Choose for Home") { picking.toggle() }
                        if picking {
                            Text("Select the scenes and scripts you want on the Home screen.")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }
                if !scenes.isEmpty {
                    EntityGrid(entities: scenes, pick: picking ? .favorite : nil)
                }
                if !scripts.isEmpty {
                    SectionTitle("Scripts")
                    EntityGrid(entities: scripts, pick: picking ? .favorite : nil)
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
            Toggle("Show offline and system devices", isOn: $store.showHidden)
                .frame(maxWidth: 800)
            if !store.userHidden.isEmpty {
                Button("Show hidden devices (\(store.userHidden.count))") { store.resetHidden() }
            }
            Toggle("Doorbell motion and package banners", isOn: $store.bannersEnabled)
                .frame(maxWidth: 800)
            Button("Test doorbell popup") { store.showDoorbell() }
            Button("Test event banner") { store.testBanner() }
            Button("Reconnect") { store.start() }
            Button("Sign Out", role: .destructive) { confirm = true }
        }
        .confirmationDialog("Remove saved connection?", isPresented: $confirm) {
            Button("Sign Out", role: .destructive) { store.signOut() }
            Button("Cancel", role: .cancel) {}
        }
    }
}
