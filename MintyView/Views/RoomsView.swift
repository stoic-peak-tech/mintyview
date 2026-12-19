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
    @State private var editingAway = false
    @AppStorage("forceAway") private var forceAway = false

    var body: some View {
        ScrollView {
            VStack(spacing: 50) {
                header

                group("Connection") {
                    Button(ConnectionConfig.savedAwayURLString.isEmpty ? "Set away address" : "Change away address") {
                        editingAway = true
                    }
                    if !ConnectionConfig.savedAwayURLString.isEmpty {
                        Toggle("Use away address only (for testing)", isOn: $forceAway)
                            .frame(maxWidth: 800)
                            .onChange(of: forceAway) { store.start() }
                    }
                    Button("Reconnect") { store.start() }
                }

                group("Devices") {
                    Toggle("Show offline and system devices", isOn: $store.showHidden)
                        .frame(maxWidth: 800)
                    if !store.userHidden.isEmpty {
                        Button("Show hidden devices (\(store.userHidden.count))") { store.resetHidden() }
                    }
                }

                group("Doorbell") {
                    Toggle("Doorbell motion and package banners", isOn: $store.bannersEnabled)
                        .frame(maxWidth: 800)
                    HStack(spacing: 30) {
                        Button("Test doorbell popup") { store.showDoorbell() }
                        Button("Test event banner") { store.testBanner() }
                    }
                }

                group("Account") {
                    Button("Sign Out", role: .destructive) { confirm = true }
                }
            }
            .padding(.vertical, 40)
            .frame(maxWidth: .infinity)
        }
        .sheet(isPresented: $editingAway) {
            AwayAddressSheet { store.start() }
        }
        .confirmationDialog("Remove saved connection?", isPresented: $confirm) {
            Button("Sign Out", role: .destructive) { store.signOut() }
            Button("Cancel", role: .cancel) {}
        }
    }

    /// Title and connection info. Focusable (without a visible highlight) so moving Up from the first
    /// button scrolls the page back to the top, which brings the tab bar back.
    private var header: some View {
        VStack(spacing: 10) {
            Text("Minty View").font(.largeTitle.weight(.light))
            Text(ConnectionConfig.savedURLString).foregroundStyle(.secondary)
            if let away = URL(string: ConnectionConfig.savedAwayURLString), let host = away.host {
                Text("Away address: \(host)").font(.footnote).foregroundStyle(.secondary)
            }
            if let active = store.activeBaseURL {
                Text("Connected via \(active.host ?? active.absoluteString)")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Text("\(store.entities.count) entities · \(store.areas.count) rooms")
                .font(.footnote).foregroundStyle(.secondary)
        }
        .focusable()
        .focusEffectDisabled()
    }

    private func group<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 24) {
            SectionTitle(title)
            content()
        }
    }
}

/// Lets you set or clear the away address. Easiest: open the address on your phone and paste it there.
struct AwayAddressSheet: View {
    var onSaved: () -> Void
    @Environment(\.dismiss) private var dismiss
    @StateObject private var pairing = PairingServer()
    @State private var text = ConnectionConfig.savedAwayURLString
    @State private var error: String?

    var body: some View {
        VStack(spacing: 28) {
            Text("Away address").font(.title.weight(.light))
            Text("Used when your home address can't be reached, for example your Nabu Casa address while you travel. Use an https address.")
                .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 900)

            if let address = pairing.address {
                HStack(spacing: 50) {
                    if let qr = SetupView.qrImage(address) {
                        Image(uiImage: qr)
                            .interpolation(.none)
                            .resizable()
                            .frame(width: 200, height: 200)
                            .padding(10)
                            .background(Color.white, in: RoundedRectangle(cornerRadius: 14))
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Easiest: paste it from your phone").font(.headline)
                        Text("Scan the code or open \(address)").font(.callout)
                        Text("PIN  \(pairing.pin)").font(.title2.weight(.semibold)).foregroundStyle(Theme.mint)
                    }
                }
            }

            TextField("Or type it: https://xxxx.ui.nabu.casa", text: $text)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .frame(maxWidth: 900)
            if let error { Text(error).foregroundStyle(.red) }
            HStack(spacing: 40) {
                Button("Save") {
                    if ConnectionConfig.setAway(text) {
                        onSaved()
                        dismiss()
                    } else {
                        error = "That address isn't valid."
                    }
                }
                Button("Remove away address") {
                    _ = ConnectionConfig.setAway("")
                    onSaved()
                    dismiss()
                }
                Button("Cancel") { dismiss() }
            }
        }
        .padding(60)
        .onAppear {
            pairing.awayOnly = true
            pairing.onAway = { a in
                if ConnectionConfig.setAway(a) {
                    onSaved()
                    dismiss()
                }
            }
            pairing.start()
        }
        .onDisappear { pairing.stop() }
    }
}
