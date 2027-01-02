import Foundation

/// Messages are meant for the user and never contain secrets or the sent text.
public enum MacClientError: LocalizedError, Equatable {
    case unreachable
    case localNetworkDenied
    case timedOut
    case identityMismatch
    case invalidSignature
    case invalidReply
    case pairingRefused
    case sessionRefused
    case textTooLarge
    case rejected(String)

    public var errorDescription: String? {
        switch self {
        case .unreachable: "Could not connect to the Mac. Check that Remember This is running there and that both devices are on the same network."
        case .localNetworkDenied: "Remember This is not allowed to use the local network. Turn on Local Network for it in Settings."
        case .timedOut: "The Mac did not answer in time. Check that Remember This is running there."
        case .identityMismatch: "This Mac’s identity does not match the pairing. Nothing was sent."
        case .invalidSignature: "The Mac sent an invalid signature."
        case .invalidReply: "The Mac sent an unexpected reply."
        case .pairingRefused: "The Mac closed the connection. Keep its pairing window open and scan a new code."
        case .sessionRefused: "The Mac closed the connection, so delivery is not confirmed. If it no longer knows this device, pair it again."
        case .textTooLarge: "This text is too large. The limit is just under 1 MiB."
        case .rejected(let reason): "The Mac rejected the text: \(reason)"
        }
    }
}
