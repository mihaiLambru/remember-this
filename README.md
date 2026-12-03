# Remember This

Remember This is a local clipboard-history app for macOS with an Android
companion for sending text to a paired Mac. Devices discover each other on the
local network; there is no account, cloud relay, or delivery queue.

The companion transport is under development. Pairing and signed text transfer
are implemented, but physical end-to-end validation of the latest security
migration is still pending. Image/file delivery and receiver-side device
revocation are not implemented. See [security status](docs/security.md) before
using the app for sensitive content.

## Documentation

- [User guide](docs/user-guide.md): clipboard history, pairing, sharing, and troubleshooting.
- [Development](docs/development.md): prerequisites, builds, tests, protocol generation, and CI.
- [Architecture](docs/architecture.md): components and the current pairing/transfer flow.
- [Security and data storage](docs/security.md): implemented controls and remaining gaps.
- [Protocol schemas and specification](packages/protocol/README.md).

## Platforms and current scope

| Component | Requirement | Current behavior |
| --- | --- | --- |
| macOS | macOS 14+ | Clipboard history, Quick Paste (`⌘⇧V`), QR invitations, local text receiver |
| Android | Android 10+ (API 29); compile/target API 36 | QR scanning, paired-Mac discovery, user-selected text sharing |
| Linux CLI (`rt`) | Go to build; no runtime packages | Pairs by address and pairing code, sends text over LAN or private VPN |
| iOS | Separate Xcode project | Experimental client; not verified against the current signed transport |

Share Sheet filters include images and files, but selecting those currently
returns an unsupported-streaming error. The schema's 100 MiB file limit is a
planned capability, not a working file-transfer feature.

## Build locally

Run from the repository root; Android Studio is optional.

```sh
# macOS: active Swift toolchain and macOS SDK required
cd apps/macos
bash scripts/build-app.sh
open "build/Remember This.app"
```

```sh
# Android: JDK 21 and Android SDK 36 required
cd apps/android
./gradlew --no-daemon testDebugUnitTest assembleDebug
adb install -r app/build/outputs/apk/debug/app-debug.apk
```

For pairing, open Mac Settings → **Pair iPhone…** (the current label also serves
Android), then scan with Android's **Pair Mac** button. Both devices must be on
the same network. See the [user guide](docs/user-guide.md) for the full flow.

For Linux, see [`apps/linux`](apps/linux/README.md).

## Repository

```text
apps/macos/             SwiftUI app, clipboard core, and Network.framework receiver
apps/android/           Kotlin/Compose app, NSD discovery, OkHttp client
apps/linux/             Go command-line sender (`rt`)
apps/ios/RememberThisIOS/ Experimental iOS app and Share extension
packages/protocol/      Shared .proto schemas and protocol design documents
docs/                   User and contributor documentation
.github/workflows/      CI artifacts and tagged releases
```

CI uploads macOS, iOS Simulator, Linux, and unsigned Android release artifacts. Tagged
releases publish the macOS and iOS Simulator archives and the Linux `rt`
binaries; Android is available from the CI artifact. See [development](docs/development.md#ci-and-release-artifacts).
