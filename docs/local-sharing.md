# Local sharing

Remember This transfers content directly between your devices, over the local
network or a private VPN. It has no cloud relay, account service, remote queue,
or public-Internet fallback. The receiver listens on TCP port 47653, which the
[Linux CLI](../apps/linux/README.md) connects to by address. A phone can pair
with more than one Mac, but a transfer can only complete while the phone and
target Mac are reachable on the same LAN.

## Current implementation

The current milestone implements secure pairing and text delivery:

- The macOS app starts a TLS 1.3 WebSocket receiver when it launches.
- It advertises `_rememberthis._tcp` through Bonjour/DNS-SD.
- The iOS app scans a pairing QR code, discovers the matching Mac through
  Bonjour, and saves the pairing locally.
- The iOS Share extension accepts text. If more than one paired Mac is
  reachable, it asks the user which Mac should receive it.
- The macOS receiver writes accepted text to the system clipboard.

Images, files, resumable transfers, and the 100 MiB file-transfer limit are
specified in the protocol package but are not yet implemented in the iOS Share
extension or the macOS receiver.

## Pairing and trust

1. On the Mac, open **Settings → Pair iPhone** to show a QR code.
2. On the iPhone, choose **Scan Mac QR Code** and scan it.
3. The iPhone validates the QR invitation, then waits for a Bonjour service
   whose receiver ID and TLS-key fingerprint match the invitation.
4. The phone opens an encrypted WebSocket connection and supplies the
   one-time pairing secret.
5. The Mac consumes that invitation and stores a paired-device record. The
   iPhone stores the Mac record after validating the response.

The QR invitation expires after five minutes and the pairing secret is kept in
memory only. A QR code cannot pair a second device after a successful pairing.

## Transport

The receiver uses `NWListener` with a TLS 1.3 pre-shared key (PSK) and
`NWProtocolWebSocket.Options`.

| Item | Value |
| --- | --- |
| Bonjour service | `_rememberthis._tcp` on `local.` |
| WebSocket subprotocol | `rememberthis.v1` |
| Pairing route | `/v1/pair` |
| Text-transfer route | `/v1/transfer` |
| TXT records | `v=1`, receiver `id`, PSK-hash `fp`, `transport=wss` |
| Text limit | 1 MiB |

The Bonjour record is not a trust decision. The iPhone only uses a discovered
endpoint if its advertised receiver ID and SHA-256 PSK fingerprint match a
previous QR pairing.

## Local key storage

The Mac keeps the TLS PSK, its device ID, and paired-phone metadata in
Keychain. On iOS, the phone identity is stored in Keychain. The complete
pairing record is AES-GCM encrypted before it is placed in the App Group
container used by the app and Share extension; the encryption key remains in a
shared Keychain access group.

Release builds must be signed consistently with the same Apple Developer Team
and keychain-access group. Ad-hoc local builds do not have a stable signing
identity and may trigger Keychain access prompts after replacement.

## Product states

- **Reachable** — a stored pairing has a matching Bonjour advertisement.
- **Unavailable** — the Mac is offline, the receiver is not running, local
  network access is denied, or multicast traffic is blocked.
- **Secure connection failed** — the discovered receiver did not establish the
  expected encrypted connection.

There is intentionally no public-Internet fallback when a Mac is unavailable.

## Development verification

On macOS, build the app and verify the listener:

```sh
cd apps/macos
bash scripts/build-app.sh
open -n "build/Remember This.app"
dns-sd -B _rememberthis._tcp local.
```

The browse command should list a Remember This service. Resolve it with
`dns-sd -L <service-name> _rememberthis._tcp local.` to inspect its port and
TXT records.

For iOS, open `apps/ios/RememberThisIOS/RememberThisIOS.xcodeproj` in Xcode.
Physical-device testing is required for camera permission, local-network
permission, Bonjour discovery, Keychain sharing, and Share-extension behavior.

## Related specifications

- [Discovery and wire rules](../packages/protocol/discovery.md)
- [Security model](../packages/protocol/security.md)
- [Implementation plan and test matrix](../packages/protocol/implementation-plan.md)
