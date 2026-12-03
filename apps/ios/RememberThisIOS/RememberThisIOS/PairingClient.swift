import CryptoKit
import Foundation
import Network
import Security
import UIKit

@MainActor
final class PairingClient: ObservableObject {
    @Published private(set) var state = ""

    func pair(invitation: QRPairingInvitation, endpoint: NWEndpoint, store: PairingStore) async throws {
        state = "Connecting securely…"
        let tls = NWProtocolTLS.Options()
        sec_protocol_options_set_min_tls_protocol_version(tls.securityProtocolOptions, .TLSv13)
        configurePSK(invitation.receiverTLSPKISHA256, on: tls)

        let parameters = NWParameters(tls: tls, tcp: NWProtocolTCP.Options())
        let webSocket = NWProtocolWebSocket.Options()
        webSocket.setSubprotocols(["rememberthis.v1"])
        webSocket.setAdditionalHeaders([("X-Remember-This-Path", "/v1/pair")])
        parameters.defaultProtocolStack.applicationProtocols.insert(webSocket, at: 0)
        let connection = NWConnection(to: endpoint, using: parameters)

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            var resumed = false
            let timeout = DispatchWorkItem {
                guard !resumed else { return }
                resumed = true
                connection.cancel()
                continuation.resume(throwing: PairingError.receiverUnavailable)
            }
            connection.stateUpdateHandler = { state in
                guard !resumed else { return }
                switch state {
                case .ready: resumed = true; timeout.cancel(); continuation.resume()
                case .failed: resumed = true; timeout.cancel(); continuation.resume(throwing: PairingError.secureConnectionFailed)
                case .cancelled: resumed = true; timeout.cancel(); continuation.resume(throwing: PairingError.receiverUnavailable)
                default: break
                }
            }
            connection.start(queue: .main)
            DispatchQueue.main.asyncAfter(deadline: .now() + 10, execute: timeout)
        }
        defer { connection.cancel() }

        state = "Pairing…"
        let request = PairingRequestMessage(
            type: "pairing_request",
            receiverID: invitation.receiverID,
            pairingSecret: invitation.secret.base64URLEncodedString(),
            senderID: store.phoneID.uuidString.lowercased(),
            senderSigningPublicKey: store.signingPublicKey.base64URLEncodedString(),
            deviceName: UIDevice.current.name
        )
        let requestData = try JSONEncoder().encode(request)
        try await send(requestData, on: connection)
        let responseData = try await receive(on: connection)
        let response = try JSONDecoder().decode(PairingResultMessage.self, from: responseData)
        guard response.type == "pairing_result", response.receiverID == invitation.receiverID,
              response.receiverSigningPublicKey.base64URLDecodedData() == invitation.receiverSigningPublicKey,
              response.receiverTLSPin.base64URLDecodedData() == invitation.receiverTLSPKISHA256 else { throw PairingError.pairingRejected }
        store.save(PairedMac(id: response.receiverID, pairingID: response.pairingID, name: response.receiverName, signingPublicKey: invitation.receiverSigningPublicKey, tlsSPKISHA256: invitation.receiverTLSPKISHA256, tlsPSK: invitation.receiverTLSPKISHA256))
        state = "Paired with \(response.receiverName)"
    }

    private func send(_ data: Data, on connection: NWConnection) async throws {
        try await withCheckedThrowingContinuation { continuation in
            connection.send(content: data, contentContext: .defaultMessage, isComplete: true) { error in
                error == nil ? continuation.resume() : continuation.resume(throwing: error!)
            }
        }
    }

    private func receive(on connection: NWConnection) async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            connection.receiveMessage { data, _, _, error in
                if let data { continuation.resume(returning: data) }
                else { continuation.resume(throwing: error ?? PairingError.pairingRejected) }
            }
        }
    }

    func sendText(_ text: String, to mac: PairedMac, endpoint: NWEndpoint) async throws {
        guard text.utf8.count <= 1_048_576 else { throw PairingError.pairingRejected }
        state = "Sending…"
        let connection = try await secureConnection(to: endpoint, psk: mac.tlsPSK, path: "/v1/transfer")
        defer { connection.cancel() }
        let transfer = TextTransferMessage(type: "transfer_text", pairingID: mac.pairingID, transferID: UUID().uuidString.lowercased(), text: text)
        try await send(JSONEncoder().encode(transfer), on: connection)
        let receiptData = try await receive(on: connection)
        let receipt = try JSONDecoder().decode(TransferReceiptMessage.self, from: receiptData)
        guard receipt.accepted else { throw PairingError.pairingRejected }
        state = "Sent to \(mac.name)"
    }

    private func secureConnection(to endpoint: NWEndpoint, psk: Data, path: String) async throws -> NWConnection {
        let tls = NWProtocolTLS.Options()
        sec_protocol_options_set_min_tls_protocol_version(tls.securityProtocolOptions, .TLSv13)
        configurePSK(psk, on: tls)
        let parameters = NWParameters(tls: tls, tcp: NWProtocolTCP.Options())
        let webSocket = NWProtocolWebSocket.Options()
        webSocket.setSubprotocols(["rememberthis.v1"])
        webSocket.setAdditionalHeaders([("X-Remember-This-Path", path)])
        parameters.defaultProtocolStack.applicationProtocols.insert(webSocket, at: 0)
        let connection = NWConnection(to: endpoint, using: parameters)
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            var resumed = false
            let timeout = DispatchWorkItem {
                guard !resumed else { return }
                resumed = true
                connection.cancel()
                continuation.resume(throwing: PairingError.receiverUnavailable)
            }
            connection.stateUpdateHandler = { state in
                guard !resumed else { return }
                switch state {
                case .ready: resumed = true; timeout.cancel(); continuation.resume()
                case .failed: resumed = true; timeout.cancel(); continuation.resume(throwing: PairingError.secureConnectionFailed)
                case .cancelled: resumed = true; timeout.cancel(); continuation.resume(throwing: PairingError.receiverUnavailable)
                default: break
                }
            }
            connection.start(queue: .main)
            DispatchQueue.main.asyncAfter(deadline: .now() + 10, execute: timeout)
        }
        return connection
    }

    private func configurePSK(_ psk: Data, on options: NWProtocolTLS.Options) {
        let key = psk.withUnsafeBytes { DispatchData(bytes: $0) }
        let identity = Data("rememberthis.v1".utf8).withUnsafeBytes { DispatchData(bytes: $0) }
        sec_protocol_options_add_pre_shared_key(options.securityProtocolOptions, key as __DispatchData, identity as __DispatchData)
    }
}

private struct PairingRequestMessage: Codable {
    let type, receiverID, pairingSecret, senderID, senderSigningPublicKey, deviceName: String
}

private struct PairingResultMessage: Codable {
    let type, pairingID, receiverID, receiverName, receiverSigningPublicKey, receiverTLSPin: String
}

private struct TextTransferMessage: Codable { let type, pairingID, transferID, text: String }
private struct TransferReceiptMessage: Codable { let type, transferID: String; let accepted: Bool; let rejectionReason: String? }

private extension String {
    func base64URLDecodedData() -> Data? { Data(base64URLEncoded: self) }
}
