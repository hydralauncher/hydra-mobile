import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

/// Bottom sheets the Library tab can show; one at a time. Android's `LibrarySheet`, plus the form
/// dialogs (name, playtime, reset achievements) that need inline validation and so can't be alerts.
enum LibrarySheet: Identifiable, Hashable {
    case gameActions(String)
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
    var requestedMenu: String?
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

    func openRequestedMenu(in model: LibraryViewModel) {
        guard !model.uiState.isLoading, let gameId = requestedMenu else { return }
        requestedMenu = nil
        if model.gameFor(gameId) != nil { sheet = .gameActions(gameId) }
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

    func gameMenuHost(
        model: LibraryViewModel,
        nav: LibraryNav,
        dependencies: HydraDependencies,
        onOpenGame: ((String) -> Void)?
    ) -> some View {
        modifier(GameMenuHost(model: model, nav: nav, dependencies: dependencies, onOpenGame: onOpenGame))
    }
}

private struct LibraryGameMenu: ViewModifier {
    let gameId: String
    let dependencies: HydraDependencies
    @State private var model: LibraryViewModel
    @State private var nav = LibraryNav()
    @State private var everOpened = false

    init(gameId: String, dependencies: HydraDependencies) {
        self.gameId = gameId
        self.dependencies = dependencies
        _model = State(initialValue: LibraryViewModel(dependencies: dependencies))
    }

    func body(content: Content) -> some View {
        content
            .environment(\.openGameMenu, OpenGameMenuAction { [nav, gameId] in
                everOpened = true
                nav.requestedMenu = gameId
            })
            .gameMenuHost(model: model, nav: nav, dependencies: dependencies, onOpenGame: nil)
            .task(id: everOpened) {
                if everOpened { await model.start() }
            }
            .onChange(of: nav.requestedMenu != nil && !model.uiState.isLoading) { _, ready in
                if ready { nav.openRequestedMenu(in: model) }
            }
    }
}

private struct GameMenuHost: ViewModifier {
    let model: LibraryViewModel
    @Bindable var nav: LibraryNav
    let dependencies: HydraDependencies
    let onOpenGame: ((String) -> Void)?

    func body(content: Content) -> some View {
        content
            .libraryPresentations(model: model, nav: nav, active: nav.properties == nil, onOpenGame: onOpenGame)
            .navigationDestination(item: $nav.properties) { gameId in
                GamePropertiesPage(gameId: gameId, model: model, nav: nav, dependencies: dependencies)
            }
    }
}

// MARK: - Presentations

extension View {
    /// Sheets and alerts for the Library tab. Attached to the tab root while it's on screen and to
    /// the Properties page while that is, so what opens always opens over what the person sees.
    func libraryPresentations(
        model: LibraryViewModel,
        nav: LibraryNav,
        active: Bool,
        onOpenGame: ((String) -> Void)? = nil
    ) -> some View {
        modifier(LibraryPresentations(model: model, nav: nav, active: active, onOpenGame: onOpenGame))
    }
}

private struct LibraryPresentations: ViewModifier {
    let model: LibraryViewModel
    @Bindable var nav: LibraryNav
    let active: Bool
    let onOpenGame: ((String) -> Void)?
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
        case .sortFilter, .gameActions, .gameCollection, .collectionOptions: nil
        case .reorderCollection: [.large]
        default: [.medium, .large]
        }
    }

    // MARK: Sheets

    @ViewBuilder
    private func sheetContent(_ sheet: LibrarySheet) -> some View {
        let state = model.uiState
        switch sheet {
        case let .gameActions(gameId):
            if let game = model.gameFor(gameId) {
                GameActionsSheet(
                    game: game,
                    collections: state.collections,
                    dismiss: dismiss,
                    onOpenGame: onOpenGame.map { open in { open(gameId) } },
                    onCollection: { nav.sheet = .gameCollection(gameId) },
                    onTogglePin: { model.togglePin(gameId) },
                    onToggleHiddenFromOthers: { model.toggleHiddenFromOthers(gameId) },
                    onMoveToHidden: { model.moveToHiddenGames(gameId) },
                    onProperties: { nav.properties = gameId },
                    onRemove: { nav.alert = .removeGame(gameId) }
                )
            } else {
                Color.clear.onAppear { nav.sheet = nil }
            }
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
