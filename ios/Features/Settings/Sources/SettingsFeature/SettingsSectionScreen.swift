import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

/// One Settings page. Keep this initializer's signature: `ios/App` calls it.
public struct SettingsSectionScreen: View {
    let section: SettingsSection
    @State private var model: SettingsViewModel

    public init(section: SettingsSection, dependencies: HydraDependencies) {
        self.section = section
        _model = State(initialValue: SettingsViewModel(dependencies: dependencies))
    }

    public var body: some View {
        SettingsSectionContent(section: section, model: model)
            .task { await model.start() }
    }
}

struct SettingsSectionContent: View {
    let section: SettingsSection
    let model: SettingsViewModel

    @Environment(\.toast) private var toast
    @Environment(\.dismiss) private var dismiss
    @Environment(\.signInPresenter) private var presenter
    @Environment(\.openURL) private var openURL
    @Environment(\.openAppSettings) private var openAppSettings

    var body: some View {
        Group {
            switch model.state {
            case .loading:
                ProgressView().tint(HydraColors.muted).frame(maxWidth: .infinity, maxHeight: .infinity)
            case let .success(state):
                if section.needsAccount && !state.signedIn {
                    // Signed out while on an account page (deleting the account, say): leave it.
                    Color.clear.onAppear { dismiss() }
                } else {
                    list(state)
                }
            }
        }
        .background(HydraColors.background)
        .navigationTitle(section.title)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            for await event in model.events() {
                toast(Toast(event.message, style: event == .accountPageFailed || event == .saved(false) ? .failure : .info))
            }
        }
    }

    private func list(_ state: SettingsSuccess) -> some View {
        List {
            switch section {
            case .account: accountSections(state)
            case .privacy: privacySections(state)
            case .content: contentSections(state)
            case .classics: classicsSections(state)
            case .app: appSections(state)
            }
        }
        .settingsListStyle()
    }

    // MARK: Account

    @ViewBuilder
    private func accountSections(_ state: SettingsSuccess) -> some View {
        Section {
            SettingsActionRow(icon: .mail, title: String(localized: "Update email", bundle: #bundle), subtitle: state.settings.email ?? String(localized: "You have not set an email yet", bundle: #bundle)) {
                openAccountPage(.email)
            }
            SettingsActionRow(icon: .key, title: String(localized: "Update password", bundle: #bundle)) { openAccountPage(.password) }
            SettingsActionRow(icon: .trash, title: String(localized: "Delete account", bundle: #bundle), subtitle: String(localized: "Permanently erase your account", bundle: #bundle), destructive: true) {
                openAccountPage(.delete)
            }
        }
        .settingsRowBackground()
        #if DEBUG
        .task { if DebugOpen.take("settings.accountPage") { openAccountPage(.email) } }
        #endif
    }

    private func openAccountPage(_ page: AccountPage) {
        Task { await model.openAccountPage(page, using: presenter) }
    }

    // MARK: Privacy

    @ViewBuilder
    private func privacySections(_ state: SettingsSuccess) -> some View {
        let settings = state.settings
        let visibilityOptions = ProfileVisibility.allCases.map { ($0, $0.label) }
        Section {
            SettingsChoiceRow(
                icon: .globe, title: String(localized: "Profile visibility", bundle: #bundle), trailingText: settings.profileVisibility.label,
                options: visibilityOptions, current: settings.profileVisibility
            ) { choice in Task { await model.setProfileVisibility(choice) } }
            SettingsChoiceRow(
                icon: .trophy, title: String(localized: "Souvenirs visibility", bundle: #bundle), trailingText: settings.souvenirsVisibility?.label,
                options: visibilityOptions, current: settings.souvenirsVisibility
            ) { choice in Task { await model.setSouvenirsVisibility(choice) } }
            if let visibility = settings.screenshotsVisibility {
                SettingsChoiceRow(
                    icon: .image, title: String(localized: "Screenshots visibility", bundle: #bundle), trailingText: visibility.label,
                    options: visibilityOptions, current: visibility
                ) { choice in Task { await model.setScreenshotsVisibility(choice) } }
            }
            if let policy = settings.screenshotCommentsPolicy {
                SettingsChoiceRow(
                    icon: .message, title: String(localized: "Screenshot comments", bundle: #bundle), trailingText: policy.label,
                    options: CommentsPolicy.allCases.map { ($0, $0.label) }, current: policy
                ) { choice in Task { await model.setScreenshotCommentsPolicy(choice) } }
            }
            SettingsSwitchRow(
                icon: .gift, title: String(localized: "Accept Hydra Cloud gifts", bundle: #bundle),
                subtitle: String(localized: "Let other users gift you a Hydra Cloud subscription", bundle: #bundle),
                isOn: Binding(get: { settings.allowCloudGifts }, set: { value in Task { await model.setAllowCloudGifts(value) } })
            )
            SettingsLinkRow(icon: .ban, title: String(localized: "Blocked users", bundle: #bundle), value: AppRoute.blockedUsers)
        }
        .settingsRowBackground()
    }

    // MARK: Content

    @ViewBuilder
    private func contentSections(_ state: SettingsSuccess) -> some View {
        let display = state.display
        Section {
            SettingsSwitchRow(
                icon: .trophy, title: String(localized: "Show hidden achievements before unlocking them", bundle: #bundle),
                subtitle: String(localized: "Shows their names and descriptions without tapping each one", bundle: #bundle),
                isOn: Binding(get: { display.showHiddenAchievementDescriptions }, set: model.setShowHiddenAchievementDescriptions)
            )
            SettingsChoiceRow(
                icon: .play, title: String(localized: "Autoplay trailers", bundle: #bundle), subtitle: display.autoplayTrailers.label,
                options: TrailerAutoplay.allCases.map { ($0, $0.label) }, current: display.autoplayTrailers,
                onSelect: model.setAutoplayTrailers
            )
            SettingsRowLabel(
                icon: .eyeOff, title: String(localized: "18+ games", bundle: #bundle),
                subtitle: model.showsAdultGames
                    ? String(localized: "Shown. Change this in your account settings on app.hydralauncher.gg", bundle: #bundle)
                    : String(localized: "Hidden. Change this in your account settings on app.hydralauncher.gg", bundle: #bundle)
            )
            .accessibilityElement(children: .combine)
            if state.screenshotsEnabled {
                SettingsSwitchRow(
                    icon: .image, title: String(localized: "Hide community screenshots on game pages", bundle: #bundle),
                    subtitle: String(localized: "Only your own screenshots show up on game pages", bundle: #bundle),
                    isOn: Binding(get: { display.hideCommunityScreenshots }, set: model.setHideCommunityScreenshots)
                )
            }
        }
        .settingsRowBackground()
    }

    // MARK: Classics

    @ViewBuilder
    private func classicsSections(_ state: SettingsSuccess) -> some View {
        let display = state.display
        Section {
            SettingsSwitchRow(
                icon: .palette, title: String(localized: "Hide the Hydra Classics bookmark", bundle: #bundle),
                subtitle: String(localized: "The striped ribbon in the corner of classics game pages", bundle: #bundle),
                isOn: Binding(get: { display.hideClassicsBookmark }, set: model.setHideClassicsBookmark)
            )
            SettingsSwitchRow(
                icon: .image, title: String(localized: "Show classics pages with Logo + Hero", bundle: #bundle),
                subtitle: String(localized: "Use the regular game page artwork instead of the cover layout", bundle: #bundle),
                isOn: Binding(get: { display.classicsUseHeroLayout }, set: model.setClassicsUseHeroLayout)
            )
        }
        .settingsRowBackground()
    }

    // MARK: App

    @ViewBuilder
    private func appSections(_ state: SettingsSuccess) -> some View {
        Section {
            SettingsRowLabel(icon: .info, title: String(localized: "About Hydra", bundle: #bundle), subtitle: String(localized: "Version \(state.settings.appVersion)", bundle: #bundle))
                .accessibilityElement(children: .combine)
            SettingsSwitchRow(
                icon: .trendingUp, title: String(localized: "Usage data", bundle: #bundle), subtitle: String(localized: "Send usage statistics to help improve Hydra", bundle: #bundle),
                isOn: Binding(get: { state.display.usageAnalytics }, set: model.setUsageAnalytics)
            )
            SettingsActionRow(
                icon: .languages,
                title: String(localized: "Language", bundle: #bundle),
                trailingText: appLanguageName(),
                trailingIcon: .externalLink
            ) { openAppSettings() }
        }
        .settingsRowBackground()
        #if DEBUG
        .task { if DebugOpen.take("settings.language") { openAppSettings() } }
        #endif
        Section {
            AppIconGrid(
                current: state.display.appIcon,
                cloudMember: state.settings.cloud?.active == true,
                badges: model.badgeNames,
                onPick: model.setAppIcon,
                onLockedTap: model.recheckAccess
            )
            .listRowInsets(EdgeInsets(top: 8, leading: 4, bottom: 8, trailing: 4))
        } header: {
            Text("App icon", bundle: #bundle)
                .font(HydraFont.titleMedium)
                .foregroundStyle(HydraColors.muted)
                .textCase(nil)
                .accessibilityAddTraits(.isHeader)
        }
        .settingsRowBackground()
        Section {
            SettingsActionRow(icon: .lock, title: String(localized: "Privacy policy", bundle: #bundle), trailingIcon: .externalLink) {
                openURL(LegalLinks.privacyPolicy())
            }
            SettingsActionRow(icon: .clipboard, title: String(localized: "Terms of use", bundle: #bundle), trailingIcon: .externalLink) {
                openURL(LegalLinks.termsOfUse())
            }
        } footer: {
            Text("Hydra isn't affiliated with Valve, Epic Games or any game publisher. Game names, artwork and trademarks belong to their owners.", bundle: #bundle)
                .font(HydraFont.bodySmall)
                .foregroundStyle(HydraColors.secondary)
        }
        .settingsRowBackground()
    }
}

#Preview("Privacy") { sectionPreview(.privacy) }
#Preview("Content") { sectionPreview(.content) }
#Preview("Classics") { sectionPreview(.classics) }
#Preview("App") { sectionPreview(.app) }
#Preview("Account") { sectionPreview(.account) }

@MainActor
private func sectionPreview(_ section: SettingsSection) -> some View {
    NavigationStack {
        SettingsSectionScreen(section: section, dependencies: .fake())
    }
    .preferredColorScheme(.dark)
}
