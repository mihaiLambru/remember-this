import AppKit
import Combine
import CoreImage
import CryptoKit
import Foundation
import Security
import RememberThisProtocol

@MainActor
final class PairingInvitationManager: ObservableObject {
    @Published private(set) var invitation: PairingInvitation?
    @Published private(set) var receiverStatus = "Local receiver not started"

    private let keychain = PairingKeychain()
    private let tlsIdentity = LocalTLSIdentity.shared
    private let receiver = LocalReceiver()
    private var expiryTimer: Timer?
    private var receiverStatusObserver: AnyCancellable?

    init() {
        receiverStatusObserver = receiver.$status.sink { [weak self] status in
            self?.receiverStatus = status
        }
    }

    func createInvitation() {
        let receiverID = keychain.loadOrCreateDeviceID()
        let signingPublicKey = keychain.loadOrCreateSigningPublicKey()
        let tlsPin = tlsIdentity.spkiSHA256
        let secret = Self.randomBytes(count: 32)
        let expiration = Date().addingTimeInterval(5 * 60)
        let payload = PairingInvitationPayload(
            receiverID: receiverID,
            signingPublicKey: signingPublicKey,
            tlsSPKISHA256: tlsPin,
            secret: secret,
            expiresAt: expiration
        )

        invitation = PairingInvitation(
            qrImage: Self.makeQRCode(for: payload.uri),
            uri: payload.uri,
            expiresAt: expiration,
            secret: secret
        )
        scheduleExpiry(at: expiration)
    }

    func startReceiver(onTextReceived: @escaping @Sendable (String) -> Void) {
        let receiverID = keychain.loadOrCreateDeviceID()
        receiver.start(
            receiverID: receiverID,
            tlsIdentity: tlsIdentity,
            acceptPairing: { [weak self] request in
                MainActor.assumeIsolated { self?.accept(request) }
            },
            signReceiver: { [weak self] data in
                MainActor.assumeIsolated { self?.keychain.sign(data) ?? Data() }
            },
            acceptText: onTextReceived
        )
    }

    func clearInvitation() {
        invitation = nil
        expiryTimer?.invalidate()
        expiryTimer = nil
    }

    private func scheduleExpiry(at expiration: Date) {
        expiryTimer?.invalidate()
        expiryTimer = Timer.scheduledTimer(withTimeInterval: max(expiration.timeIntervalSinceNow, 0), repeats: false) { [weak self] _ in
            Task { @MainActor in
                self?.invitation = nil
            }
        }
    }

    private func accept(_ request: RTPairingRequest) -> RTPairingResult? {
        guard let invitation,
              invitation.expiresAt > Date(),
              request.receiverID == keychain.loadOrCreateDeviceID().uuidString.lowercased(),
              request.pairingSecret == invitation.secret,
              request.requestID.count == 32, request.nonce.count == 32,
              UUID(uuidString: request.senderID) != nil,
              request.senderSigningPublicKey.count == 32,
              !request.deviceName.isEmpty, request.deviceName.count <= 64,
              (try? Curve25519.Signing.PublicKey(rawRepresentation: request.senderSigningPublicKey).isValidSignature(request.signature, for: request.clearingSignature().serializedData())) == true else { return nil }
        clearInvitation()
        var result = RTPairingResult()
        result.requestID = request.requestID
        result.pairingID = UUID().uuidString.lowercased()
        result.receiverID = keychain.loadOrCreateDeviceID().uuidString.lowercased()
        result.deviceName = Host.current().localizedName ?? "This Mac"
        result.receiverSigningPublicKey = keychain.loadOrCreateSigningPublicKey()
        result.receiverTlsSpkiSha256 = tlsIdentity.spkiSHA256
        result.nonce = Self.randomBytes(count: 32)
        result.signature = keychain.sign(try! result.clearingSignature().serializedData())
        return result
    }

    private static func makeQRCode(for string: String) -> NSImage? {
        guard let data = string.data(using: .utf8),
              let filter = CIFilter(name: "CIQRCodeGenerator") else { return nil }
        filter.setValue(data, forKey: "inputMessage")
        filter.setValue("M", forKey: "inputCorrectionLevel")
        guard let output = filter.outputImage?.transformed(by: .init(scaleX: 10, y: 10)) else { return nil }
        let representation = NSCIImageRep(ciImage: output)
        let image = NSImage(size: representation.size)
        image.addRepresentation(representation)
        return image
    }

    private static func randomBytes(count: Int) -> Data {
        var bytes = [UInt8](repeating: 0, count: count)
        precondition(SecRandomCopyBytes(kSecRandomDefault, count, &bytes) == errSecSuccess)
        return Data(bytes)
    }
}

struct PairingInvitation {
    let qrImage: NSImage?
    /// The QR contents as text. It carries the one-time secret.
    let uri: String
    let expiresAt: Date
    fileprivate let secret: Data
}

private struct PairingInvitationPayload {
    let receiverID: UUID
    let signingPublicKey: Data
    let tlsSPKISHA256: Data
    let secret: Data
    let expiresAt: Date

    var uri: String {
        let encoded = protobufData().base64URLEncodedString()
        return "rememberthis://pair?d=\(encoded)"
    }

    // Matches rememberthis.protocol.v1.PairingInvitation without requiring a
    // generated Protobuf target in this early macOS package.
    private func protobufData() -> Data {
        var data = Data()
        data.appendVarintField(number: 1, value: 2)
        data.appendLengthDelimitedField(number: 2, value: Data(receiverID.uuidString.lowercased().utf8))
        data.appendLengthDelimitedField(number: 3, value: signingPublicKey)
        data.appendLengthDelimitedField(number: 4, value: tlsSPKISHA256)
        data.appendLengthDelimitedField(number: 5, value: secret)
        data.appendVarintField(number: 6, value: UInt64(expiresAt.timeIntervalSince1970))
        return data
    }
}

private final class PairingKeychain {
    private let service = "com.rememberthis.app.pairing"

    func loadOrCreateDeviceID() -> UUID {
        if let value = read(account: "device-id"), let string = String(data: value, encoding: .utf8), let id = UUID(uuidString: string) {
            return id
        }
        let id = UUID()
        save(Data(id.uuidString.lowercased().utf8), account: "device-id")
        return id
    }

    func loadOrCreateSigningPublicKey() -> Data {
        if let privateKeyData = read(account: "ed25519-private-key"), let privateKey = try? Curve25519.Signing.PrivateKey(rawRepresentation: privateKeyData) {
            return privateKey.publicKey.rawRepresentation
        }
        let privateKey = Curve25519.Signing.PrivateKey()
        save(privateKey.rawRepresentation, account: "ed25519-private-key")
        return privateKey.publicKey.rawRepresentation
    }

    func sign(_ data: Data) -> Data {
        let raw: Data
        if let existing = read(account: "ed25519-private-key") { raw = existing }
        else { _ = loadOrCreateSigningPublicKey(); raw = read(account: "ed25519-private-key")! }
        return try! Curve25519.Signing.PrivateKey(rawRepresentation: raw).signature(for: data)
    }

    private func read(account: String) -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess else { return nil }
        return item as? Data
    }

    private func save(_ data: Data, account: String) {
        let attributes: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        let status = SecItemAdd(attributes as CFDictionary, nil)
        if status == errSecDuplicateItem {
            let query: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: service,
                kSecAttrAccount as String: account
            ]
            let update = [kSecValueData as String: data]
            precondition(SecItemUpdate(query as CFDictionary, update as CFDictionary) == errSecSuccess)
        } else {
            precondition(status == errSecSuccess)
        }
    }
}

private extension RTPairingRequest {
    func clearingSignature() -> RTPairingRequest { var value = self; value.signature = Data(); return value }
}
private extension RTPairingResult {
    func clearingSignature() -> RTPairingResult { var value = self; value.signature = Data(); return value }
}

private extension Data {
    mutating func appendVarintField(number: UInt64, value: UInt64) {
        appendVarint((number << 3) | 0)
        appendVarint(value)
    }

    mutating func appendLengthDelimitedField(number: UInt64, value: Data) {
        appendVarint((number << 3) | 2)
        appendVarint(UInt64(value.count))
        append(value)
    }

    mutating func appendVarint(_ value: UInt64) {
        var remaining = value
        while remaining >= 0x80 {
            append(UInt8(remaining & 0x7f) | 0x80)
            remaining >>= 7
        }
        append(UInt8(remaining))
    }

    func base64URLEncodedString() -> String {
        base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    init?(base64URLEncoded value: String) {
        let normalized = value.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        self.init(base64Encoded: normalized + String(repeating: "=", count: (4 - normalized.count % 4) % 4))
    }
}
