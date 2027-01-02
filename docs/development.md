# Development

Commands below assume a checkout of this repository. Use the checked-in Gradle
Wrapper; Android Studio is optional. First builds need network access to fetch
Gradle, Maven, and Swift Package dependencies.

## macOS

Use a Swift toolchain compatible with the package and its resolved SwiftProtobuf
dependency, plus its matching macOS SDK. The package targets macOS 14+. Check
`swift --version` and `xcrun --show-sdk-path` when diagnosing toolchain issues.
Do not force an older SDK with `SDKROOT`.

`swift test` needs `XCTest`, which comes with full Xcode. With only the Command
Line Tools it fails with `no such module 'XCTest'`; the other commands still
work.

```sh
cd apps/macos
swift build --product RememberThis
swift test
swift run RememberThisUnitTests
bash scripts/build-app.sh
open "build/Remember This.app"
```

`build-app.sh` creates an ad-hoc signed sandboxed bundle, with network client and
server entitlements. This is a local development build, not a notarized release.
Quit any other Remember This builds first: the receiver uses the fixed port
47653 and advertises a Bonjour service.

The script also copies the fonts from `packages/design` into the bundle. Under
`swift run RememberThis` there is no bundle, so the app shows system fonts.

To create a zip and SHA-256 checksum:

```sh
bash scripts/package-app.sh 0.1.0
```

Outputs are in `apps/macos/dist/`. `APP_VERSION` and `BUILD_NUMBER` control bundle
metadata in the build script; the packaging script takes the version argument.

## Android CLI setup

Install JDK 21, Android SDK command-line tools, SDK platform 36, the matching
build tools, and platform-tools (`adb`). Set `JAVA_HOME` to your JDK and
`ANDROID_HOME` to your SDK location, or provide SDK discovery through a local
`local.properties` containing `sdk.dir`. Do not commit machine-specific paths.
Compile/target SDK is 36; minimum SDK is 29. Java/Kotlin bytecode targets Java 17.

```sh
cd apps/android
./gradlew --no-daemon testDebugUnitTest assembleDebug
adb devices -l
adb install -r app/build/outputs/apk/debug/app-debug.apk
```

Enable Developer options and USB debugging on the phone and accept its USB
authorization prompt. When several devices are connected, use `adb -s SERIAL`.

```sh
adb shell am start -n app.rememberthis.android/.MainActivity
adb shell am start -a android.intent.action.SEND \
  -t text/plain --es android.intent.extra.TEXT 'Remember This test' \
  -n app.rememberthis.android/.ShareActivity
```

Choose the target on the phone. The transfer uses the local network, not the USB
connection. Installing with `-r` preserves data; uninstalling or clearing app
data removes the Android identity and pairings and requires re-pairing.

```sh
./gradlew --no-daemon assembleRelease
# app/build/outputs/apk/release/app-release-unsigned.apk
```

The debug APK is signed with the development key. The release APK is unsigned
and must be signed before installation/distribution. Instrumented tests, when
present, run via `./gradlew connectedDebugAndroidTest` on an emulator or device.
The current small unit-test suite is not proof of end-to-end security.

## iOS

The app in `apps/ios/RememberThisIOS` needs full Xcode 16 or later, recent enough
for the iOS version of your iPhone. It uses the Swift package in `apps/macos`, so
changes there affect both apps.

To install it on an iPhone with a free Apple ID:

1. In Xcode, open **Settings → Accounts**, add your Apple ID, then choose **Manage
   Certificates → + → Apple Development**.
2. Create `apps/ios/RememberThisIOS/Signing.local.xcconfig`, which git ignores,
   with your team ID. To find the ID, open Keychain Access, double-click the new
   *Apple Development* certificate and read **Organizational Unit**.

   ```text
   DEVELOPMENT_TEAM = ABCDE12345
   ```

   If Xcode says the identifier `app.rememberthis.ios` is not available, also add
   one of your own, such as `APP_BUNDLE_ID = com.example.rememberthis`.
3. Connect the iPhone by cable, unlock it and trust the Mac. Turn on **Settings →
   Privacy & Security → Developer Mode** on the iPhone, which restarts it.
4. Open `RememberThisIOS.xcodeproj`, choose your iPhone next to the
   `RememberThisIOS` scheme and press **Run** (`⌘R`).
5. The first time, allow the app on the iPhone in **Settings → General → VPN &
   Device Management**, then open it.

With a free Apple ID the app stops opening after 7 days. Run it again from Xcode
to renew it; do not delete it first, or you may have to pair again.

To only check that it compiles, without an Apple ID:

```sh
cd apps/ios/RememberThisIOS
xcodebuild build -project RememberThisIOS.xcodeproj -scheme RememberThisIOS \
  -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO
```

The shared client is tested in `apps/macos` with `swift test`. The tests that talk
to the real Mac receiver use the Keychain items and the port of the installed app,
so they run only with `RT_RECEIVER_TESTS=1`, as in CI.

## Linux CLI

```sh
cd apps/linux
go vet ./... && go test ./...
./install.sh
```

Tests run against a fake receiver in `internal/fakereceiver`; they do not prove
compatibility with the Swift receiver.

## Shared design

[`packages/design`](../packages/design/README.md) holds the palette, the fonts and
the app icon used by the Mac, iPhone and Android apps. The colors are repeated in
Swift and Kotlin; change them together. No script renders `app-icon.svg`:
export it at each size in `apps/macos/Resources/AppIcon.iconset`, then run

```sh
cd apps/macos
swift scripts/create-icns.swift Resources/AppIcon.iconset Resources/AppIcon.icns
```

On Android, repeat path changes in `res/drawable/app_icon_*.xml`. For iOS, export
the drawing without its border and rounded corners (`viewBox="100 100 824 824"`) as
an opaque 1024 × 1024 PNG in `Assets.xcassets/AppIcon.appiconset`.

## Shared protocol generation

Edit `packages/protocol/pairing.proto` and `transfer.proto`, then regenerate all
consumers. For Go, run `apps/linux/scripts/generate-protocol.sh`. Android reads this directory directly through the Protobuf Gradle
plugin:

```sh
cd apps/android
./gradlew --no-daemon generateDebugProto
```

For Swift, install `protoc` and `protoc-gen-swift` on `PATH`; use a Swift generator
compatible with the runtime version in `apps/macos/Package.resolved` (currently
1.38.1). The Xcode project of the iOS app has its own `Package.resolved`; keep both
on the same version. From `apps/macos`:

```sh
bash scripts/generate-protocol.sh
swift build --product RememberThis
```

Commit the generated `Sources/RememberThisProtocol/*.pb.swift` alongside schema
changes. Normal Mac builds use these checked-in files. The generator uses
`Visibility=Public` because the executable imports a separate protocol target.
The generated namespace still says `v1`; the invitation/discovery/transport
major version is 2. Do not infer runtime compatibility from that namespace.

## CI and release artifacts

`.github/workflows/ci.yml` runs on main pushes, pull requests, and manual dispatch:

- Protocol: `buf lint`.
- macOS: Swift tests, including the shared client against the real receiver, and
  the standalone unit-test executable, then application archive.
- iOS: unsigned Simulator build.
- Android: JDK 21, `test assembleRelease`, unsigned APK upload.
- Linux: `go vet`, `go test`, amd64/arm64 builds, binaries uploaded as an artifact.

Artifacts expire after 14 days. `.github/workflows/release.yml` accepts `vX.Y.Z`
tags and publishes the macOS zip/checksum and the Linux
`rt` binaries with checksums to GitHub Releases. It does not build or attach an
Android APK or anything for iOS: a free Apple ID cannot distribute apps.

The `protocol` CI job currently fails (`buf lint` expects the schemas under
`rememberthis/protocol/v1/`).

## Manual verification still required

Use matching builds and a new QR after protocol changes. Verify pairing, signed
text transfer, restart persistence, pin-change rejection, expired/used QR
rejection, unknown phone rejection, replay rejection, oversized-frame rejection,
and discovery after a Wi-Fi/IP change. Verify Android Ed25519 provider support on
each supported OS/device family. On an iPhone, verify both permission prompts and
their refusal, sharing from Safari and Notes, and pasting. For `rt`, verify connect and send over both the
local network and a VPN, and again after restarting the Mac app. Physical
pairing/transfer confirmation is pending; consult [security limitations](security.md#remaining-work).
