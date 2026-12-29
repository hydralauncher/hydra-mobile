import Foundation
import HydraNetwork

extension MeDTO {
    /// Kotlin's `copy(language = …)`.
    func with(language: String?) -> MeDTO {
        MeDTO(
            id: id, username: username, email: email, displayName: displayName,
            profileImageUrl: profileImageUrl, backgroundImageUrl: backgroundImageUrl, bio: bio,
            profileVisibility: profileVisibility, language: language, subscription: subscription,
            souvenirsVisibility: souvenirsVisibility, screenshotsVisibility: screenshotsVisibility,
            screenshotCommentsPolicy: screenshotCommentsPolicy, allowCloudGifts: allowCloudGifts,
            showAdultGames: showAdultGames
        )
    }

    /// Kotlin's `copy(...)` for the fields settings edit. An outer nil leaves the field alone;
    /// `.some(nil)` clears it.
    func editing(
        displayName: String? = nil,
        bio: String?? = nil,
        profileImageUrl: String?? = nil,
        backgroundImageUrl: String?? = nil,
        profileVisibility: String?? = nil,
        souvenirsVisibility: String?? = nil,
        screenshotsVisibility: String?? = nil,
        screenshotCommentsPolicy: String?? = nil,
        allowCloudGifts: Bool?? = nil
    ) -> MeDTO {
        MeDTO(
            id: id,
            username: username,
            email: email,
            displayName: displayName ?? self.displayName,
            profileImageUrl: profileImageUrl ?? self.profileImageUrl,
            backgroundImageUrl: backgroundImageUrl ?? self.backgroundImageUrl,
            bio: bio ?? self.bio,
            profileVisibility: profileVisibility ?? self.profileVisibility,
            language: language,
            subscription: subscription,
            souvenirsVisibility: souvenirsVisibility ?? self.souvenirsVisibility,
            screenshotsVisibility: screenshotsVisibility ?? self.screenshotsVisibility,
            screenshotCommentsPolicy: screenshotCommentsPolicy ?? self.screenshotCommentsPolicy,
            allowCloudGifts: allowCloudGifts ?? self.allowCloudGifts,
            showAdultGames: showAdultGames
        )
    }

    func with(showAdultGames: Bool) -> MeDTO {
        MeDTO(
            id: id, username: username, email: email, displayName: displayName,
            profileImageUrl: profileImageUrl, backgroundImageUrl: backgroundImageUrl, bio: bio,
            profileVisibility: profileVisibility, language: language, subscription: subscription,
            souvenirsVisibility: souvenirsVisibility, screenshotsVisibility: screenshotsVisibility,
            screenshotCommentsPolicy: screenshotCommentsPolicy, allowCloudGifts: allowCloudGifts,
            showAdultGames: showAdultGames
        )
    }
}
