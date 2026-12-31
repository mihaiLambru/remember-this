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
the app icon used by the Mac and Android apps. The colors are repeated in Swift and
Kotlin; change them together. No script renders `app-icon.svg`:
export it at each size in `apps/macos/Resources/AppIcon.iconset`, then run

```sh
cd apps/macos
swift scripts/create-icns.swift Resources/AppIcon.iconset Resources/AppIcon.icns
```

On Android, repeat path changes in `res/drawable/app_icon_*.xml`.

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
1.38.1). From `apps/macos`:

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
- macOS: Swift tests and the standalone unit-test executable, then application archive.
- iOS: unsigned Simulator build of the placeholder project.
- Android: JDK 21, `test assembleRelease`, unsigned APK upload.
- Linux: `go vet`, `go test`, amd64/arm64 builds, binaries uploaded as an artifact.

Artifacts expire after 14 days. `.github/workflows/release.yml` accepts `vX.Y.Z`
tags and publishes the macOS zip/checksum and the Linux
`rt` binaries with checksums to GitHub Releases. It does not build or attach an
Android APK or anything for iOS.

Two CI jobs currently fail: `ios` (Swift compile errors in the placeholder) and
`protocol` (`buf lint` expects the schemas under `rememberthis/protocol/v1/`).

## Manual verification still required

Use matching builds and a new QR after protocol changes. Verify pairing, signed
text transfer, restart persistence, pin-change rejection, expired/used QR
rejection, unknown phone rejection, replay rejection, oversized-frame rejection,
and discovery after a Wi-Fi/IP change. Verify Android Ed25519 provider support on
each supported OS/device family. For `rt`, verify connect and send over both the
local network and a VPN, and again after restarting the Mac app. Physical
pairing/transfer confirmation is pending; consult [security limitations](security.md#remaining-work).
