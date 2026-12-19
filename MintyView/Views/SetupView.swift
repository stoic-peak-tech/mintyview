import SwiftUI
import CoreImage.CIFilterBuiltins
import UIKit

struct SetupView: View {
    @EnvironmentObject var store: HomeStore
    @StateObject private var pairing = PairingServer()
    @State private var url = ConnectionConfig.savedURLString
    @State private var token = ""
    @State private var away = ConnectionConfig.savedAwayURLString
    @State private var error: String?
    @State private var testing = false
    @State private var canSaveAnyway = false

    var body: some View {
        VStack(spacing: 36) {
            Image(systemName: "leaf.fill").font(.system(size: 80)).foregroundStyle(Theme.mint)
            Text("Minty View").font(.largeTitle.weight(.light))
            Text("Connect to Home Assistant").font(.title3).foregroundStyle(.secondary)

            HStack(alignment: .top, spacing: 80) {
                pairingPanel
                manualPanel
            }
        }
        .padding(60)
        .onAppear {
            pairing.onCredentials = { u, t, a in
                guard let homeString = ConnectionConfig.normalize(u), let home = URL(string: homeString) else {
                    return "The Home Assistant address isn't valid."
                }
                var urls = [home]
                if !a.isEmpty {
                    guard let awayString = ConnectionConfig.normalize(a, defaultScheme: "https"),
                          let awayURL = URL(string: awayString) else {
                        return "The away address isn't valid."
                    }
                    urls.append(awayURL)
                }
                if let failure = await ConnectionTest.run(urls: urls, token: t) { return failure }
                guard ConnectionConfig.save(urlString: u, token: t, awayURLString: a) else {
                    return "Those details couldn't be saved."
                }
                store.start()
                return nil
            }
            pairing.start()
        }
        .onDisappear { pairing.stop() }
    }

    private var pairingPanel: some View {
        VStack(spacing: 18) {
            SectionTitle("Easiest: use your phone or computer")
            if let address = pairing.address {
                if let qr = Self.qrImage(address) {
                    Image(uiImage: qr)
                        .interpolation(.none)
                        .resizable()
                        .frame(width: 260, height: 260)
                        .padding(12)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 16))
                }
                Text(address).font(.callout)
                Text("PIN  \(pairing.pin)").font(.title2.weight(.semibold)).foregroundStyle(Theme.mint)
                Text("Scan the code or open the address, then paste your URL and token.")
                    .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
            } else {
                Text("Starting pairing…").foregroundStyle(.secondary)
            }
        }
        .frame(width: 520)
    }

    private var manualPanel: some View {
        VStack(spacing: 24) {
            SectionTitle("Or type it here")
            TextField("Server address (homeassistant.local:8123)", text: $url)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
            AddressSuggestions(text: $url)
            TextField("Away address, optional (https://xxxx.ui.nabu.casa)", text: $away)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
            SecureField("Long-lived access token", text: $token)

            if let error {
                Text(error).foregroundStyle(.red).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            }

            Button(testing ? "Testing connection…" : "Connect") {
                Task { await connect(force: false) }
            }
            .disabled(testing)

            if canSaveAnyway {
                Button("Save anyway") { Task { await connect(force: true) } }
                    .disabled(testing)
            }
        }
        .frame(width: 700)
    }

    /// Tests the entered details first, so a typo is caught here instead of leaving you on a dead dashboard.
    private func connect(force: Bool) async {
        error = nil
        let cleanToken = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !url.isEmpty, !cleanToken.isEmpty else {
            error = "Enter both an address and a token."
            return
        }
        if let problem = ConnectionConfig.addressError(url) ?? ConnectionConfig.addressError(away)
                        ?? ConnectionConfig.tokenError(cleanToken) {
            error = problem
            return
        }
        guard let homeString = ConnectionConfig.normalize(url), let home = URL(string: homeString) else {
            error = "The server address isn't valid."
            return
        }
        var urls = [home]
        if !away.trimmingCharacters(in: .whitespaces).isEmpty {
            guard let awayString = ConnectionConfig.normalize(away, defaultScheme: "https"),
                  let awayURL = URL(string: awayString) else {
                error = "The away address isn't valid."
                return
            }
            urls.append(awayURL)
        }

        if !force {
            testing = true
            let failure = await ConnectionTest.run(urls: urls, token: cleanToken)
            testing = false
            if let failure {
                error = failure
                canSaveAnyway = true
                return
            }
        }

        if ConnectionConfig.save(urlString: url, token: cleanToken, awayURLString: away) {
            token = ""
            canSaveAnyway = false
            store.start()
        } else {
            error = "One of the addresses isn't valid."
        }
    }

    static func qrImage(_ s: String) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(s.utf8)
        guard let out = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 10, y: 10)),
              let cg = CIContext().createCGImage(out, from: out.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}

/// One-press common addresses, so nobody has to type them with the remote.
struct AddressSuggestions: View {
    @Binding var text: String

    var body: some View {
        HStack(spacing: 20) {
            ForEach(["homeassistant.local", "homeassistant.local:8123"], id: \.self) { suggestion in
                Button(suggestion) { text = suggestion }
                    .font(.footnote)
            }
        }
    }
}
