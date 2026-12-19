import SwiftUI
import AVKit
import UIKit

/// Entities for the Eufy doorbell. Change these if your entity IDs differ.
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
}

enum DoorbellConfig {
    /// Sensors that raise a corner banner when they turn on (the ring itself opens the full popup).
    static let events: [String: DoorbellEvent] = [
        "binary_sensor.front_porch_doorbell_person": DoorbellEvent(icon: "person.fill", title: "Person at the Front Door", cooldown: 30),
        "binary_sensor.front_porch_doorbell_motion": DoorbellEvent(icon: "figure.walk.motion", title: "Motion at the Front Door", cooldown: 120),
        "binary_sensor.front_porch_doorbell_package_delivered": DoorbellEvent(icon: "shippingbox.fill", title: "Package delivered", cooldown: 0),
        "binary_sensor.front_porch_doorbell_package_taken": DoorbellEvent(icon: "shippingbox", title: "Package picked up", cooldown: 0),
    ]

    static let camera = "camera.front_porch_doorbell"
    static let ring = "binary_sensor.front_porch_doorbell_doorbell"
    static let title = "Front Door"
    /// Additional (normal, single-lens) cameras to show on the Cameras tab, e.g. ["camera.garage"].
    static let extraCameras: [String] = []

    /// Dual-lens doorbells send two views stacked in one frame with a dead gap between them.
    /// These fractions (of the frame height) say where the top view ends and the bottom view starts.
    static let dualLens = true
    static let topFraction: CGFloat = 0.50
    static let bottomStart: CGFloat = 0.59
    /// Show the two views side by side (uses a landscape TV better) instead of stacked.
    static let sideBySide = true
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
    @EnvironmentObject var store: HomeStore
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                if fit {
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
            }
        }
        .onExitCommand { dismiss() }
        .task {
            guard autoDismiss else { return }
            try? await Task.sleep(nanoseconds: 60_000_000_000)
            dismiss()
        }
        .task {
            guard let url = await store.streamURL(entityId) else { return }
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
    private let cameras = [DoorbellConfig.camera] + DoorbellConfig.extraCameras

    private func name(for id: String) -> String {
        id == DoorbellConfig.camera ? DoorbellConfig.title : (store.entities[id]?.name ?? id)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                SectionTitle("Cameras")
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Theme.gridSpacing), count: 2),
                          spacing: Theme.gridSpacing) {
                    ForEach(cameras, id: \.self) { id in
                        Button {
                            store.liveView = LiveRequest(entityId: id, title: name(for: id))
                        } label: {
                            VStack(spacing: 0) {
                                SnapshotView(entityId: id)
                                    .frame(height: 360)
                                    .clipped()
                                Text(name(for: id))
                                    .font(.callout.weight(.medium))
                                    .padding(18)
                            }
                        }
                        .buttonStyle(.card)
                    }
                }
            }
            .padding(60)
        }
    }
}
