# Local discovery and transport (v2)

> Wire rules below match the macOS receiver, iOS, Android and the Linux CLI where they
> describe pairing and text. File transfer, deadlines and replay caches marked
> "planned" are not implemented; see [security status](../../docs/security.md).

Remember This connects devices directly, over the **local network or a private
VPN**. It has no relay, cloud service, account service, or public-Internet
fallback. The receiver listens on TCP port 47653. Phones find it through
Bonjour; the Linux CLI is given an address by its user, which only locates the
receiver, while trust comes from the pairing code. Bonjour merely finds a possible receiver; it never grants
that receiver trust.

## Bonjour advertisement

The macOS menu-bar receiver owns one `NWListener` using
`NWParameters(tls:tcp:)` with `NWProtocolWebSocket.Options`. It advertises:

| Field | Value |
| --- | --- |
| DNS-SD type | `_rememberthis._tcp` |
| Domain | `local.` |
| Transport | TLS 1.3 over TCP, WebSocket binary messages (`wss`) |
| Service name | the Mac's name |
| Port | 47653; phones use the advertised value and do not persist it |
| TXT `v` | protocol major version (`2`) |
| TXT `id` | stable receiver UUID, lowercase, with hyphens |
| TXT `fp` | base64url SHA-256 of the receiver TLS certificate SPKI |

`id` and `fp` are public discovery hints, not credentials. The receiver must
withdraw the advertisement when stopped. It must not advertise a pairing secret,
key material, a full device roster, file details, or a routable address in TXT.

On mobile, DNS-SD searches `_rememberthis._tcp` on `.local`. A sender only
offers an endpoint for a stored pairing when its TXT `id` and `fp` match that
pairing, then pins the stored TLS certificate during TLS setup. A changed address
or port is normal; a changed fingerprint is a security failure, not an
automatic re-pair.

Discovery can fail on guest networks, client/AP isolation, multicast-filtering
networks, and some VPN configurations. The product state in those cases is
`unavailable`, with the explanation that both devices must be reachable on the
same local network. There is deliberately no public-Internet fallback. Multicast usually does not
cross a VPN, so VPN access relies on a client that accepts an address.

## TLS and WebSocket

The listener uses TLS 1.3 with a locally generated self-signed certificate and
private key held in macOS Keychain. The invitation conveys its SPKI SHA-256
pin; Bonjour advertises the same public hash. Clients keep the pin and reject a
key mismatch.

The WebSocket subprotocol is `rememberthis.v2`, and clients also send the path in
an `X-Remember-This-Path` header. The path is `/v2/pair` for the one-time pairing exchange and
`/v2/transfer` for normal transfers. It accepts binary Protobuf envelopes only;
reject text frames, compression, and frames above 1 MiB. File bodies use a
separate binary chunk frame described below.

TLS protects transport confidentiality. The authenticated protocol below is
also mandatory: it makes a valid local TLS endpoint insufficient to send or
receive content.

## Pairing protocol

Each app has a long-lived Ed25519 signing key generated locally for protocol
authentication. The Mac also keeps its TLS private key in Keychain; its public
certificate pin is conveyed to a phone only through the on-screen QR invitation.

The invitation (shown as a QR code, or copied as text) is deterministic `PairingInvitation` Protobuf encoding, base64url
without padding inside `rememberthis://pair?d=...`. It is shown only while the
receiver has an in-memory pairing record. The 32-byte secret is generated with
`SecRandomCopyBytes`, expires after 5 minutes, and is deleted after its first
successful use, expiry, receiver restart, or explicit cancel. It is never
written to disk or logs.

1. The phone scans and validates the invitation: version 2, UUID, exact field
   lengths, unexpired time, and a 32-byte secret.
2. It browses Bonjour until it finds the advertised receiver ID, verifies the
   advertised certificate pin against the QR pin, then opens `wss://endpoint/v2/pair`
   using TLS 1.3 certificate pinning before sending a frame.
3. It generates a random 32-byte request ID and nonce and sends
   `PairingRequest`. Its Ed25519 signature covers the deterministic Protobuf
   bytes of every request field except `signature`.
4. The Mac verifies the secret and expiry, field bounds, request signature, and
   consumes the invitation, saves the sender's public key and metadata, then returns a signed
   `PairingResult`, signed the same way.
5. The sender verifies the receiver identity and signature against the QR key,
   then stores the receiver ID, signing key, TLS certificate pin, name, and pairing ID.

If any step fails, neither side creates a usable pairing. A partially written
record must be deleted. Scanning an expired or used QR requires showing a new
one on the Mac.

## Normal-session authentication

After TLS pinning, a peer must complete this exchange before any transfer:

1. Client sends `SessionHello` with its pairing ID and a fresh 32-byte nonce.
2. Receiver responds with `SessionChallenge`, including a fresh 32-byte nonce
   and a random session ID.
3. Client sends `SessionAuthenticate`: the session ID and an Ed25519 signature
   over the serialized `SessionChallenge`.
4. Receiver verifies the signature using the stored sender key and sends
   `SessionAccepted`, signed over the message with `signature` cleared.

No domain separators are used. A 30-second handshake deadline and a single-use
cache for nonces are planned. Application authorization derives only from the
stored pairing ID and key, never from Bonjour name, IP address, or a claimed
device name.

## Transfer frames

Text, implemented: after `SessionAccepted` the sender sends one
`TransferPayload` (no offer), signed with `signature` cleared and bound to the
session ID. The receiver replies with `TransferReceipt` and rejects a repeated
transfer ID for 24 hours.

Images and files, planned: the sender sends `TransferOffer`. The receiver checks
pairing authorization, supported kind, MIME type, filename sanitization, and
`byte_count <= 104857600` (100 MiB) before replying with `TransferDecision`.
Only an accepted offer may send content.

Text is UTF-8 and the whole envelope is at most 1 MiB. For images and files:

- Content: binary chunks; the final SHA-256 must match the offer.

Each chunk is a binary WebSocket frame: `RTCH` (4 bytes), version (1 byte),
transfer UUID (16 bytes), zero-based chunk index (8-byte big-endian), then up
to 256 KiB payload. Chunks must arrive strictly in order. The receiver counts
bytes while streaming, rejects counts beyond the offer or 100 MiB, hashes the
content, and deletes the temporary file on disconnect, timeout, ordering error,
hash mismatch, or rejection. It atomically moves an accepted file to
`Application Support/Remember This/Incoming` only after validation. Text and
images are written to `NSPasteboard` only after successful integrity validation.
The receiver returns `TransferReceipt`.

Planned: duplicate transfer IDs are idempotent for 24 hours, returning the
original receipt without applying clipboard or filesystem side effects again.
