# Local sharing

Remember This sends text from another device to your Mac's clipboard, directly
over the local network or a private VPN. It has no cloud relay, account service,
remote queue, or public-Internet fallback. A transfer completes only while both
devices can reach each other.

## Current implementation

| Sender | How it finds the Mac | How it pairs |
| --- | --- | --- |
| Android | Bonjour (`_rememberthis._tcp`) on the local network | Scans the QR code |
| Linux CLI (`rt`) | An address typed by the user (LAN or private VPN) | Takes the pairing code as pasted text |
| iOS | Bonjour (`_rememberthis._tcp`) on the local network | Scans the QR code |

Only text is delivered. Images and files are described by the protocol schemas
but have no sending or receiving pipeline.

## Pairing and trust

On the Mac open **Settings → Pair iPhone…** (the label is old; it serves every
sender). The window shows a QR code and a **Copy pairing code** button, which
copies the same invitation as text. Keep the window open until pairing finishes:
closing it cancels the invitation.

The invitation carries the Mac's signing key, the SHA-256 pin of its TLS public
key and a one-time secret. It expires after five minutes, works once, and the
secret is kept in memory only. Neither a Bonjour record nor a typed address is a
trust decision: a sender connects only to a server that matches the pin.

## Transport

The receiver uses `NWListener` with TLS 1.3, a self-signed certificate and
`NWProtocolWebSocket.Options`.

| Item | Value |
| --- | --- |
| TCP port | 47653 |
| Bonjour service | `_rememberthis._tcp` on `local.` |
| WebSocket subprotocol | `rememberthis.v2` |
| Pairing route | `/v2/pair` |
| Text-transfer route | `/v2/transfer` |
| TXT records | `v=2`, receiver `id`, certificate public-key hash `fp`, `transport=wss` |
| Message limit | 1 MiB, including the envelope |

The receiver accepts `localhost`, `::1`, private-range, link-local IPv6 and
100.64.0.0/10 (Tailscale and similar) peers.

## Key storage

See [data storage](security.md#where-data-is-stored).

## Product states (phones)

- **Reachable**: a stored pairing has a matching Bonjour advertisement.
- **Unavailable**: the Mac is offline, the receiver is not running, local
  network access is denied, or multicast traffic is blocked.
- **Secure connection failed**: the discovered receiver did not establish the
  expected encrypted connection.

## Development verification

On macOS, build the app and verify the listener:

```sh
cd apps/macos
bash scripts/build-app.sh
open -n "build/Remember This.app"
lsof -nP -iTCP:47653 -sTCP:LISTEN
dns-sd -B _rememberthis._tcp local.
```

## Related specifications

- [Discovery and wire rules](../packages/protocol/discovery.md)
- [Security model](../packages/protocol/security.md)
- [Implementation plan and test matrix](../packages/protocol/implementation-plan.md)
