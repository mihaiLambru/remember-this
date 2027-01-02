import CryptoKit
import Foundation
import Network
import Security
import RememberThisCore
import RememberThisProtocol

@MainActor final class LocalReceiver: ObservableObject {
    /// Fixed so that clients without Bonjour, such as `rt`, can connect by address.
    private static let port: NWEndpoint.Port = 47653
    @Published private(set) var status = "Starting local receiver…"
    private var listener: NWListener?
    private let devices = PairedDeviceStore()
    private let receipts = ReceiptStore()
    private let connectionLimiter = ConnectionLimiter()

    func start(receiverID: UUID, tlsIdentity: LocalTLSIdentity, acceptPairing: @escaping @Sendable (RTPairingRequest) -> RTPairingResult?, signReceiver: @escaping @Sendable (Data) -> Data, acceptText: @escaping @Sendable (String) -> Void) {
        guard listener == nil else { return }
        let tls = NWProtocolTLS.Options(); sec_protocol_options_set_min_tls_protocol_version(tls.securityProtocolOptions, .TLSv13)
        guard let identity = sec_identity_create(tlsIdentity.identity) else { status = "Unable to create TLS identity"; return }
        sec_protocol_options_set_local_identity(tls.securityProtocolOptions, identity)
        let parameters = NWParameters(tls: tls, tcp: NWProtocolTCP.Options())
        let ws = NWProtocolWebSocket.Options(); ws.maximumMessageSize = 1_048_576
        ws.setClientRequestHandler(.main) { protocols, headers in
            print("DIAG server request \(protocols) \(headers)") // TEMPORARY
            let h = Dictionary(uniqueKeysWithValues: headers.map { ($0.name.lowercased(), $0.value) })
            return protocols.contains("rememberthis.v2") && ["/v2/pair", "/v2/transfer"].contains(h["x-remember-this-path"] ?? "") ? .init(status: .accept, subprotocol: "rememberthis.v2", additionalHeaders: nil) : .init(status: .reject, subprotocol: nil, additionalHeaders: nil)
        }
        parameters.defaultProtocolStack.applicationProtocols.insert(ws, at: 0)
        // Lets a restarted app take the port back while old connections linger.
        parameters.allowLocalEndpointReuse = true
        do {
            let listener = try NWListener(using: parameters, on: Self.port)
            listener.service = .init(name: Host.current().localizedName ?? "Remember This", type: "_rememberthis._tcp", domain: nil, txtRecord: BonjourTXTRecord.encode(["v":"2", "id":receiverID.uuidString.lowercased(), "fp":tlsIdentity.spkiSHA256.base64URLEncodedString(), "transport":"wss"]))
            listener.stateUpdateHandler = { [weak self] state in Task { @MainActor in
                if case .ready = state { self?.status = "Available on this local network" }
                if case .failed(let error) = state { self?.status = "Unable to start local receiver: \(error.localizedDescription)" }
            } }
            listener.newConnectionHandler = { [weak self] c in Task { @MainActor in
                guard let self, self.connectionLimiter.allow() else { c.cancel(); return }
                self.begin(c, acceptPairing, signReceiver, acceptText)
            } }
            listener.start(queue: .main); self.listener = listener
        } catch { status = "Unable to start local receiver: \(error.localizedDescription)" }
    }
    func stop() { listener?.cancel(); listener = nil; status = "Local receiver stopped" }

    private func begin(_ c: NWConnection, _ accept: @escaping @Sendable (RTPairingRequest)->RTPairingResult?, _ signer: @escaping @Sendable (Data)->Data, _ text: @escaping @Sendable (String)->Void) {
        c.stateUpdateHandler = { print("DIAG server connection \($0)") } // TEMPORARY
        c.start(queue: .main)
        guard case .hostPort(let host, _) = c.endpoint, PeerAddress.isAllowed(host.debugDescription) else { c.cancel(); return }
        receive(c) { [weak self] e in
            guard let self else { c.cancel(); return }
            if case .pairingRequest(let r)? = e.message, let result = accept(r), self.devices.save(.init(id: r.senderID, pairingID: result.pairingID, name: r.deviceName, publicKey: r.senderSigningPublicKey)) {
                var out = RTEnvelope(); out.pairingResult = result; self.send(out, c, close: true)
            } else if case .sessionHello(let hello)? = e.message {
                self.beginSession(c, hello, signer, text)
            } else { c.cancel() }
        }
    }
    private func beginSession(_ c: NWConnection, _ hello: RTSessionHello, _ signer: @escaping @Sendable (Data)->Data, _ text: @escaping @Sendable (String)->Void) {
        guard hello.clientNonce.count == 32, let device = devices.find(pairingID: hello.pairingID) else { c.cancel(); return }
        var challenge = RTSessionChallenge(); challenge.pairingID = hello.pairingID; challenge.clientNonce = hello.clientNonce; challenge.receiverNonce = Data.random(32); challenge.sessionID = Data.random(32)
        var envelope = RTEnvelope(); envelope.sessionChallenge = challenge; send(envelope, c)
        receive(c) { [weak self] e in
            guard let self, case .sessionAuthenticate(let auth)? = e.message, auth.sessionID == challenge.sessionID,
                  let key = try? Curve25519.Signing.PublicKey(rawRepresentation: device.publicKey),
                  key.isValidSignature(auth.signature, for: try! challenge.serializedData()) else { c.cancel(); return }
            var accepted = RTSessionAccepted(); accepted.sessionID = challenge.sessionID; accepted.signature = signer(try! accepted.serializedData())
            var reply = RTEnvelope(); reply.sessionAccepted = accepted; self.send(reply, c)
            self.receivePayload(c, device, challenge.sessionID, text)
        }
    }
    private func receivePayload(_ c: NWConnection, _ device: PairedDevice, _ sessionID: Data, _ text: @escaping @Sendable (String)->Void) {
        receive(c) { [weak self] e in
            guard let self, case .transferPayload(let payload)? = e.message, payload.sessionID == sessionID, payload.transferID.count > 0, payload.utf8Text.count <= 1_048_576,
                  let value = String(data: payload.utf8Text, encoding: .utf8), let key = try? Curve25519.Signing.PublicKey(rawRepresentation: device.publicKey) else { c.cancel(); return }
            var unsigned = payload; unsigned.signature = Data()
            guard key.isValidSignature(payload.signature, for: try! unsigned.serializedData()), self.receipts.record(pairingID: device.pairingID, transferID: payload.transferID) else { self.sendReceipt(payload.transferID, false, "replayed or invalid transfer", c); return }
            text(value); self.sendReceipt(payload.transferID, true, "", c)
        }
    }
    private func receive(_ c: NWConnection, handler: @escaping @MainActor @Sendable (RTEnvelope)->Void) {
        c.receiveMessage { data, context, _, error in Task { @MainActor in
            guard error == nil, let data, let context,
                  let metadata = context.protocolMetadata(definition: NWProtocolWebSocket.definition) as? NWProtocolWebSocket.Metadata,
                  metadata.opcode == .binary,
                  let e = try? RTEnvelope(serializedBytes: data) else { c.cancel(); return }
            await handler(e)
        }}
    }
    private func send(_ e: RTEnvelope, _ c: NWConnection, close: Bool = false) {
        guard let data = try? e.serializedData() else { c.cancel(); return }
        let context = NWConnection.ContentContext(identifier: "rememberthis", metadata: [NWProtocolWebSocket.Metadata(opcode: .binary)])
        c.send(content: data, contentContext: context, isComplete: true, completion: .contentProcessed { _ in if close { DispatchQueue.main.asyncAfter(deadline: .now()+0.25) { c.cancel() } } })
    }
    private func sendReceipt(_ id: String, _ accepted: Bool, _ reason: String, _ c: NWConnection) { var r = RTTransferReceipt(); r.transferID = id; r.accepted = accepted; r.rejectionReason = reason; var e = RTEnvelope(); e.transferReceipt = r; send(e, c, close: true) }
}

private struct PairedDevice: Codable { let id, pairingID, name: String; let publicKey: Data }
private final class PairedDeviceStore {
    private let service = "com.rememberthis.app.paired-devices.v4", account = "records"
    init() {
        // v3 records were created before signed sessions/Protobuf framing.
        // They must not survive the security migration, even as unused data.
        for legacy in ["com.rememberthis.app.paired-devices", "com.rememberthis.app.paired-devices.v3"] {
            let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: legacy]
            SecItemDelete(query as CFDictionary)
        }
    }
    func save(_ device: PairedDevice) -> Bool { var all = load().filter{$0.id != device.id}; all.append(device); guard let d = try? JSONEncoder().encode(all) else{return false}; let q:[String:Any] = [kSecClass as String:kSecClassGenericPassword,kSecAttrService as String:service,kSecAttrAccount as String:account]; let s = SecItemAdd(q.merging([kSecValueData as String:d]){$1} as CFDictionary,nil); return s == errSecSuccess || (s == errSecDuplicateItem && SecItemUpdate(q as CFDictionary,[kSecValueData as String:d] as CFDictionary)==errSecSuccess) }
    private func load()->[PairedDevice] { var v:CFTypeRef?; let q:[String:Any] = [kSecClass as String:kSecClassGenericPassword,kSecAttrService as String:service,kSecAttrAccount as String:account,kSecReturnData as String:true]; guard SecItemCopyMatching(q as CFDictionary,&v)==errSecSuccess,let d=v as? Data else{return []}; return (try? JSONDecoder().decode([PairedDevice].self,from:d)) ?? [] }
    func find(pairingID: String) -> PairedDevice? { load().first { $0.pairingID == pairingID } }
}
private final class ReceiptStore {
    private let service = "com.rememberthis.app.transfer-receipts.v1", account = "receipts"
    func record(pairingID: String, transferID: String) -> Bool { let now = Date().timeIntervalSince1970; var records = load().filter { now - $0.time < 86_400 }; let key = pairingID + ":" + transferID; guard !records.contains(where: {$0.key == key}) else { return false }; records.append(.init(key:key,time:now)); guard let d = try? JSONEncoder().encode(records) else{return false}; let q:[String:Any] = [kSecClass as String:kSecClassGenericPassword,kSecAttrService as String:service,kSecAttrAccount as String:account]; let s=SecItemAdd(q.merging([kSecValueData as String:d]){$1} as CFDictionary,nil); return s == errSecSuccess || (s == errSecDuplicateItem && SecItemUpdate(q as CFDictionary,[kSecValueData as String:d] as CFDictionary)==errSecSuccess) }
    private struct Record: Codable { let key:String; let time:TimeInterval }
    private func load()->[Record] { var v:CFTypeRef?; let q:[String:Any] = [kSecClass as String:kSecClassGenericPassword,kSecAttrService as String:service,kSecAttrAccount as String:account,kSecReturnData as String:true]; guard SecItemCopyMatching(q as CFDictionary,&v)==errSecSuccess,let d=v as?Data else{return []};return (try? JSONDecoder().decode([Record].self,from:d)) ?? [] }
}
private final class ConnectionLimiter {
    private var attempts: [Date] = []
    func allow() -> Bool {
        let cutoff = Date().addingTimeInterval(-60)
        attempts.removeAll { $0 < cutoff }
        guard attempts.count < 30 else { return false }
        attempts.append(Date())
        return true
    }
}
private enum BonjourTXTRecord { static func encode(_ values:[String:String])->Data { values.sorted{$0.key<$1.key}.reduce(into:Data()){ d,p in let x=Data("\(p.key)=\(p.value)".utf8); guard x.count<256 else{return}; d.append(UInt8(x.count));d.append(x) } } }
private extension Data { func base64URLEncodedString()->String { base64EncodedString().replacingOccurrences(of:"+",with:"-").replacingOccurrences(of:"/",with:"_").replacingOccurrences(of:"=",with:"") } }
private extension Data { static func random(_ count: Int) -> Data { var bytes = [UInt8](repeating: 0, count: count); precondition(SecRandomCopyBytes(kSecRandomDefault, count, &bytes) == errSecSuccess); return Data(bytes) } }
