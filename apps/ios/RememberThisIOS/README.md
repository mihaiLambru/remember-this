# Remember This for iOS

**Placeholder: iOS support is not implemented.** The project does not currently
compile and is not part of releases. The rest of this page describes what the
app is meant to do: QR pairing with a Remember This Mac, Bonjour discovery of
paired Macs, and a Share extension that sends text to a reachable paired Mac.

The app uses the local network only. It needs the Camera permission to scan a
pairing QR code and Local Network permission to discover and connect to Macs.
Pairing records are encrypted before they are shared with the Share extension.

For the cross-platform flow and current limitations, see the repository’s
[local-sharing documentation](../../../docs/local-sharing.md).

## Build

Open `RememberThisIOS.xcodeproj` in Xcode and run the `RememberThisIOS` scheme,
or build a simulator binary from the command line:

```sh
xcodebuild build \
  -project RememberThisIOS.xcodeproj \
  -scheme RememberThisIOS \
  -sdk iphonesimulator \
  -configuration Debug \
  CODE_SIGNING_ALLOWED=NO
```

Use a physical iPhone before release: simulator testing cannot prove camera
access, Bonjour discovery, local-network permission, Keychain access-group
sharing, or Share-extension delivery.
