# Security and threat model (target requirements)

This document specifies intended controls, not a claim that every control is
implemented. Runtime transport major version is 2. Read the
[implementation security status](../../docs/security.md) for current storage,
controls and gaps, including missing revocation, deadlines and file handling.

## Trust boundary

The local network is hostile. A user may trust a Mac after scanning its QR code;
they do not trust every device that can advertise Bonjour records or accept TCP
connections. TLS 1.3 plus the QR-bound certificate pin protects the receiver endpoint.
The signed pairing and session handshakes protect authorization. Both are
required.

| Threat | Required control |
| --- | --- |
| Rogue Bonjour advertisement or DNS-SD spoofing | Match stored receiver ID and the SHA-256 fingerprint of the QR/stored TLS certificate before application data. |
| Man-in-the-middle during first pairing | QR binds the expected Mac signing key, TLS pin, one-time secret, and expiry; the phone refuses a mismatching endpoint. |
| Replayed pairing request | 5-minute one-time secret, request ID replay cache, atomic invitation consumption, and signed fresh nonce. |
| Replayed normal session | 32-byte client/receiver nonces, random session ID, signatures over all values, one-use in-memory cache, 30-second deadline. |
| Stolen old QR image | Expiry, receiver restart invalidation, one-time use, and no durable secret. |
| Lost or compromised phone/Mac | Either side can revoke the pairing. The receiver immediately closes active sessions and rejects future pairing IDs. Re-pairing requires a new QR scan. |
| TLS certificate rotation | Fingerprint change is fail-closed. Present an explicit re-pair flow; never silently update a key through discovery. |
| Unauthorized or oversized upload | Authenticated pairing required before offer; 100 MiB hard ceiling before and during stream; allow-listed types and bounded metadata. |
| Path traversal / malicious files | Ignore directory components, generate destination names, use temporary app-controlled files, atomic commit after hash verification, never execute/open automatically. |
| Clipboard injection through transfer replay | Transfer-ID idempotency cache prevents duplicate side effects for 24 hours. |
| Data leakage through diagnostics | Redact payloads, secrets, tokens, keys, exact filenames, and endpoint addresses from production logs. |

## Key storage and lifecycle

Use Keychain records for all private signing keys and TLS private keys. The iOS pairing
record is AES-GCM encrypted before being written to the App Group container;
its encryption key is a Keychain record shared by the app and Share extension.
On iOS use `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`
for receiver-needed material; use stronger user-presence protection only if it
does not prevent the promised automatic local delivery. On macOS use Keychain
with an app-specific access group and no plaintext exports. Prefer Secure
Enclave-backed keys where the chosen key algorithm and TLS integration support
them, while keeping the protocol compatible with devices where they do not.

Never sync pairing secrets or private identity keys through iCloud Keychain.
Persist only a pairing record containing peer public identity, receiver certificate pin and DER certificate,
pairing ID, display name, creation time, and revocation status. Delete all of it
on unpair. Generate a new receiver TLS certificate only through an explicit
rotation/re-pair process.

## Security decisions to keep explicit

- No automatic trust migration on key or device-ID change.
- A typed address (Linux CLI) only locates the receiver. Pairing still requires
  the one-time pairing code, which carries the receiver's key and TLS pin, so
  the address is never a source of trust.
- Reach is limited to `::1`, private ranges, link-local IPv6 and 100.64.0.0/10 (private VPNs
  such as Tailscale). Carrier-grade NAT shares that last range, so the filter is
  not an authorization control.
- No remote queue, retry server, analytics payload capture, or cloud backup of
  transferred content.
- No automatic execution, preview process, or Finder reveal of incoming files.
- Security review is required before supporting additional MIME types,
  resumable transfers, background wake behavior, or cross-network delivery.
