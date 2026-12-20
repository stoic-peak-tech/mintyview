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
                            Text(deviceCount(items.count)).foregroundStyle(.secondary)
                        }
                    }
                }
                let other = store.unassignedControllables()
                if !other.isEmpty {
                    NavigationLink(value: HAArea(id: "__other", name: "Other")) {
                        HStack {
                            Text("Other")
                            Spacer()
                            Text(deviceCount(other.count)).foregroundStyle(.secondary)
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
    @State private var editingHome = false
    @AppStorage("forceAway") private var forceAway = false
    @State private var settingUpDoorbell = false

    var body: some View {
        ScrollView {
            VStack(spacing: 50) {
                header

                group("Connection") {
                    Button("Change server address") { editingHome = true }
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
                    Button(DoorbellConfig.isConfigured ? "Change doorbell and cameras" : "Set up doorbell") {
                        settingUpDoorbell = true
                    }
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
        .sheet(isPresented: $editingHome) {
            ServerAddressSheet { store.start() }
        }
        .sheet(isPresented: $settingUpDoorbell) {
            DoorbellSetupSheet()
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
            // The away address is never shown in full, so screenshots of Settings don't give it away.
            let awayHost = URL(string: ConnectionConfig.savedAwayURLString)?.host
            if awayHost != nil {
                Text("Away address: set").font(.footnote).foregroundStyle(.secondary)
            }
            if let active = store.activeBaseURL {
                Text("Connected via \(active.host == awayHost ? "away address" : (active.host ?? active.absoluteString))")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Text("\(store.entities.count) entities · \(store.areas.count) rooms")
                .font(.footnote).foregroundStyle(.secondary)
            Text(Self.buildInfo).font(.caption).foregroundStyle(.tertiary)
        }
        .focusable()
        .focusEffectDisabled()
    }

    /// Version and the time this build was made, so it's easy to tell which build is running.
    private static var buildInfo: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        var built = ""
        if let url = Bundle.main.executableURL,
           let date = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date {
            built = " · built " + date.formatted(date: .abbreviated, time: .shortened)
        }
        return "Version \(v)\(built)"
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
                    if let problem = ConnectionConfig.addressError(text) {
                        error = problem
                    } else if ConnectionConfig.setAway(text) {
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

/// Changes the home address without signing out. The saved token is reused and the new address is tested first.
struct ServerAddressSheet: View {
    var onSaved: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var text = ConnectionConfig.savedURLString
    @State private var error: String?
    @State private var testing = false

    var body: some View {
        VStack(spacing: 28) {
            Text("Server address").font(.title.weight(.light))
            Text("The address Minty View uses at home, for example homeassistant.local:8123 or 192.168.1.10:8123. Your access token stays as it is.")
                .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            TextField("homeassistant.local:8123", text: $text)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
            AddressSuggestions(text: $text)
            if let error {
                Text(error).foregroundStyle(.red).multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button(testing ? "Testing connection…" : "Test and save") { Task { await save(force: false) } }
                .disabled(testing)
            if error != nil {
                Button("Save anyway") { Task { await save(force: true) } }.disabled(testing)
            }
            Button("Cancel", role: .cancel) { dismiss() }
        }
        .padding(60)
    }

    private func save(force: Bool) async {
        error = nil
        guard let cfg = ConnectionConfig.load() else {
            error = "No saved token. Sign out and set up again."
            return
        }
        if let problem = ConnectionConfig.addressError(text) {
            error = problem
            return
        }
        guard let cleaned = ConnectionConfig.normalize(text), let url = URL(string: cleaned) else {
            error = "That address isn't valid."
            return
        }
        if !force {
            testing = true
            let failure = await ConnectionTest.run(urls: [url], token: cfg.token)
            testing = false
            if let failure {
                error = failure
                return
            }
        }
        _ = ConnectionConfig.setHome(cleaned)
        onSaved()
        dismiss()
    }
}

/// "1 device", "2 devices".
func deviceCount(_ n: Int) -> String { n == 1 ? "1 device" : "\(n) devices" }
