import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

/// Bottom sheets the Library tab can show; one at a time. Android's `LibrarySheet`, plus the form
/// dialogs (name, playtime, reset achievements) that need inline validation and so can't be alerts.
enum LibrarySheet: Identifiable, Hashable {
    case gameCollection(String)
    case sortFilter
    case collectionOptions(String)
    case reorderCollection(String)
    case createCollection(addGameId: String?)
    case renameCollection(String)
    case resetAchievements(String)
    case updatePlaytime(String)
    case resetPlaytime(String)

    var id: Self { self }
}

/// Plain yes/no questions, shown as system alerts.
enum LibraryAlert: Identifiable, Hashable {
    case removeGame(String)
    case deleteCollection(String)
    case resetCollectionOrder(String)

    var id: Self { self }
}

/// What's open on the Library tab. Android's `sheet`, `dialog` and `properties` state.
@MainActor @Observable
final class LibraryNav {
    var sheet: LibrarySheet?
    var alert: LibraryAlert?
    /// The game whose Properties page is pushed.
    var properties: String?
    private var afterSheet: (() -> Void)?
    /// A sheet is on its way out; further taps on it are ignored.
    private(set) var dismissing = false

    /// Android's `dismiss(then)`: closes the sheet, then runs `then` once it's gone, so an alert or
    /// the next sheet never fights the one leaving. A second tap while the sheet animates away is
    /// ignored, as Android's `dismissing` guard does.
    func closeSheet(then: @escaping () -> Void = {}) {
        guard !dismissing else { return }
        guard sheet != nil else { return then() }
        dismissing = true
        afterSheet = then
        sheet = nil
    }

    func sheetDismissed() {
        dismissing = false
        let next = afterSheet
        afterSheet = nil
        next?()
    }
}

typealias SheetDismiss = @MainActor (@escaping () -> Void) -> Void

// MARK: - Game menu

extension View {
    public func libraryGameMenu(gameId: String, dependencies: HydraDependencies) -> some View {
        modifier(LibraryGameMenu(gameId: gameId, dependencies: dependencies))
    }

    func gameMenuHost(model: LibraryViewModel, nav: LibraryNav, dependencies: HydraDependencies) -> some View {
        modifier(GameMenuHost(model: model, nav: nav, dependencies: dependencies))
    }
}

private struct LibraryGameMenu: ViewModifier {
    let gameId: String
    let dependencies: HydraDependencies
    @State private var model: LibraryViewModel
    @State private var nav = LibraryNav()

    init(gameId: String, dependencies: HydraDependencies) {
        self.gameId = gameId
        self.dependencies = dependencies
        _model = State(initialValue: LibraryViewModel(dependencies: dependencies, showsGrid: false))
    }

    func body(content: Content) -> some View {
        HeldWhileMenuIsOpen(value: model.gameFor(gameId).map { GameMenuInfo($0, in: model) }) { info in
            content.environment(\.gameMenu, info.map { AnyView(GameMenuItems(info: $0, model: model, nav: nav)) })
        }
        .gameMenuHost(model: model, nav: nav, dependencies: dependencies)
        .task { await model.start() }
    }
}

struct GameMenuInfo: Equatable {
    let game: LibraryGame
    let membership: String

    @MainActor init(_ game: LibraryGame, in model: LibraryViewModel) {
        self.game = game
        membership = membershipSummary(game, collections: model.uiState.collections)
    }
}

struct HeldWhileMenuIsOpen<Value: Equatable, Content: View>: View {
    private static var closedCheckInterval: Duration { .milliseconds(300) }

    let value: Value
    let content: (Value) -> Content
    @State private var held: Value

    init(value: Value, @ViewBuilder content: @escaping (Value) -> Content) {
        self.value = value
        self.content = content
        _held = State(initialValue: value)
    }

    var body: some View {
        content(held).task(id: value) {
            while held != value, isMenuOpen(), !Task.isCancelled { try? await Task.sleep(for: Self.closedCheckInterval) }
            if !Task.isCancelled { held = value }
        }
    }
}

@MainActor
private func isMenuOpen() -> Bool {
    func hasOpenMenu(_ view: UIView) -> Bool {
        var open = false
        for case let interaction as UIContextMenuInteraction in view.interactions {
            interaction.updateVisibleMenu { menu in
                open = true
                return menu
            }
        }
        return open || view.subviews.contains(where: hasOpenMenu)
    }
    return UIApplication.shared.connectedScenes.contains { scene in
        (scene as? UIWindowScene)?.windows.contains(where: hasOpenMenu) ?? false
    }
}

struct GameMenuItems: View {
    let info: GameMenuInfo
    let model: LibraryViewModel
    let nav: LibraryNav
    var showsMembership = true

    var body: some View {
        let game = info.game
        let id = game.game.id
        Section {
            Button { nav.sheet = .gameCollection(id) } label: {
                Label(String(localized: "Collection", bundle: #bundle), hydraIcon: .folder)
                if showsMembership && !info.membership.isEmpty { Text(info.membership) }
            }
            Button { if model.gameFor(id)?.isPinned == game.isPinned { model.togglePin(id) } } label: {
                Label(game.isPinned ? String(localized: "Unpin game", bundle: #bundle) : String(localized: "Pin game", bundle: #bundle), hydraIcon: .pin)
            }
            Button { if model.gameFor(id)?.isHiddenFromOthers == game.isHiddenFromOthers { model.toggleHiddenFromOthers(id) } } label: {
                Label(
                    game.isHiddenFromOthers ? String(localized: "Show to others", bundle: #bundle) : String(localized: "Hide from others", bundle: #bundle),
                    hydraIcon: game.isHiddenFromOthers ? .eye : .eyeOff
                )
            }
            Button { model.moveToHiddenGames(id) } label: {
                Label(String(localized: "Move to Hidden games", bundle: #bundle), hydraIcon: .lock)
            }
            Button { nav.properties = id } label: {
                Label(String(localized: "Properties", bundle: #bundle), hydraIcon: .pencil)
            }
        } header: {
            Text(gameMenuHeader(game))
        }
        Section {
            Button(role: .destructive) { nav.alert = .removeGame(id) } label: {
                Label(String(localized: "Remove from library", bundle: #bundle), hydraIcon: .trash)
            }
        }
    }
}

private func gameMenuHeader(_ game: LibraryGame) -> String {
    var lines = [game.game.title, gameMeta(game)]
    if game.hasSteamImport && game.hasEpicImport {
        let steam = "\(String(localized: "Steam", bundle: #bundle)) \(formatPlaytime(game.steamPlaytimeMinutes))"
        let epic = "\(String(localized: "Epic", bundle: #bundle)) \(formatPlaytime(game.epicPlaytimeMinutes))"
        lines.append("\(steam) · \(epic)")
    }
    return lines.joined(separator: "\n")
}

private func gameMeta(_ game: LibraryGame) -> String {
    guard !(game.playtimeMinutes == 0 && game.lastPlayedAt == nil) else { return String(localized: "Not played yet", bundle: #bundle) }
    let played = String(localized: "\(formatPlaytime(game.playtimeMinutes)) played", bundle: #bundle)
    guard let lastPlayed = game.lastPlayedAt else { return played }
    let last = String(localized: "Last played \(formatRelativeTime(lastPlayed, inSentence: true))", bundle: #bundle)
    return "\(played) · \(last)"
}

private func membershipSummary(_ game: LibraryGame, collections: [GameCollection]) -> String {
    var names: [String] = []
    if game.isFavorite { names.append(String(localized: "Favorites", bundle: #bundle)) }
    names += collections.filter { game.collectionIds.contains($0.id) }.map(\.name)
    return names.joined(separator: ", ")
}

private struct GameMenuHost: ViewModifier {
    let model: LibraryViewModel
    @Bindable var nav: LibraryNav
    let dependencies: HydraDependencies

    func body(content: Content) -> some View {
        content
            .libraryPresentations(model: model, nav: nav, active: nav.properties == nil)
            .navigationDestination(item: $nav.properties) { gameId in
                GamePropertiesPage(gameId: gameId, model: model, nav: nav, dependencies: dependencies)
            }
    }
}

// MARK: - Presentations

extension View {
    /// Sheets and alerts for the Library tab. Attached to the tab root while it's on screen and to
    /// the Properties page while that is, so what opens always opens over what the person sees.
    func libraryPresentations(model: LibraryViewModel, nav: LibraryNav, active: Bool) -> some View {
        modifier(LibraryPresentations(model: model, nav: nav, active: active))
    }
}

private struct LibraryPresentations: ViewModifier {
    let model: LibraryViewModel
    @Bindable var nav: LibraryNav
    let active: Bool
    @Environment(\.navigate) private var navigate
    @Environment(\.toast) private var toast

    func body(content: Content) -> some View {
        content
            .onChange(of: model.messages, initial: true) {
                for message in model.takeMessages() { toast(Toast(message.text, style: message.style)) }
            }
            .sheet(item: sheetBinding, onDismiss: { if active { nav.sheetDismissed() } }) { sheet in
                Group {
                    if let detents = detents(sheet) {
                        sheetContent(sheet).presentationDetents(detents)
                    } else {
                        sheetContent(sheet)
                    }
                }
                .presentationDragIndicator(.visible)
                .presentationBackground(HydraColors.background)
            }
            .alert(alertTitle, isPresented: alertShown, presenting: alertBinding.wrappedValue) { alert in
                alertActions(alert)
            } message: { alert in
                Text(alertMessage(alert))
            }
    }

    private var sheetBinding: Binding<LibrarySheet?> {
        Binding(get: { active ? nav.sheet : nil }, set: { if active { nav.sheet = $0 } })
    }

    private var alertBinding: Binding<LibraryAlert?> {
        Binding(get: { active ? nav.alert : nil }, set: { if active { nav.alert = $0 } })
    }

    private var alertShown: Binding<Bool> {
        Binding(get: { alertBinding.wrappedValue != nil }, set: { if !$0 { alertBinding.wrappedValue = nil } })
    }

    private var dismiss: SheetDismiss {
        { [nav] then in nav.closeSheet(then: then) }
    }

    private func detents(_ sheet: LibrarySheet) -> Set<PresentationDetent>? {
        switch sheet {
        case .sortFilter, .gameCollection, .collectionOptions: nil
        case .reorderCollection: [.large]
        default: [.medium, .large]
        }
    }

    // MARK: Sheets

    @ViewBuilder
    private func sheetContent(_ sheet: LibrarySheet) -> some View {
        let state = model.uiState
        switch sheet {
        case let .gameCollection(gameId):
            if let game = model.gameFor(gameId) {
                GameCollectionSheet(
                    game: game,
                    collections: state.collections,
                    dismiss: dismiss,
                    onToggleFavorite: { model.toggleFavorite(gameId) },
                    onToggleCollection: { model.toggleCollection(gameId: gameId, collectionId: $0) },
                    onCreate: { nav.sheet = .createCollection(addGameId: gameId) }
                )
            } else {
                Color.clear.onAppear { nav.sheet = nil }
            }
        case .sortFilter:
            SortFilterSheet(
                state: state,
                model: model,
                dismiss: dismiss,
                onCollectionOptions: { nav.sheet = .collectionOptions($0.id) },
                onCreateCollection: { nav.sheet = .createCollection(addGameId: nil) },
                onHiddenGames: { navigate(.hiddenGames) },
                onReorder: {
                    if let id = state.collectionFilter.customID { nav.sheet = .reorderCollection(id) }
                }
            )
        case let .collectionOptions(collectionId):
            if let collection = state.collections.first(where: { $0.id == collectionId }) {
                CollectionOptionsSheet(
                    collection: collection,
                    gameCount: state.allGames.filter { $0.collectionIds.contains(collection.id) }.count,
                    hasCustomOrder: state.allGames.contains { $0.collectionPositions[collection.id] != nil },
                    dismiss: dismiss,
                    onRename: { nav.sheet = .renameCollection(collection.id) },
                    onReorder: { nav.sheet = .reorderCollection(collection.id) },
                    onResetOrder: { nav.alert = .resetCollectionOrder(collection.id) },
                    onDelete: { nav.alert = .deleteCollection(collection.id) }
                )
            } else {
                Color.clear.onAppear { nav.sheet = nil }
            }
        case let .reorderCollection(collectionId):
            if let collection = state.collections.first(where: { $0.id == collectionId }) {
                let order = areInOrder(.custom, collection: .custom(id: collection.id, name: collection.name))
                CollectionOrderSheet(
                    collectionName: collection.name,
                    games: state.allGames.filter { $0.collectionIds.contains(collection.id) }.sorted(by: order),
                    onSave: { ids in
                        nav.sheet = nil
                        model.saveCollectionOrder(collectionId: collection.id, gameIds: ids)
                    },
                    onCancel: { nav.sheet = nil }
                )
            } else {
                Color.clear.onAppear { nav.sheet = nil }
            }
        case let .createCollection(addGameId):
            CollectionNameDialog(
                title: String(localized: "Create collection", bundle: #bundle),
                description: String(localized: "Create a new collection to organize your games", bundle: #bundle),
                confirmLabel: String(localized: "Create", bundle: #bundle),
                busyLabel: String(localized: "Creating…", bundle: #bundle),
                takenNames: state.collections.map(\.name),
                onSubmit: { await model.createCollection(name: $0, addGameId: addGameId) },
                onDismiss: { nav.sheet = nil }
            )
        case let .renameCollection(collectionId):
            if let collection = state.collections.first(where: { $0.id == collectionId }) {
                CollectionNameDialog(
                    title: String(localized: "Rename collection", bundle: #bundle),
                    description: String(localized: "Choose a new name for this collection.", bundle: #bundle),
                    confirmLabel: String(localized: "Rename collection", bundle: #bundle),
                    busyLabel: String(localized: "Renaming…", bundle: #bundle),
                    takenNames: state.collections.filter { $0.id != collection.id }.map(\.name),
                    onSubmit: { await model.renameCollection(collectionId: collection.id, name: $0) },
                    onDismiss: { nav.sheet = nil },
                    initialName: collection.name
                )
            } else {
                Color.clear.onAppear { nav.sheet = nil }
            }
        case let .resetAchievements(gameId):
            if let game = model.gameFor(gameId) {
                ResetAchievementsDialog(game: game, onConfirm: {
                    nav.sheet = nil
                    model.resetAchievements(gameId)
                }, onDismiss: { nav.sheet = nil })
            } else {
                Color.clear.onAppear { nav.sheet = nil }
            }
        case let .updatePlaytime(gameId):
            if let game = model.gameFor(gameId) {
                UpdatePlaytimeDialog(game: game, onSubmit: { minutes in
                    nav.sheet = nil
                    model.updatePlaytime(gameId: gameId, hydraMinutes: minutes)
                }, onDismiss: { nav.sheet = nil })
            } else {
                Color.clear.onAppear { nav.sheet = nil }
            }
        case let .resetPlaytime(gameId):
            if let game = model.gameFor(gameId) {
                ResetPlaytimeDialog(game: game, onConfirm: {
                    nav.sheet = nil
                    model.resetPlaytime(gameId)
                }, onDismiss: { nav.sheet = nil })
            } else {
                Color.clear.onAppear { nav.sheet = nil }
            }
        }
    }

    // MARK: Alerts

    private var alertTitle: String {
        switch alertBinding.wrappedValue {
        case .removeGame: String(localized: "Are you sure?", bundle: #bundle)
        case .deleteCollection: String(localized: "Delete collection?", bundle: #bundle)
        case .resetCollectionOrder: String(localized: "Reset custom order?", bundle: #bundle)
        case nil: ""
        }
    }

    private func alertMessage(_ alert: LibraryAlert) -> String {
        switch alert {
        case let .removeGame(id):
            let title = model.gameFor(id)?.game.title ?? String(localized: "this game", bundle: #bundle)
            return String(localized: "This will remove \(title) from your library", bundle: #bundle)
        case let .deleteCollection(id):
            return String(localized: "Are you sure you want to delete “\(collectionName(id))”? Games will stay in your library and will only be removed from this collection.", bundle: #bundle)
        case .resetCollectionOrder: return String(localized: "Your games will go back to alphabetical order. This can't be undone.", bundle: #bundle)
        }
    }

    private func collectionName(_ id: String) -> String {
        model.uiState.collections.first { $0.id == id }?.name ?? ""
    }

    @ViewBuilder
    private func alertActions(_ alert: LibraryAlert) -> some View {
        switch alert {
        case let .removeGame(id):
            Button(String(localized: "Remove", bundle: #bundle), role: .destructive) { removeWithUndo(id, model: model, nav: nav, toast: toast) }
        case let .deleteCollection(id):
            Button(String(localized: "Delete collection", bundle: #bundle), role: .destructive) { model.deleteCollection(id) }
        case let .resetCollectionOrder(id):
            Button(String(localized: "Reset", bundle: #bundle), role: .destructive) { model.resetCollectionOrder(id) }
        }
        Button(String(localized: "Cancel", bundle: #bundle), role: .cancel) {}
    }
}

/// Android's `removeWithUndo`: closes Properties, hides the game at once and offers Undo; the
/// view model removes it for real once the toast has gone.
@MainActor func removeWithUndo(_ gameId: String, model: LibraryViewModel, nav: LibraryNav, toast: ToastAction) {
    nav.properties = nil
    guard let removal = model.requestRemove(gameId) else { return }
    toast(Toast(String(localized: "Game removed from library", bundle: #bundle), action: .init(String(localized: "Undo", bundle: #bundle)) { removal.undo() }))
}
