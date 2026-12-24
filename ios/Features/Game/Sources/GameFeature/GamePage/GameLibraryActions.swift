import Foundation
import HydraDesign
import HydraUI

/// The page's library and favourite taps, Android's lambdas in `GameScreen`: a guest is asked to
/// sign in, nothing is tried offline (it would only show and roll back), and an add or a remove
/// that went through offers Undo. A tap while another edit runs does nothing; an Undo tapped then
/// waits its turn (`GameViewModel.libraryAct`).
@MainActor
struct GameLibraryActions {
    let model: GameViewModel
    let signedIn: Bool
    let toast: ToastAction
    let promptSignIn: SignInSnackbarAction

    func add() {
        if !signedIn {
            promptSignIn(String(localized: "Sign in to add games to your library", bundle: #bundle))
        } else if model.isOffline {
            showOffline()
        } else if model.addToLibrary() {
            HydraHaptics.success()
            showAdded()
        }
    }

    /// From the options sheet, which only a game in the library has.
    func remove() {
        if model.isOffline {
            showOffline()
        } else if model.removeFromLibrary() {
            toast(Toast(String(localized: "Removed from your library", bundle: #bundle), action: Toast.Action(String(localized: "Undo", bundle: #bundle)) { [model] in model.undoRemove() }))
        }
    }

    /// The heart on a game in the library. No toast, as on Android.
    func toggleFavorite() {
        if model.isOffline { showOffline() } else { model.toggleFavorite() }
    }

    /// The heart on a game not in the library adds it first, so the heart always works.
    func addAsFavorite() {
        if !signedIn {
            promptSignIn(String(localized: "Sign in to favorite games", bundle: #bundle))
        } else if model.isOffline {
            showOffline()
        } else if model.addToLibrary(favorite: true) {
            showAdded()
        }
    }

    private func showAdded() {
        toast(Toast(String(localized: "Added to your library", bundle: #bundle), action: Toast.Action(String(localized: "Undo", bundle: #bundle)) { [model] in model.undoAdd() }))
    }

    private func showOffline() {
        toast(Toast(String(localized: "You're offline. Try again once you're connected.", bundle: #bundle)))
    }
}
