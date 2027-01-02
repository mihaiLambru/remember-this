# Remember This for iOS

Sends text from an iPhone to a paired Mac on the same local network: from the
Share menu of any app, or by pasting what you copied. iOS 17 or later.

- How to use it: [user guide](../../../docs/user-guide.md#pair-a-phone).
- How to install it on your iPhone: [development](../../../docs/development.md#ios).

## Layout

| Folder | Contents |
| --- | --- |
| `RememberThisIOS/` | The app: paired Macs, QR scanner, paste button |
| `RememberThisShare/` | The Share extension |
| `Shared/` | Keychain storage and views used by both |

The protocol client (`RememberThisClient`) and the notebook look
(`RememberThisDesign`) are Swift packages in [`apps/macos`](../../macos), shared
with the Mac app and tested there. Folders are synchronized with Xcode, so new
files join their target by themselves. The fonts come from `packages/design`.

The simulator has no camera and does not ask for local network access. Pairing,
both permissions and the Share extension need a real iPhone.
