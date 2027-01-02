# User guide

## Clipboard history on Mac

Launch Remember This and copy text in another app. Saved entries appear in the
Clipboard window. Click an entry, or choose **Make Current Clipboard** from its
context menu, to put it back on the system clipboard. Paste with `⌘V`.

Press `⌘⇧V` to open Quick Paste from another app. Selecting an entry updates the
clipboard; it does not automatically type into the focused application. If the
shortcut cannot be registered, the app displays a warning. Check whether another
app uses the same shortcut.

Settings provides **Save copied plain text**, the history item limit (10–1,000),
and **Clear Clipboard History**. Individual entries can also be deleted. Clearing
history is separate from deleting pairing records. Clipboard history is stored
locally without application-level encryption; avoid retaining passwords or other
sensitive material. See [data storage](security.md#where-data-is-stored).

## Pair a phone

1. Keep Remember This running on the Mac and connect both devices to the same
   local network. Guest Wi-Fi and client isolation can prevent discovery.
2. Open Mac **Settings → Pair iPhone…**. This label also serves Android. Generate
   a fresh QR if the previous one has expired.
3. On the phone, tap **Pair Mac**, allow the camera, and scan the QR. Android 13+
   also requests Nearby Wi-Fi permission during this flow. The iPhone asks for
   local network access after the first scan; without it, it cannot find the Mac.
4. Wait for **Mac ready to pair** and tap **Pair with this Mac**.
5. Confirm that the Mac appears under **Paired Macs**. **Available on this local
   network** means discovery currently sees its stored identity.

The QR invitation expires after five minutes and can be used once. Scanning alone
does not complete pairing. Treat the QR as a temporary credential and do not
publish it. New security-migration builds invalidate older pairing records;
pair again using a fresh QR from the matching Mac build.

## Send text to Mac

1. In any app on the phone, share plain text or a link.
2. Select **Remember This** in the share menu. On an iPhone it may first have to
   be turned on under **More**.
3. Wait for paired Macs to be discovered, then select **Send to …**.
4. Keep the share screen open until it reports success or failure.
5. Paste on the Mac with `⌘V`, or inspect its clipboard history.

On an iPhone you can also send what you copied: open Remember This and tap
**Paste** on the card of an available Mac. The text is sent at once.

Only text delivery is implemented. On Android, images, documents, and multiple
files may appear as share options but return an unsupported-streaming error. There is no
offline queue, background retry, automatic target selection, or Mac-to-phone
delivery UI.

The text payload check permits up to 1 MiB of UTF-8. The receiver also limits the
entire Protobuf message to 1 MiB, so text near that limit can fail because the
envelope and signature add overhead.

## Send text from Linux

`rt` sends text to the Mac over the local network or a private VPN such as
Tailscale. See the [installation notes](../apps/linux/README.md).

1. On the Mac open **Settings → Pair iPhone…** and choose **Copy pairing code**.
   Keep the window open until pairing finishes.
2. On Linux run `rt connect <mac-ip>` and paste the code at the hidden prompt.
3. Send with `rt some text` or `cat file | rt`.

The Mac must allow incoming connections on TCP port 47653. The code expires
after five minutes, works once, and is kept out of clipboard history. Text you
send **is** saved in clipboard history, unencrypted on disk. Content that other
apps mark as concealed (such as password managers) is no longer recorded.

## Remove a pairing

Tap the delete icon beside a Mac on the phone to remove its local pairing record.
This does **not** revoke that phone on the Mac. Receiver-side paired-device
management and revocation are still outstanding; see [security limitations](security.md#remaining-work).

## Troubleshooting `rt`

| Message | Checks |
| --- | --- |
| `cannot connect to …` | Remember This is running, the address is current, port 47653 is allowed, and this machine's address is one the Mac accepts (private ranges or 100.64.0.0/10). |
| `the Mac closed the connection` while pairing | Keep the pairing window open, copy a new code and retry. |
| `the Mac closed the connection` while sending | The Mac may no longer know this device: run `rt connect` again. |
| `the Mac's identity does not match` | The address may lead to another machine. Verify it before pairing again. |
| `invalid pairing code` | Paste the code exactly as copied; chat apps can alter quotes or add line breaks. |

If Settings on the Mac shows **Unable to start local receiver**, another program
or a second copy of the app may be using port 47653.

## Troubleshooting iPhone

| Symptom | Checks |
| --- | --- |
| The app no longer opens | Apps installed with a free Apple ID expire after 7 days. [Install it again](development.md#ios) over the old one; pairings are kept. |
| The camera or the local network is not allowed | Use **Open Settings** in the app and turn on Camera or Local Network. |
| **Looking for this Mac…** does not end | Keep Remember This open on the Mac and both devices on the same Wi-Fi, without a VPN on the phone. Guest networks and client isolation block discovery. |
| The Mac closed the connection | While pairing, keep the Mac's pairing window open and scan a new code. While sending, the Mac may no longer know this iPhone: pair it again. |
| The Mac's identity does not match | The Mac has a new identity, or another machine answered. Check which one before pairing again. |
| Remember This is missing from the share menu | It appears only for text and links. Turn it on under **More**. |

## Troubleshooting Android

| Symptom | Checks |
| --- | --- |
| Camera does not open | Allow Camera permission in Android app settings, then reopen Pair Mac. |
| QR scanned, Mac never appears | Keep Mac receiver running; check matching app builds, Local Network access where macOS prompts for it, firewall rules, Nearby Wi-Fi permission, and Wi-Fi client isolation. Discovery requires multicast DNS/DNS-SD. |
| Unavailable until discovered | The pairing is saved, but no matching service is currently resolved. Keep both devices on the same network and reopen the app to restart discovery. |
| Unsupported protocol version | Install matching Mac/Android builds and generate a new QR. |
| Secure identity could not be verified | The presented public-key pin differs from stored trust. Verify the intended Mac and re-pair after an intentional identity change. |
| EOFException | The peer closed before a valid response arrived. Check matching protocol builds, invitation expiry, receiver state, and pairing persistence. EOF alone does not identify a TLS failure. |
| Replayed or invalid transfer | Signature validation or receipt persistence failed, or the transfer ID was already recorded. The receiver rejects duplicates for 24 hours. |
| Sending stays open | Explicit session deadlines and all close/error paths are not yet implemented. Close the share screen and retry after checking the Mac receiver. |

For development diagnostics, use the [build and device commands](development.md).
Do not include QR secrets, private keys, or clipboard payloads in bug reports.
