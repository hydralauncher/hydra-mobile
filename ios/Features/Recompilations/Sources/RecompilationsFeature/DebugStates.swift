#if DEBUG
import Foundation
import HydraData
import HydraModel
import HydraUI

/// `-HydraOpen recompilation.<state>` (Debug only), with `-HydraRoute recompilation`: states the
/// simulator can't reach on the fakes, so they can be screenshotted.
/// - Data: `loading` (details never arrive), `failed`, `notFound`, `noReadme`, `releasesFailed`,
///   `releasesEmpty` (both open the Releases tab). Every state serves a long README and long notes for the latest release.
/// - Screen (`RecompilationContent`): `readme` (README expanded), `pinned` (expanded and scrolled
///   so its header pins), `collapse` (pinned, then Show less: the header scrolls back into view),
///   `releases` (Releases tab), `notes` (Releases with the latest notes expanded), `longCollapse` and
///   `longNotesCollapse` (about forty screens of text, then Show less after 5 seconds; add
///   `shell.scrollThroughToEnd` to be at its end by then).
enum DebugRecompilationState: String {
    case loading, failed, notFound, noReadme, releasesFailed, releasesEmpty
    case readme, pinned, collapse, releases, notes, longCollapse, longNotesCollapse

    static var requested: DebugRecompilationState? {
        DebugOpen.state(in: "recompilation").flatMap(DebugRecompilationState.init(rawValue:))
    }

    private static let longReadmeCopies = 40
    private static let longNotesCopies = 120

    var readme: String { self == .longCollapse ? Self.repeated(Self.sampleReadme, Self.longReadmeCopies) : Self.sampleReadme }
    var latestNotes: String { self == .longNotesCollapse ? Self.repeated(Self.sampleNotes, Self.longNotesCopies) : Self.sampleNotes }

    private static func repeated(_ text: String, _ copies: Int) -> String {
        Array(repeating: text, count: copies).joined(separator: "\n\n")
    }

    static func wrap(_ repository: any RecompilationsRepository) -> any RecompilationsRepository {
        guard let requested else { return repository }
        return DebugRecompilationsRepository(base: repository, state: requested)
    }

    static let sampleReadme = """
    <p align="center">
        <img src="https://raw.githubusercontent.com/hedge-dev/UnleashedRecompResources/main/images/logo/Logo.png" width="512"/>
    </p>

    ---

    > [!CAUTION]
    > This port is still under active development.

    **This project does not include any game assets.** You must provide the files from your own legally acquired copy of the game.

    ## Minimum System Requirements

    - CPU with support for the AVX instruction set:
      - Intel: Sandy Bridge (Intel Core 2nd Generation)
      - AMD: Bulldozer (AMD FX series)
    - GPU with support for Direct3D 12.0 (Shader Model 6) or Vulkan 1.2

    ## How to Install

    1. Install Hydra on your PC.
    2. Open the game page and pick *Install PC version*.
    3. Point it at your copy of the game: `game.iso` or an extracted folder.

    ## Features

    | Feature | Status |
    |---------|--------|
    | High resolutions | Works |
    | Ultrawide | Works |
    | Controller remapping | Testing |

    ```
    ./port --fullscreen --res 2560x1440
    ```

    ### High frame rates
    Runs at any frame rate your hardware can handle, with the game logic fixed to its original speed.

    ### Ultrawide
    Every aspect ratio is supported, with the HUD kept in the centre of the screen.

    ## Credits

    Thanks to everyone who tested it, and to the people behind the recompiler.
    """

    static let sampleNotes = """
    ## What's new
    - Fixes crashes on launch on some AMD drivers.
    - Adds a frame rate limiter to the options menu.
    - Controller rumble works again.

    ## Known issues
    1. Some cutscenes stutter at 144 Hz.
    2. Achievements don't unlock offline yet.

    Thanks to everyone who reported these.
    """
}

private struct DebugFailure: Error {}

private struct DebugRecompilationsRepository: RecompilationsRepository {
    let base: any RecompilationsRepository
    let state: DebugRecompilationState

    var enabled: AsyncStream<Bool> { base.enabled }
    var currentEnabled: Bool { base.currentEnabled }
    func forGame(gameId: String) async throws -> [RecompilationSummary] { try await base.forGame(gameId: gameId) }

    func details(objectId: String, slug: String) async throws -> RecompilationDetails {
        switch state {
        case .loading:
            try await Task.sleep(for: .seconds(3_600))
            throw CancellationError()
        case .failed: throw DebugFailure()
        case .notFound: throw NotFoundError("Recompilation \(slug) not found")
        default:
            var details = try await base.details(objectId: objectId, slug: slug)
            details.romRequirement = details.romRequirement ?? "The Xbox 360 game files"
            return details
        }
    }

    func readme(objectId: String, slug: String, language: String) async throws -> RecompilationReadme {
        RecompilationReadme(markdown: state == .noReadme ? nil : state.readme, translatedTo: nil)
    }

    func releases(objectId: String, slug: String) async throws -> [RecompilationRelease] {
        switch state {
        case .releasesFailed: throw DebugFailure()
        case .releasesEmpty: return []
        default:
            return try await base.releases(objectId: objectId, slug: slug).map { release in
                var release = release
                if release.isLatest { release.notesMarkdown = state.latestNotes }
                return release
            }
        }
    }
}
#endif
