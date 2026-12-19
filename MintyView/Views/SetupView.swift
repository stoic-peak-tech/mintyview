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
                if ConnectionConfig.save(urlString: u, token: t, awayURLString: a) { store.start() }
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
            TextField("Away address, optional (https://xxxx.ui.nabu.casa)", text: $away)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
            SecureField("Long-lived access token", text: $token)

            if let error { Text(error).foregroundStyle(.red) }

            Button("Connect") {
                guard !url.isEmpty, !token.isEmpty else {
                    error = "Enter both an address and a token."
                    return
                }
                if ConnectionConfig.save(urlString: url, token: token, awayURLString: away) {
                    token = ""
                    store.start()
                } else {
                    error = "One of the addresses isn't valid."
                }
            }
        }
        .frame(width: 700)
    }

    static func qrImage(_ s: String) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(s.utf8)
        guard let out = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 10, y: 10)),
              let cg = CIContext().createCGImage(out, from: out.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}
