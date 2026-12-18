import SwiftUI

/// A tvOS-friendly slider: focus it, then press left/right on the remote to change the value.
/// Sends the final value shortly after you stop pressing, so Home Assistant isn't flooded.
struct LevelSlider: View {
    let title: String
    let value: Int
    let range: ClosedRange<Int>
    let step: Int
    var suffix: String = ""
    let onCommit: (Int) -> Void

    @State private var local: Int?
    @State private var pending: Task<Void, Never>?
    @FocusState private var focused: Bool

    private var shown: Int { local ?? value }

    private var fraction: Double {
        let span = Double(range.upperBound - range.lowerBound)
        guard span > 0 else { return 0 }
        return min(1, max(0, Double(shown - range.lowerBound) / span))
    }

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Text(title).font(.callout).foregroundStyle(.secondary)
                Spacer()
                Text("\(shown)\(suffix)").font(.title3.weight(.medium))
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.15))
                    Capsule().fill(Theme.mint).frame(width: max(24, geo.size.width * fraction))
                }
            }
            .frame(height: 24)
        }
        .padding(24)
        .frame(maxWidth: 800)
        .background(focused ? Color.white.opacity(0.14) : Color.white.opacity(0.05),
                    in: RoundedRectangle(cornerRadius: 20))
        .scaleEffect(focused ? 1.03 : 1)
        .animation(.easeOut(duration: 0.15), value: focused)
        .focusable()
        .focused($focused)
        .onMoveCommand { dir in
            switch dir {
            case .left: adjust(-step)
            case .right: adjust(step)
            default: break
            }
        }
        .onChange(of: value) { local = nil }
    }

    private func adjust(_ delta: Int) {
        let next = min(range.upperBound, max(range.lowerBound, shown + delta))
        guard next != shown else { return }
        local = next
        pending?.cancel()
        pending = Task {
            try? await Task.sleep(nanoseconds: 350_000_000)
            if Task.isCancelled { return }
            onCommit(next)
        }
    }
}
