# Incremental Word Poker — iOS

Native SwiftUI builds of **Incremental Word Poker** for iPhone and iPad (iOS 16+).

| Folder | Version | What it is |
| --- | --- | --- |
| [`v1-ad-free/`](v1-ad-free/) | 1.0.0 | Ad-free game. No third-party SDKs, no network. |
| [`v2-with-ads/`](v2-with-ads/) | 1.1.0 | Same gameplay plus Google Mobile Ads (ships with Google test ad IDs). |

Each folder is a self-contained Xcode project (`IncrementalWordPoker.xcodeproj`, scheme `IncrementalWordPoker`) plus a Swift package for the game engine. Open the folder you want in Xcode on a Mac, or grab a prebuilt IPA from CI as described below.

## Sideloadable IPA builds

GitHub Actions workflow [`.github/workflows/ios-build.yml`](.github/workflows/ios-build.yml) runs on `macos-15` for every `push`, `pull_request`, and manual `workflow_dispatch`. For both versions it:

1. Selects the latest stable Xcode
2. Runs `swift test`
3. Resolves Swift packages and builds an unsigned Release iOS device `.app`
4. Packages a Sideloadly / AltStore-ready IPA:
   - `IncrementalWordPoker-v1-AdFree.ipa`
   - `IncrementalWordPoker-v2-WithAds.ipa`

### Download IPAs from GitHub Actions

1. Open the **Actions** tab of this repository.
2. Open the latest **iOS Build** run (or start one with **Run workflow**).
3. Under **Artifacts**, download:
   - `IncrementalWordPoker-v1-AdFree-ipa`
   - `IncrementalWordPoker-v2-WithAds-ipa`
4. Unzip each downloaded artifact. GitHub wraps the artifact, so the `.ipa` is inside that zip.
5. Sideload the `.ipa` with [Sideloadly](https://sideloadly.io/) or [AltStore](https://altstore.io/). Those tools re-sign the unsigned IPA with your Apple ID.

The CI IPAs are unsigned on purpose so Sideloadly and AltStore can sign them for your device.
