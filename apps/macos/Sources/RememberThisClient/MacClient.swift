import CryptoKit
import Foundation
import Network
import RememberThisProtocol
import SwiftProtobuf

/// Speaks the v2 protocol to a Mac receiver; see packages/protocol.
public enum MacClient {
    /// Uses up an invitation and returns the Mac to remember.
    public static func pair(
        with invitation: Invitation,
        at endpoint: NWEndpoint,
        as sender: SenderIdentity,
        deviceName: String
    ) async throws -> PairedMac {
        var request = RTPairingRequest()
        request.requestID = .random32()
        request.receiverID = invitation.receiverID
        request.pairingSecret = invitation.secret
        request.senderID = sender.id.uuidString.lowercased()
        request.senderSigningPublicKey = try sender.publicKey
        request.deviceName = deviceName.isEmpty ? "iPhone" : String(deviceName.prefix(64))
        request.nonce = .random32()
        request.signature = try sender.sign(request.unsignedData())

        let connection = MacConnection(to: endpoint, purpose: .pair, pin: invitation.tlsPin)
        defer { connection.close() }
        try await connection.open()
        guard case .pairingResult(let result) = try await connection.exchange(.pairingRequest(request)),
              result.requestID == request.requestID,
              result.receiverID == invitation.receiverID,
              !result.pairingID.isEmpty
        else { throw MacClientError.invalidReply }
        try verify(result, isSignedBy: invitation.signingKey)
        guard result.receiverTlsSpkiSha256 == invitation.tlsPin else { throw MacClientError.identityMismatch }

        return PairedMac(
            id: invitation.receiverID,
            name: result.deviceName.isEmpty ? "Mac" : result.deviceName,
            pairingID: result.pairingID,
            signingKey: invitation.signingKey,
            tlsPin: invitation.tlsPin
        )
    }

    /// Puts the text on the Mac's clipboard. Returns once the Mac confirms it.
    public static func send(_ text: String, to mac: PairedMac, at endpoint: NWEndpoint, as sender: SenderIdentity) async throws {
        var payload = RTTransferPayload()
        payload.transferID = UUID().uuidString.lowercased()
        payload.utf8Text = Data(text.utf8)
        guard fits(payload) else { throw MacClientError.textTooLarge }

        let connection = MacConnection(to: endpoint, purpose: .transfer, pin: mac.tlsPin)
        defer { connection.close() }
        try await connection.open()

        var hello = RTSessionHello()
        hello.pairingID = mac.pairingID
        hello.clientNonce = .random32()
        guard case .sessionChallenge(let challenge) = try await connection.exchange(.sessionHello(hello)),
              challenge.pairingID == mac.pairingID,
              challenge.clientNonce == hello.clientNonce,
              challenge.sessionID.count == 32
        else { throw MacClientError.invalidReply }

        var authenticate = RTSessionAuthenticate()
        authenticate.sessionID = challenge.sessionID
        authenticate.signature = try sender.sign(challenge.serializedData())
        guard case .sessionAccepted(let accepted) = try await connection.exchange(.sessionAuthenticate(authenticate)),
              accepted.sessionID == challenge.sessionID
        else { throw MacClientError.invalidReply }
        try verify(accepted, isSignedBy: mac.signingKey)

        payload.sessionID = challenge.sessionID
        payload.signature = try sender.sign(payload.unsignedData())
        guard case .transferReceipt(let receipt) = try await connection.exchange(.transferPayload(payload)),
              receipt.transferID == payload.transferID
        else { throw MacClientError.invalidReply }
        guard receipt.accepted else { throw MacClientError.rejected(receipt.rejectionReason) }
    }

    /// Whether the message stays within the limit once it is signed.
    static func fits(_ payload: RTTransferPayload) -> Bool {
        var envelope = RTEnvelope()
        envelope.transferPayload = payload
        envelope.transferPayload.sessionID = Data(count: 32)
        envelope.transferPayload.signature = Data(count: 64)
        guard let size = try? envelope.serializedData().count else { return false }
        return size <= MacConnection.maximumMessageSize
    }

    private static func verify(_ message: some SignedMessage, isSignedBy key: Data) throws {
        guard let key = try? Curve25519.Signing.PublicKey(rawRepresentation: key),
              key.isValidSignature(message.signature, for: try message.unsignedData())
        else { throw MacClientError.invalidSignature }
    }
}

private extension SenderIdentity {
    var publicKey: Data {
        get throws { try Curve25519.Signing.PrivateKey(rawRepresentation: privateKey).publicKey.rawRepresentation }
    }

    func sign(_ data: Data) throws -> Data {
        try Curve25519.Signing.PrivateKey(rawRepresentation: privateKey).signature(for: data)
    }
}

/// Signatures cover the message serialized with its `signature` field empty.
private protocol SignedMessage: SwiftProtobuf.Message {
    var signature: Data { get set }
}

extension RTPairingRequest: SignedMessage {}
extension RTPairingResult: SignedMessage {}
extension RTSessionAccepted: SignedMessage {}
extension RTTransferPayload: SignedMessage {}

private extension SignedMessage {
    func unsignedData() throws -> Data {
        var copy = self
        copy.signature = Data()
        return try copy.serializedData()
    }
}

private extension Data {
    static func random32() -> Data {
        SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }
    }
}
