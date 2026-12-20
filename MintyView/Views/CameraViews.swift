import SwiftUI
import AVKit
import UIKit

/// A small, non-blocking notice shown in the corner of the screen.
struct Banner: Identifiable, Equatable {
    let id = UUID()
    let icon: String
    let title: String
    let detail: String
}

struct DoorbellEvent {
    let icon: String
    let title: String
    /// Minimum seconds between banners of this kind, so a busy sensor doesn't spam the screen.
    let cooldown: TimeInterval

    /// Picks an icon, title and quiet period from the sensor's entity id.
    static func guess(for entityId: String) -> DoorbellEvent {
        let id = entityId.lowercased()
        let name = DoorbellConfig.title
        if id.contains("package") && (id.contains("taken") || id.contains("pick") || id.contains("removed")) {
            return DoorbellEvent(icon: "shippingbox", title: "Package picked up", cooldown: 0)
        }
        if id.contains("package") || id.contains("parcel") {
            return DoorbellEvent(icon: "shippingbox.fill", title: "Package delivered", cooldown: 0)
        }
        if id.contains("person") || id.contains("human") {
            return DoorbellEvent(icon: "person.fill", title: "Person at the \(name)", cooldown: 30)
        }
        if id.contains("motion") {
            return DoorbellEvent(icon: "figure.walk.motion", title: "Motion at the \(name)", cooldown: 120)
        }
        if id.contains("pet") || id.contains("animal") {
            return DoorbellEvent(icon: "pawprint.fill", title: "Animal at the \(name)", cooldown: 120)
        }
        return DoorbellEvent(icon: "bell.fill", title: "Activity at the \(name)", cooldown: 60)
    }
}

/// The doorbell and camera choices, saved on this Apple TV. Nothing is set until the person picks them in
/// Settings > Doorbell (the Cameras tab offers the same setup the first time).
enum DoorbellConfig {
    private static let d = UserDefaults.standard

    /// The doorbell's camera entity, or nil until chosen.
    static var camera: String? {
        get { d.string(forKey: "dbCamera") }
        set { set(newValue, "dbCamera") }
    }
    /// Sensor that turns on when the button is pressed (opens the full popup).
    static var ring: String? {
        get { d.string(forKey: "dbRing") }
        set { set(newValue, "dbRing") }
    }
    /// Sensors that raise a corner banner when they turn on.
    static var eventSensors: [String] {
        get { d.stringArray(forKey: "dbEvents") ?? [] }
        set { d.set(newValue, forKey: "dbEvents") }
    }
    static var title: String {
        get { d.string(forKey: "dbTitle") ?? "Front Door" }
        set { d.set(newValue.trimmingCharacters(in: .whitespaces).isEmpty ? "Front Door" : newValue, forKey: "dbTitle") }
    }
    /// Dual-lens doorbells send two views stacked in one frame with a dead gap between them.
    static var dualLens: Bool {
        get { d.bool(forKey: "dbDual") }
        set { d.set(newValue, forKey: "dbDual") }
    }
    /// Show the two views side by side (uses a landscape TV better) instead of stacked.
    static var sideBySide: Bool {
        get { (d.object(forKey: "dbSide") as? Bool) ?? true }
        set { d.set(newValue, forKey: "dbSide") }
    }
    static var isConfigured: Bool { camera != nil }

    private static func set(_ value: String?, _ key: String) {
        if let value { d.set(value, forKey: key) } else { d.removeObject(forKey: key) }
    }

    /// Banner settings for each chosen event sensor. The icon, title and quiet period come from the sensor's name.
    static var events: [String: DoorbellEvent] {
        var out: [String: DoorbellEvent] = [:]
        for id in eventSensors { out[id] = DoorbellEvent.guess(for: id) }
        return out
    }

    /// Where the top view ends and the bottom view starts, as fractions of the frame height.
    static let topFraction: CGFloat = 0.50
    static let bottomStart: CGFloat = 0.59
    /// Width / height of the full stacked video frame.
    static let videoAspect: CGFloat = 0.728
}

/// Front view on the left, package view on the right, both from one tall dual-lens frame.
struct DualLensSideBySide<Content: View>: View {
    var top: CGFloat = DoorbellConfig.topFraction
    var bottomStart: CGFloat = DoorbellConfig.bottomStart
    var aspect: CGFloat = DoorbellConfig.videoAspect
    var gap: CGFloat = 28
    var margin: CGFloat = 60
    /// Room kept free at the top for the title and LIVE badge.
    var headerInset: CGFloat = 120
    @ViewBuilder let content: () -> Content

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            // Height of the full source frame at the largest size where both halves fit.
            let vh = min((w - 2 * margin - gap) / (2 * aspect), (h - 2 * margin - headerInset) / top)
            let vw = aspect * vh
            // The package view is shorter in the source, so scale it up to match the front view's height.
            let k = top / (1 - bottomStart)
            HStack(alignment: .center, spacing: gap) {
                content()
                    .frame(width: vw, height: vh)
                    .frame(width: vw, height: vh * top, alignment: .top)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                content()
                    .frame(width: vw * k, height: vh * k)
                    .frame(width: vw, height: vh * top, alignment: .bottom)  // trims the sides a little
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 16))
            }
            .frame(width: w, height: h - headerInset)
            .padding(.top, headerInset)
            .frame(width: w, height: h, alignment: .top)
        }
    }
}

/// Shows the top and bottom views of a dual-lens frame with the dead gap between them removed.
/// Expects its content to be sized "fit" so the fractions line up with the frame height.
struct DualLensCrop<Content: View>: View {
    var top: CGFloat = DoorbellConfig.topFraction
    var bottomStart: CGFloat = DoorbellConfig.bottomStart
    var gap: CGFloat = 10
    @ViewBuilder let content: () -> Content

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let composite = h * (top + 1 - bottomStart) + gap
            let scale = composite > 0 ? h / composite : 1
            VStack(spacing: gap) {
                content()
                    .frame(width: w, height: h)
                    .frame(width: w, height: h * top, alignment: .top)
                    .clipped()
                content()
                    .frame(width: w, height: h)
                    .frame(width: w, height: h * (1 - bottomStart), alignment: .bottom)
                    .clipped()
            }
            .scaleEffect(scale)   // grow the trimmed picture back to full height
            .frame(width: w, height: h)
        }
    }
}

/// Bare video layer (no AVPlayerViewController), so SwiftUI controls can sit on top and take focus.
struct BannerView: View {
    let banner: Banner

    var body: some View {
        HStack(spacing: 20) {
            Image(systemName: banner.icon)
                .font(.title2)
                .foregroundStyle(Theme.mint)
            VStack(alignment: .leading, spacing: 4) {
                Text(banner.title).font(.headline)
                Text(banner.detail).font(.footnote).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 20)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(Theme.mint.opacity(0.4), lineWidth: 1))
        .shadow(radius: 20)
    }
}

final class PlayerUIView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
}

struct PlayerView: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> PlayerUIView {
        let v = PlayerUIView()
        v.playerLayer.player = player
        v.playerLayer.videoGravity = .resizeAspect
        v.isUserInteractionEnabled = false
        return v
    }

    func updateUIView(_ v: PlayerUIView, context: Context) {
        v.playerLayer.player = player
    }
}

/// What the full-screen camera cover should show.
struct LiveRequest: Identifiable {
    let id = UUID()
    let entityId: String
    let title: String
    var autoDismiss = false
}

/// A still image from a camera, refreshed every few seconds.
struct SnapshotView: View {
    let entityId: String
    var interval: Double = 5
    /// Show the whole picture scaled to fit (instead of filling and cropping).
    var fit = false
    /// For a tall dual-lens frame: keep only this top fraction (the front view), shown whole.
    var topFraction: CGFloat? = nil
    @EnvironmentObject var store: HomeStore
    @State private var image: UIImage?

    private var shown: UIImage? {
        guard let image else { return nil }
        guard let f = topFraction, let cg = image.cgImage else { return image }
        let rect = CGRect(x: 0, y: 0, width: CGFloat(cg.width), height: (CGFloat(cg.height) * f).rounded())
        guard let part = cg.cropping(to: rect) else { return image }
        return UIImage(cgImage: part, scale: image.scale, orientation: image.imageOrientation)
    }

    var body: some View {
        Group {
            if let image = shown {
                if fit || topFraction != nil {
                    Image(uiImage: image).resizable().scaledToFit()
                } else {
                    Image(uiImage: image).resizable().scaledToFill()
                }
            } else {
                ZStack {
                    Color.white.opacity(0.06)
                    ProgressView()
                }
            }
        }
        .task(id: entityId) {
            while !Task.isCancelled {
                if let img = await store.cameraSnapshot(entityId) { image = img }
                try? await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))
            }
        }
    }
}

/// Full-screen camera view: snapshots until the live HLS stream starts playing.
struct CameraLiveView: View {
    let entityId: String
    let title: String
    var autoDismiss = false
    @EnvironmentObject var store: HomeStore
    @Environment(\.dismiss) private var dismiss
    @State private var player: AVPlayer?
    @State private var playing = false
    @State private var streamFailed = false

    private var crop: Bool { entityId == DoorbellConfig.camera && DoorbellConfig.dualLens }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if !playing {
                SnapshotView(entityId: entityId, interval: 2, fit: true)
                    .ignoresSafeArea()
            }
            if let player {
                Group {
                    if crop && DoorbellConfig.sideBySide {
                        DualLensSideBySide { PlayerView(player: player) }
                    } else if crop {
                        DualLensCrop { PlayerView(player: player) }
                    } else {
                        PlayerView(player: player)
                    }
                }
                .opacity(playing ? 1 : 0)
                .ignoresSafeArea()
            }
            VStack {
                HStack {
                    Color.clear.frame(width: 160, height: 1)  // balances the badge on the right
                    Spacer()
                    Label(title, systemImage: "bell.fill")
                        .font(.title2.weight(.medium))
                        .foregroundStyle(Theme.mint)
                    Spacer()
                    Text(playing ? "LIVE" : "SNAPSHOT")
                        .font(.caption.weight(.semibold))
                        .tracking(3)
                        .foregroundStyle(playing ? Theme.mint : Color.secondary)
                        .frame(width: 160, alignment: .trailing)
                }
                .padding(40)
                Spacer()
                if !playing {
                    HStack(spacing: 14) {
                        if !streamFailed { ProgressView() }
                        Text(streamFailed ? "Live view unavailable. Showing snapshots." : "Starting live view…")
                            .font(.callout)
                    }
                    .padding(.horizontal, 28)
                    .padding(.vertical, 16)
                    .background(.ultraThinMaterial, in: Capsule())
                    .padding(.bottom, 50)
                }
            }
        }
        .onExitCommand { dismiss() }
        .task {
            guard autoDismiss else { return }
            try? await Task.sleep(nanoseconds: 60_000_000_000)
            dismiss()
        }
        .task {
            guard let url = await store.streamURL(entityId) else { streamFailed = true; return }
            let p = AVPlayer(url: url)
            player = p
            p.play()
            while !Task.isCancelled {
                playing = p.timeControlStatus == .playing
                try? await Task.sleep(nanoseconds: 500_000_000)
            }
        }
        .onDisappear {
            player?.pause()
            player = nil
            playing = false
        }
    }
}

struct CamerasView: View {
    @EnvironmentObject var store: HomeStore
    @State private var settingUp = false

    /// Every camera Home Assistant reports, with the doorbell first.
    private var cameras: [HAEntity] {
        let all = store.entities.values.filter {
            $0.domain == "camera" && store.visible($0)
                && (store.showHidden || !$0.isScreenshotCamera || $0.entityId == DoorbellConfig.camera)
        }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        guard let door = DoorbellConfig.camera else { return all }
        return all.filter { $0.entityId == door } + all.filter { $0.entityId != door }
    }

    private func name(for e: HAEntity) -> String {
        e.entityId == DoorbellConfig.camera ? DoorbellConfig.title : e.name
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                SectionTitle("Cameras")
                if !DoorbellConfig.isConfigured && !cameras.isEmpty {
                    Button("Set up your doorbell (optional)") { settingUp = true }
                }
                if cameras.isEmpty {
                    Text("No cameras found in Home Assistant.").foregroundStyle(.secondary)
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Theme.gridSpacing), count: 2),
                          spacing: Theme.gridSpacing) {
                    ForEach(cameras) { cam in
                        Button {
                            store.liveView = LiveRequest(entityId: cam.entityId, title: name(for: cam))
                        } label: {
                            VStack(spacing: 0) {
                                SnapshotView(entityId: cam.entityId,
                                             topFraction: cam.entityId == DoorbellConfig.camera && DoorbellConfig.dualLens
                                                ? DoorbellConfig.topFraction : nil)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 360)
                                    .background(Color.black.opacity(0.35))
                                    .clipped()
                                Text(name(for: cam))
                                    .font(.callout.weight(.medium))
                                    .padding(18)
                            }
                        }
                        .buttonStyle(.card)
                        .contextMenu {
                            if cam.entityId != DoorbellConfig.camera {
                                Button("Hide this camera") { store.hide(cam) }
                            }
                        }
                    }
                }
            }
            .padding(60)
        }
        .sheet(isPresented: $settingUp) { DoorbellSetupSheet() }
    }
}
