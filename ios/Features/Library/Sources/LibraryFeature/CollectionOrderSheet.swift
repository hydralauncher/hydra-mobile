import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

/// Reorders a collection's games: a list in edit mode, so every row shows the system's drag
/// handle. Android draws its own handles and drag gestures; VoiceOver gets Move up and Move down.
struct CollectionOrderSheet: View {
    let collectionName: String
    let games: [LibraryGame]
    let onSave: ([String]) -> Void
    let onCancel: () -> Void
    @State private var order: [LibraryGame]

    init(collectionName: String, games: [LibraryGame], onSave: @escaping ([String]) -> Void, onCancel: @escaping () -> Void) {
        self.collectionName = collectionName
        self.games = games
        self.onSave = onSave
        self.onCancel = onCancel
        _order = State(initialValue: games)
    }

    private var changed: Bool { order.map(\.game.id) != games.map(\.game.id) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(String(localized: "library_reorder_title", defaultValue: "Reorder games", bundle: #bundle))
                .font(HydraFont.titleLarge)
                .foregroundStyle(HydraColors.muted)
                .padding(.horizontal, 24)
                .padding(.top, 24)
                .accessibilityAddTraits(.isHeader)
            Text("Drag the handles to set the order of \(collectionName).", bundle: #bundle)
                .font(HydraFont.bodySmall)
                .foregroundStyle(HydraColors.secondary)
                .padding(.horizontal, 24)
                .padding(.top, 4)
                .padding(.bottom, 12)
            List {
                ForEach(Array(order.enumerated()), id: \.element.game.id) { index, game in
                    row(game, index: index)
                }
                .onMove { order.move(fromOffsets: $0, toOffset: $1) }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .environment(\.editMode, .constant(.active))
            HStack(spacing: 12) {
                Button(action: onCancel) { Text("Cancel", bundle: #bundle).frame(maxWidth: .infinity) }
                    .hydraButton(.outline)
                Button { onSave(order.map(\.game.id)) } label: { Text("Save order", bundle: #bundle).frame(maxWidth: .infinity) }
                    .hydraButton(.primary)
                    .disabled(!changed)
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 8)
        }
    }

    private func row(_ game: LibraryGame, index: Int) -> some View {
        HStack(spacing: 12) {
            GameCover(url: game.game.coverUrl, width: 36, classic: game.hasClassicCover)
            Text(game.game.title).font(HydraFont.body).foregroundStyle(HydraColors.muted).lineLimit(2)
        }
        .listRowBackground(HydraColors.surfaceLow)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(String(localized: "Move \(game.game.title)", bundle: #bundle))
        .accessibilityAction(named: Text("Move up", bundle: #bundle)) { if index > 0 { order.move(fromOffsets: [index], toOffset: index - 1) } }
        .accessibilityAction(named: Text("Move down", bundle: #bundle)) { if index < order.count - 1 { order.move(fromOffsets: [index], toOffset: index + 2) } }
    }
}

#Preview("Reorder") {
    CollectionOrderSheet(collectionName: "RPGs", games: Array(FakeData.libraryGames.prefix(3)), onSave: { _ in }, onCancel: {})
        .background(HydraColors.background)
        .preferredColorScheme(.dark)
}
