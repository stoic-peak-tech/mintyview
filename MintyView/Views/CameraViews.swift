import SwiftUI
import AVKit
import UIKit

/// Entities for the Eufy doorbell. Change these if your entity IDs differ.
enum DoorbellConfig {
    static let camera = "camera.front_porch_doorbell"
    static let ring = "binary_sensor.front_porch_doorbell_doorbell"
    static let title = "Front Door"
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
    @EnvironmentObject var store: HomeStore
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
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

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            SnapshotView(entityId: entityId, interval: 2)
                .ignoresSafeArea()
            if let player {
                VideoPlayer(player: player)
                    .opacity(playing ? 1 : 0)
                    .ignoresSafeArea()
            }
            VStack {
                HStack {
                    Button { dismiss() } label: { Label("Close", systemImage: "xmark") }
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
    private let cameras = [DoorbellConfig.camera]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                SectionTitle("Cameras")
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Theme.gridSpacing), count: 2),
                          spacing: Theme.gridSpacing) {
                    ForEach(cameras, id: \.self) { id in
                        Button {
                            store.liveView = LiveRequest(entityId: id, title: DoorbellConfig.title)
                        } label: {
                            VStack(spacing: 0) {
                                SnapshotView(entityId: id)
                                    .frame(height: 360)
                                    .clipped()
                                Text(DoorbellConfig.title)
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
