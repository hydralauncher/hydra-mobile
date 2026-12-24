import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

/// The API's limit on a report's description.
let reportDescriptionMax = 255

extension String {
    /// The length Android (and the API) counts: UTF-16 code units, so an emoji counts as two.
    var utf16Length: Int { utf16.count }

    /// The longest start of this text within `limit` UTF-16 code units, never splitting a
    /// character: Kotlin's `take(limit)`, without leaving half an emoji behind.
    func prefix(utf16Units limit: Int) -> String {
        guard utf16.count > limit else { return self }
        var length = 0
        var end = startIndex
        for character in self {
            let next = length + character.utf16.count
            if next > limit { break }
            length = next
            end = index(after: end)
        }
        return String(self[..<end])
    }
}

/// What can be reported: a whole profile, or one souvenir on it.
enum ReportTarget {
    case profile, souvenir
}

/// The desktop's report form: a reason, then more detail (required for profiles, optional for
/// souvenirs, 255 characters at most).
struct ReportSheet: View {
    let target: ReportTarget
    let onSubmit: @MainActor (ReportReason, String) -> Void
    @State private var reason = ReportReason.hate
    @State private var description = ""

    private var descriptionRequired: Bool { target == .profile }
    private var canSend: Bool { !descriptionRequired || !description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(target == .profile ? String(localized: "Report this profile", bundle: #bundle) : String(localized: "Report souvenir", bundle: #bundle))
                    .font(HydraFont.titleLarge)
                    .foregroundStyle(HydraColors.muted)
                    .accessibilityAddTraits(.isHeader)
                Text(target == .profile ? String(localized: "Why are you reporting this profile?", bundle: #bundle) : String(localized: "Why are you reporting this souvenir?", bundle: #bundle))
                    .font(HydraFont.bodySmall)
                    .foregroundStyle(HydraColors.secondary)
                VStack(spacing: 0) {
                    ForEach(ReportReason.allCases, id: \.self) { option in
                        RadioRow(label: option.label, selected: option == reason) { reason = option }
                    }
                }
                DescriptionField(
                    text: $description,
                    placeholder: descriptionRequired ? String(localized: "Additional information", bundle: #bundle) : String(localized: "Additional information (optional)", bundle: #bundle)
                )
                Text(verbatim: "\(description.utf16Length)/\(reportDescriptionMax)")
                    .font(HydraFont.labelMedium)
                    .foregroundStyle(HydraColors.placeholder)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .accessibilityHidden(true)
                Button {
                    onSubmit(reason, description)
                } label: {
                    Label(String(localized: "Report", bundle: #bundle), hydraIcon: .flag).frame(maxWidth: .infinity)
                }
                .hydraButton(.primary)
                .disabled(!canSend)
            }
            .padding(.horizontal, 24)
            .padding(.top, 24)
            .padding(.bottom, 16)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
    }
}

extension ReportReason {
    var label: String {
        switch self {
        case .hate: String(localized: "Hate speech", bundle: #bundle)
        case .sexualContent: String(localized: "Sexual content", bundle: #bundle)
        case .violence: String(localized: "Violence", bundle: #bundle)
        case .spam: String(localized: "Spam", bundle: #bundle)
        case .other: String(localized: "Other", bundle: #bundle)
        }
    }
}

/// One choice of a set, Android's radio row.
struct RadioRow: View {
    let label: String
    let selected: Bool
    let action: @MainActor () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: selected ? "largecircle.fill.circle" : "circle")
                    .font(.title3)
                    .foregroundStyle(selected ? HydraColors.muted : HydraColors.secondary)
                Text(label)
                    .font(HydraFont.bodyLarge)
                    .foregroundStyle(HydraColors.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(minHeight: 48)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
        .sensoryFeedback(.selection, trigger: selected) { _, now in now }
    }
}

/// Hydra's multi-line text field (desktop components/text-area), 255 characters at most.
private struct DescriptionField: View {
    @Binding var text: String
    let placeholder: String

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: HydraRadius.medium, style: .continuous)
        TextField("", text: $text, prompt: Text(placeholder).foregroundStyle(HydraColors.placeholder), axis: .vertical)
            .lineLimit(3...6)
            .font(HydraFont.body)
            .foregroundStyle(HydraColors.muted)
            .tint(HydraColors.muted)
            .textInputAutocapitalization(.sentences)
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(HydraColors.background, in: shape)
            .overlay(shape.strokeBorder(HydraColors.borderStrong, lineWidth: 1))
            .onChange(of: text) { _, value in
                let clamped = value.prefix(utf16Units: reportDescriptionMax)
                if clamped != value { text = clamped }
            }
            .accessibilityLabel(placeholder)
            .accessibilityValue("\(text.utf16Length)/\(reportDescriptionMax)")
    }
}

/// Long-press on a game in your own profile library: pin it, favourite it, or open it.
struct GameActionsSheet: View {
    let game: LibraryGame
    let isFavorite: Bool
    let onTogglePinned: @MainActor () -> Void
    let onToggleFavorite: @MainActor () -> Void
    let onOpen: @MainActor () -> Void

    var body: some View {
        content.fittedSheet()
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 14) {
                GameCover(url: game.game.coverUrl, width: 48, cornerRadius: HydraRadius.extraSmall, classic: game.hasClassicCover)
                VStack(alignment: .leading, spacing: 4) {
                    Text(game.game.title)
                        .font(HydraFont.titleMedium)
                        .foregroundStyle(HydraColors.muted)
                        .lineLimit(2)
                    Text(libraryPlaytime(game.playtimeMinutes, short: false))
                        .font(HydraFont.labelMedium.weight(.regular))
                        .foregroundStyle(HydraColors.secondary)
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 16)
            HydraDivider(color: HydraColors.border).padding(.horizontal, 16)
            Spacer().frame(height: 8)
            SheetActionItem(game.isPinned ? String(localized: "Unpin from profile", bundle: #bundle) : String(localized: "Pin to profile", bundle: #bundle), systemImage: "pin", action: onTogglePinned)
            SheetActionItem(
                isFavorite ? String(localized: "Remove from favorites", bundle: #bundle) : String(localized: "Add to favorites", bundle: #bundle),
                systemImage: isFavorite ? "heart.fill" : "heart",
                action: onToggleFavorite
            )
            SheetActionItem(String(localized: "Game details", bundle: #bundle), systemImage: "gamecontroller", action: onOpen)
            Spacer().frame(height: 16)
        }
    }
}

/// Who can see one of your souvenirs: Android's radio dialog, as a short sheet over the viewer.
struct SouvenirVisibilitySheet: View {
    let current: ProfileVisibility?
    let onSelect: @MainActor (ProfileVisibility) -> Void
    let onCancel: @MainActor () -> Void

    var body: some View {
        content.fittedSheet()
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Souvenir visibility", bundle: #bundle)
                .font(HydraFont.titleLarge)
                .foregroundStyle(HydraColors.muted)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                ForEach(ProfileVisibility.allCases, id: \.self) { option in
                    RadioRow(label: option.label, selected: option == current) { onSelect(option) }
                }
            }
            Button(String(localized: "Cancel", bundle: #bundle), action: onCancel)
                .hydraButton(.text(color: HydraColors.muted))
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.horizontal, 24)
    }
}

#Preview("Report a profile") {
    @Previewable @State var shown = true
    Color.clear
        .hydraSheet(isPresented: $shown) {
            ReportSheet(target: .profile) { _, _ in shown = false }
        }
        .preferredColorScheme(.dark)
}

#Preview("Game actions") {
    @Previewable @State var shown = true
    Color.clear
        .sheet(isPresented: $shown) {
            GameActionsSheet(game: FakeData.libraryGames[0], isFavorite: true, onTogglePinned: {}, onToggleFavorite: {}, onOpen: {})
        }
        .preferredColorScheme(.dark)
}

#Preview("Souvenir visibility") {
    @Previewable @State var shown = true
    Color.clear
        .sheet(isPresented: $shown) {
            SouvenirVisibilitySheet(current: .friendsOnly, onSelect: { _ in shown = false }, onCancel: { shown = false })
        }
        .preferredColorScheme(.dark)
}
