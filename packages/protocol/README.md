# Remember This protocol

This package owns the language-neutral contract used by every Remember This
client. It is intentionally independent of any UI implementation.

## Versioning

The protocol uses semantic versions. A client must reject a peer whose major
version it does not support. Additive, backward-compatible fields are minor
version changes.

## Initial scope

- QR-initiated device pairing
- trusted local-network discovery
- encrypted transfer of text, images, and files

The schemas are Protobuf so Swift, Kotlin, Rust, and test tooling can generate
types from one source of truth. Current transport major version 2, used by
macOS, iOS, Android and the Linux CLI, runs over TLS WebSockets pinned by the pairing
invitation. Phones find the Mac with Bonjour; the CLI takes an address. The generated
namespace still contains `v1`; it does not indicate runtime compatibility.

Signed pairing and text delivery use generated types. File/image offer, chunk,
and completion messages are schema-only today. The linked specifications include
target requirements that are not all implemented. See the
[current architecture](../../docs/architecture.md) and
[security status](../../docs/security.md) for actual behavior and gaps.

- [Discovery, transport, pairing, and transfer rules](discovery.md)
- [Security and threat model](security.md)
- [Implementation milestones, tests, and platform risks](implementation-plan.md)
