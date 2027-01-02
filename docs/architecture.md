# Architecture

The macOS SwiftUI executable starts the clipboard monitor and receiver through
`AppCoordinator`. `RememberThisCore` owns clipboard history, models, storage and
the peer-address filter (`PeerAddress`).
`PairingInvitationManager` owns QR invitations and the Mac signing identity;
`LocalTLSIdentity` provides the TLS identity. `LocalReceiver` uses
Network.framework for TLS and WebSockets.

The Kotlin/Compose Android app uses CameraX/ML Kit for QR scanning, Android NSD
for discovery, encrypted preferences for identity and pairings, and OkHttp in
`TransferClient` for both pairing and sharing. `ShareActivity` always requires
the user to choose a reachable paired Mac.

The iOS app in `apps/ios` shares Swift code with the Mac through two libraries in
`apps/macos/Package.swift`: `RememberThisClient` (invitation parsing, pinned
WebSocket, pairing, sending, Bonjour) and `RememberThisDesign` (the notebook look).
The app scans the QR code and sends copied text; the `RememberThisShare`
extension sends text and links from other apps. Both read one Keychain item that
holds the identity and pairings, and both wait for the user to choose the Mac.

The Go CLI in `apps/linux` speaks the same pairing and text protocol as Android.
It skips Bonjour: the user gives an address, and the receiver listens on the
fixed port 47653.

The Mac, iPhone and Android apps share one notebook look and follow the system's
light or dark mode. `packages/design` holds the palette, fonts and icon; outlines
are drawn in code (`RememberThisDesign` on Mac and iOS, `Notebook*.kt` on Android)
from seeded points (`SketchGeometry`).

## Discovery and pairing

The steps below name Android; the iPhone does the same. So does `rt`, except that
it receives the invitation as pasted text and connects to a typed address.

Mac advertises `_rememberthis._tcp` with TXT fields `v=2`, `id`, `fp` (SPKI
SHA-256, base64url), and `transport=wss`. Android filters by version, ID and pin.
Discovery records are hints; the TLS pin check authenticates the endpoint.

1. Mac generates a five-minute invitation containing receiver ID, Ed25519 public
   key, TLS SPKI pin, a random 32-byte secret, and expiry. The QR URI is
   `rememberthis://pair?d=BASE64URL_PROTOBUF`.
2. Android scans, discovers a matching Mac, and waits for the user's Pair action.
3. Android opens `/v2/pair` over pinned TLS and sends a signed Protobuf
   `PairingRequest` in `Envelope`.
4. Mac validates the invitation and signature, consumes the invitation, stores
   the phone in Keychain, and sends a signed `PairingResult`.
5. Android verifies request ID, receiver ID, signature and pin, then persists trust.

Failed persistence or a lost response can consume the invitation without a
completed pairing. Generate a fresh QR to retry.

## Signed text delivery

Each Share creates a new connection to `/v2/transfer`. Pairing and sharing reuse
the same client TLS/WebSocket setup, rather than a long-lived socket.

1. Android sends `SessionHello` with pairing ID and random client nonce.
2. Mac looks up the paired device and returns `SessionChallenge` with receiver
   nonce and random session ID.
3. Android signs the serialized challenge in `SessionAuthenticate`.
4. Mac verifies using the saved phone key and returns signed `SessionAccepted`.
5. Android verifies acceptance and sends `TransferPayload` with text, transfer ID,
   session ID, and signature. Signing serializes the message with signature cleared.
6. Mac verifies session binding and signature, records the transfer ID, schedules
   the clipboard update, and sends a receipt.

Frames are binary Protobuf `Envelope` messages with `rememberthis.v2` subprotocol.
The listener requires `X-Remember-This-Path` as a custom header gate; it does not
independently enforce the actual HTTP path per operation.

## Boundaries

The text flow sends one payload without an offer. The listener caps the entire
message at 1 MiB, so envelope overhead reduces the usable text ceiling.
`TransferOffer`, `TransferDecision`, `TransferComplete`, and `TransferChunk` define
future file/image exchanges. They are not wired into a receiving or sending
pipeline. No network Incoming-directory commit or reverse-delivery UI exists.

See [security status](security.md) for implementation gaps and storage semantics.
