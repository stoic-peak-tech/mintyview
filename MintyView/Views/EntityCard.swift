import SwiftUI

enum PickKind { case sensor, favorite }

struct EntityCard: View {
    let entity: HAEntity
    var showArea = false
    var pick: PickKind? = nil
    @EnvironmentObject var store: HomeStore
    @State private var showDetail = false
    @State private var confirmUnlock = false
    @State private var justRan = false

    var body: some View {
        Button(action: primary) {
            VStack(spacing: 12) {
                if showArea, let area = store.areaName(for: entity) {
                    Text(area.uppercased())
                        .font(.caption2.weight(.semibold))
                        .tracking(2)
                        .foregroundStyle(Theme.mint)
                }
                Image(systemName: entity.systemImage)
                    .font(.system(size: 44, weight: .light))
                    .foregroundStyle(tint)
                Text(entity.name)
                    .font(.callout.weight(.medium))
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                if justRan {
                    Label("Activated", systemImage: "checkmark")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.mint)
                } else {
                    Text(entity.stateText)
                        .font(.footnote)
                        .foregroundStyle(entity.isOn ? tint : .secondary)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 190)
            .padding(16)
        }
        .buttonStyle(.card)
        .overlay(alignment: .topTrailing) {
            if let pick {
                Image(systemName: pickIcon(pick))
                    .font(.title3)
                    .foregroundStyle(isPicked(pick) ? Theme.mint : Color.secondary)
                    .padding(18)
            }
        }
        .opacity(entity.isUnavailable ? 0.5 : 1)
        .contextMenu {
            Button("Details") { showDetail = true }
            Button(store.favorites.contains(entity.entityId) ? "Remove from Favorites" : "Add to Favorites") {
                store.toggleFavorite(entity)
            }
            Button("Hide from Minty View", role: .destructive) { store.hide(entity) }
        }
        .sheet(isPresented: $showDetail) {
            DetailView(entityId: entity.entityId)
                .environmentObject(store)
        }
        .confirmationDialog("Unlock \(entity.name)?", isPresented: $confirmUnlock) {
            Button("Unlock", role: .destructive) { store.toggle(entity) }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func isPicked(_ k: PickKind) -> Bool {
        switch k {
        case .sensor: return store.pinnedSensors.contains(entity.entityId)
        case .favorite: return store.favorites.contains(entity.entityId)
        }
    }

    private func pickIcon(_ k: PickKind) -> String {
        switch k {
        case .sensor: return isPicked(k) ? "checkmark.circle.fill" : "circle"
        case .favorite: return isPicked(k) ? "star.fill" : "star"
        }
    }

    private var tint: Color {
        guard entity.isOn else { return .secondary }
        switch entity.domain {
        case "light": return Theme.warm
        case "lock": return Theme.alert
        default: return Theme.mint
        }
    }

    private func primary() {
        if let pick {
            switch pick {
            case .sensor: store.togglePin(entity)
            case .favorite: store.toggleFavorite(entity)
            }
            return
        }
        switch entity.domain {
        case "climate", "sensor", "weather", "person", "binary_sensor":
            showDetail = true
        case "lock":
            if entity.isOn { store.toggle(entity) } else { confirmUnlock = true }
        case "scene", "script":
            store.toggle(entity)
            justRan = true
            Task {
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                justRan = false
            }
        default:
            store.toggle(entity)
        }
    }
}

/// A grid of cards, four across. Built from plain rows (not a lazy grid) so every card exists
/// right away and the tvOS focus engine can always move to it.
struct EntityGrid: View {
    let entities: [HAEntity]
    var showArea = false
    var pick: PickKind? = nil
    private let columnCount = 4

    private var rows: [[HAEntity]] {
        stride(from: 0, to: entities.count, by: columnCount).map {
            Array(entities[$0..<min($0 + columnCount, entities.count)])
        }
    }

    var body: some View {
        VStack(spacing: Theme.gridSpacing) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: Theme.gridSpacing) {
                    ForEach(row) { EntityCard(entity: $0, showArea: showArea, pick: pick) }
                    ForEach(0..<(columnCount - row.count), id: \.self) { _ in
                        Color.clear.frame(maxWidth: .infinity, minHeight: 1)
                    }
                }
            }
        }
    }
}
