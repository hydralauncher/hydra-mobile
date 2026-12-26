<div align="center">

[<img src="ios/App/Assets.xcassets/AppIcon.appiconset/AppIcon.png" width="144"/>](https://hydralauncher.gg)

  <h1 align="center">Hydra Mobile</h1>

  <p align="center">
    <strong>The companion app for <a href="https://github.com/hydralauncher/hydra">Hydra Launcher</a>: your library, your friends and the catalogue, on Android and iOS.</strong>
  </p>

[![Android](https://img.shields.io/github/actions/workflow/status/hydralauncher/hydra-mobile/release-apk.yml?branch=main&label=android)](https://github.com/hydralauncher/hydra-mobile/actions/workflows/release-apk.yml)
[![iOS](https://img.shields.io/github/actions/workflow/status/hydralauncher/hydra-mobile/release-testflight.yml?branch=main&label=ios)](https://github.com/hydralauncher/hydra-mobile/actions/workflows/release-testflight.yml)

</div>

Hydra Mobile is two native apps with the same features: Kotlin and Jetpack Compose on Android, Swift and SwiftUI on iOS. They use the same Hydra account as the desktop app. Games are installed and played in Hydra on your PC; the phone is for everything around them.

The apps are in testing.

## Features

### Library

- Your whole Hydra library, including games from Steam, Epic Games and the classics, with playtime and achievements
- Collections, favorites, hidden games, sorting, filters and a custom order
- Custom covers, heroes, logos and icons, with artwork from SteamGridDB

### Catalogue

- Hot now, top of the week and games to beat, plus search with filters for genres, tags, developers, platforms and release year
- Game pages with trailers, screenshots, HowLongToBeat times, player counts and similar games
- Read, write, vote on and reply to reviews, translated to your language
- PC versions of classic games, with their release notes

### Friends

- See who is online and what they are playing, and add friends by friend code
- Chat with replies, reactions and images
- Push notifications for messages, friend requests, replies and likes

### Profile

- Your profile and your friends', with stats, badges, reviews, souvenirs and screenshots
- Compare achievements with a friend, game by game
- Rankings for playtime, games played, achievements and streaks
- Visibility controls for your profile, souvenirs and screenshots

### Hydra Cloud

- See your cloud saves and manage their backups
- Accept Hydra Cloud gifts

## Repository

| Folder | What it holds |
| --- | --- |
| [`android/`](android) | The Android app: Kotlin, Jetpack Compose, Android 8.0 and later. Its version is in [`android/VERSION`](android/VERSION) |
| [`ios/`](ios) | The iOS app: Swift 6, SwiftUI, iOS 26 and later. Its version is in [`ios/VERSION`](ios/VERSION) |
| [`docs/`](docs) | Development and release notes for both apps |

Every feature exists on both platforms and behaves the same way. [AGENTS.md](AGENTS.md) explains that rule, and [ios/PARITY.md](ios/PARITY.md) tracks it behaviour by behaviour.

## Build from source

Android, with JDK 17 or later and the Android SDK:

```sh
cd android
./gradlew :app:assembleDebug
```

iOS, on a Mac with Xcode 27:

```sh
open ios/Hydra.xcodeproj
```

[docs/development.md](docs/development.md) covers the environments, CI and releases.

## Contributing

The Hydra team develops this app, and it doesn't accept outside pull requests. Issues are welcome; see [CONTRIBUTING.md](CONTRIBUTING.md). To report a vulnerability, see [SECURITY.md](SECURITY.md).

## Contributors

<a href="https://github.com/hydralauncher/hydra-mobile/graphs/contributors">
  <img src="https://contrib.rocks/image?repo=hydralauncher/hydra-mobile" />
</a>

## License

Hydra Mobile is licensed under the [Apache License 2.0](LICENSE). Some bundled components keep their own licenses; [NOTICE](NOTICE) lists them.

Hydra isn't affiliated with Valve, Epic Games or any game publisher. Names, logos and artwork belong to their owners.
