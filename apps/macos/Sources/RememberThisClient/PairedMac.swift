import CryptoKit
import Foundation

/// A Mac that accepted this device. `id` is the Mac's receiver ID.
public struct PairedMac: Codable, Hashable, Identifiable, Sendable {
    public let id: String
    public let name: String
    let pairingID: String
    let signingKey: Data
    let tlsPin: Data
}

/// What this device signs with. The Mac remembers it when pairing.
public struct SenderIdentity: Codable, Sendable {
    let id: UUID
    let privateKey: Data

    public init() {
        id = UUID()
        privateKey = Curve25519.Signing.PrivateKey().rawRepresentation
    }
}
