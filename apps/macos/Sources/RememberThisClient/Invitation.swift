import Foundation
import RememberThisProtocol

/// The one-time pairing code shown by the Mac. It carries a secret: never log it.
public struct Invitation: Sendable {
    public let receiverID: String
    public let expiresAt: Date
    let signingKey: Data
    let tlsPin: Data
    let secret: Data

    /// Reads the text of a pairing QR code. Errors never include the input.
    public init(uri: String, now: Date = .now) throws {
        guard let components = URLComponents(string: uri.trimmingCharacters(in: .whitespacesAndNewlines)),
              components.scheme == "rememberthis", components.host == "pair",
              let encoded = components.queryItems?.first(where: { $0.name == "d" })?.value,
              let data = Data(base64URLEncoded: encoded),
              let message = try? RTPairingInvitation(serializedBytes: data)
        else { throw InvitationError.invalid }
        guard message.protocolMajorVersion == 2 else { throw InvitationError.unsupportedVersion }
        guard let id = UUID(uuidString: message.receiverID),
              message.receiverSigningPublicKey.count == 32,
              message.receiverTlsSpkiSha256.count == 32,
              message.pairingSecret.count == 32
        else { throw InvitationError.invalid }

        receiverID = id.uuidString.lowercased()
        signingKey = message.receiverSigningPublicKey
        tlsPin = message.receiverTlsSpkiSha256
        secret = message.pairingSecret
        expiresAt = Date(timeIntervalSince1970: TimeInterval(message.expiresAtUnixSeconds))
        guard expiresAt > now else { throw InvitationError.expired }
    }
}

public enum InvitationError: LocalizedError {
    case invalid, unsupportedVersion, expired

    public var errorDescription: String? {
        switch self {
        case .invalid: "This is not a Remember This pairing code."
        case .unsupportedVersion: "This pairing code needs another version of Remember This. Update the app here and on the Mac."
        case .expired: "This pairing code has expired. Generate a new one on the Mac."
        }
    }
}

extension Data {
    init?(base64URLEncoded value: String) {
        let base64 = value.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        self.init(base64Encoded: base64 + String(repeating: "=", count: (4 - base64.count % 4) % 4))
    }
}
