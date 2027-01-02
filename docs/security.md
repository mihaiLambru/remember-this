# Security and data storage

This describes the current macOS, iOS, Android and Linux CLI code, not a security
certification.
The hardening goal is incomplete. Latest physical pairing and signed transfer
validation is pending; a successful build or QR unit test does not prove it.

## Implemented controls

- Mac requires TLS 1.3. Android checks SHA-256 of certificate `publicKey.encoded`
  (SPKI) against the QR/stored pin. Mac extracts SPKI through OpenSSL.
- Android bypasses hostname matching because Bonjour resolves a LAN address;
  authentication depends on the explicit pin check.
- QR pairing uses a random 32-byte, five-minute, one-use secret. Requests and
  results carry Ed25519 signatures; Android verifies the Mac using the QR key.
- Each text session uses fresh nonces and a session ID. Mac verifies phone
  authentication with the pairing's saved key; Android checks signed acceptance.
  Text payloads contain the session ID and a phone signature.
- Mac requires binary WebSocket metadata, decodes Protobuf, and caps messages at
  1 MiB, including overhead.
- Transfer IDs are recorded by pairing in Keychain and duplicates rejected for
  24 hours. Recording must succeed before invoking the clipboard callback.
- A global rolling limit accepts 30 connections/minute. Address-string prefix
  filtering attempts to restrict peers to private/link-local addresses.
- The Linux CLI requires TLS 1.3, checks the SPKI pin during the handshake and
  verifies the Mac's signatures. It trusts the pairing code, not the address.
- The iOS client requires TLS 1.3, checks the SPKI pin during the handshake, turns
  off TLS session resumption so that the check always runs, and verifies the
  Mac's signatures and the receipt's transfer ID. Connecting and each reply have a
  10-second deadline, and messages over 1 MiB are refused before decoding.
- The Mac accepts `localhost`, `::1` (not IPv4 `127.0.0.1`), private-range,
  link-local IPv6 and 100.64.0.0/10 peers.
- The copied pairing code is marked concealed and skipped by clipboard history.
  Other clipboard tools or Universal Clipboard may still see it until it expires.

## Where data is stored

| Data | Storage |
| --- | --- |
| Mac clipboard history | `RememberThis/clipboard-history.json` under the app's Application Support directory; atomic JSON writes, no application-level encryption |
| Mac clipboard attachments | App-controlled Application Support storage, separate from the unimplemented network Incoming feature |
| Mac signing key and device ID | Keychain service `com.rememberthis.app.pairing` |
| Mac TLS identity | Exportable RSA-2048 private key/certificate in PKCS#12; archive/password stored separately in Keychain service `com.rememberthis.app.transport.v2.rsa` |
| Mac paired phones | Keychain service `com.rememberthis.app.paired-devices.v4` |
| Mac transfer IDs/timestamps | Keychain service `com.rememberthis.app.transfer-receipts.v1` |
| Linux CLI identity and pairing | `~/.config/remember-this/` (directory 0700, files 0600), **not encrypted** |
| Android identity | Ed25519 PKCS#8 key and device UUID in encrypted preferences `remember-this-device-identity-v2`, protected by an Android Keystore AES-256-GCM master key |
| Android paired Macs | Encrypted preferences `remember-this-pairings` protected by a Keystore master key; app backup disabled |
| iOS identity and paired Macs | One Keychain item, service `app.rememberthis.ios.pairings`, readable only while the iPhone is unlocked and never synced or restored to another device; shared with the Share extension through a Keychain access group |
| QR secret | Mac memory and the invitation QR; not a durable pairing credential |

The Ed25519 keys on Android and iOS are software keys protected by the system key
store, not non-exportable hardware keys. Provider availability must be tested across
the Android 10+ device/OS range.

Mac TLS generation invokes `/usr/bin/openssl`, writes an unencrypted temporary
PEM key, then deletes the temporary directory. Explicit restrictive permissions
are not currently set. It does not use a non-exportable `SecKey` identity.

## Migration and removal

Android clears old pairings on initialization with protocol marker 2. Mac deletes
legacy Keychain pairing services and reads v4 records. Old interim UserDefaults
pairing data is not actively cleared. Re-pair after the security migration.

The delete button on Android and iOS removes local trust only; it does not revoke
the phone on Mac. Clearing clipboard history does not remove identities or pairings.
Clearing Android app data requires re-pairing. iOS can keep the Keychain item, and
so the identity and pairings, after the app is deleted. Deleting the Mac bundle should
not be assumed to delete Keychain records.

## Remaining work

- Explicit handshake/read deadlines, concurrent-connection bounds, per-peer rate
  limiting, and complete close/error cleanup are missing. Invalid requests can
  close silently. Android can wait indefinitely on unhandled close/text paths.
- Peer filtering (`PeerAddress`) uses `host.debugDescription` prefixes rather than robust address
  parsing/interface binding. It excludes some local ranges and cannot establish
  same-link access. No explicit Wi-Fi/Ethernet restriction is configured.
- Android lacks strict session message-order enforcement, receipt transfer-ID
  correlation, and incoming message-size checks before decoding.
- Actual HTTP paths are not independently enforced. Duplicate header names can
  fail Swift dictionary creation. Strict unknown-field/canonical validation is
  absent.
- File/image delivery is rejected by the UI. Chunk ordering, the schema's 256 KiB
  chunk rule and 100 MiB transfer ceiling are not enforced by a file receiver;
  comments in `.proto` files do not enforce limits.
- Receiver-side revocation and active-session invalidation are missing.
- Receipts are recorded before an asynchronous clipboard update. A crash can
  reject a retry without applying text; success is not durable proof that the
  clipboard changed. The receipt list is not capacity-bounded within 24 hours.
- On the Mac, Keychain read errors are treated as missing records. iOS reports them
  and keeps the existing identity.
- Mac storage failure handling, secure TLS-key creation, cross-language signing
  fixtures, adversarial tests, hardware persistence tests, and a complete security
  review remain outstanding.

Avoid including QR values, private keys, pairing records or clipboard contents
in diagnostics and bug reports.
