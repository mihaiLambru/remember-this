import Foundation
import Network
import RememberThisProtocol

/// A WebSocket to one Mac, for one request and reply at a time.
///
/// The TLS handshake fails unless the Mac's public key matches the pin, so not
/// even the HTTP upgrade request reaches an unknown peer. All mutable state is
/// used only on `queue`.
final class MacConnection: @unchecked Sendable {
    enum Purpose: String {
        case pair = "/v2/pair"
        case transfer = "/v2/transfer"
    }

    static let maximumMessageSize = 1_048_576

    private let queue = DispatchQueue(label: "app.rememberthis.client")
    private let connection: NWConnection
    private let purpose: Purpose
    private let timeout: TimeInterval
    private var pending: CheckedContinuation<Data, any Error>?
    private var deadline: DispatchWorkItem?
    private var failure: MacClientError?
    private var isOpen = false

    init(to endpoint: NWEndpoint, purpose: Purpose, pin: Data, timeout: TimeInterval = 10) {
        self.purpose = purpose
        self.timeout = timeout

        let tls = NWProtocolTLS.Options()
        let security = tls.securityProtocolOptions
        sec_protocol_options_set_min_tls_protocol_version(security, .TLSv13)
        // A resumed session would skip the certificate, and the pin with it.
        sec_protocol_options_set_tls_resumption_enabled(security, false)
        let pinCheck = PinCheck()
        sec_protocol_options_set_verify_block(security, { _, trust, complete in
            let trust = sec_trust_copy_ref(trust).takeRetainedValue()
            let chain = SecTrustCopyCertificateChain(trust) as? [SecCertificate]
            let matches = chain?.first.flatMap(CertificatePin.spkiSHA256) == pin
            if !matches { pinCheck.hasFailed = true }
            complete(matches)
        }, queue)

        let parameters = NWParameters(tls: tls)
        parameters.preferNoProxies = true
        // The Mac refuses public IPv6 addresses, which Bonjour may offer first.
        if case .service = endpoint, let ip = parameters.defaultProtocolStack.internetProtocol as? NWProtocolIP.Options {
            ip.version = .v4
        }
        let webSocket = NWProtocolWebSocket.Options()
        webSocket.maximumMessageSize = Self.maximumMessageSize
        webSocket.setSubprotocols(["rememberthis.v2"])
        webSocket.setAdditionalHeaders([("X-Remember-This-Path", purpose.rawValue)])
        parameters.defaultProtocolStack.applicationProtocols.insert(webSocket, at: 0)

        connection = NWConnection(to: endpoint, using: parameters)
        connection.stateUpdateHandler = { [weak self] state in
            self?.stateChanged(to: state, pinFailed: pinCheck.hasFailed)
        }
    }

    func open() async throws {
        _ = try await reply { connection in connection.start(queue: self.queue) }
    }

    /// Sends one message and waits for the Mac's answer.
    func exchange(_ message: RTEnvelope.OneOf_Message) async throws -> RTEnvelope.OneOf_Message? {
        var envelope = RTEnvelope()
        envelope.message = message
        let request = try envelope.serializedData()
        let data = try await reply { connection in
            self.receive()
            connection.send(
                content: request,
                contentContext: .init(identifier: "rememberthis", metadata: [NWProtocolWebSocket.Metadata(opcode: .binary)]),
                completion: .contentProcessed { error in if error != nil { self.fail(self.refused) } }
            )
        }
        guard let envelope = try? RTEnvelope(serializedBytes: data) else { throw MacClientError.invalidReply }
        return envelope.message
    }

    func close() {
        connection.cancel()
    }

    private var refused: MacClientError {
        purpose == .pair ? .pairingRefused : .sessionRefused
    }

    private func reply(to start: @escaping @Sendable (NWConnection) -> Void) async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            queue.async { [self] in
                if let failure { return continuation.resume(throwing: failure) }
                pending = continuation
                let deadline = DispatchWorkItem { [weak self] in self?.timedOut() }
                self.deadline = deadline
                queue.asyncAfter(deadline: .now() + timeout, execute: deadline)
                start(connection)
            }
        }
    }

    private func receive() {
        connection.receiveMessage { data, context, _, error in
            let metadata = context?.protocolMetadata(definition: NWProtocolWebSocket.definition) as? NWProtocolWebSocket.Metadata
            if error == nil, let data, metadata?.opcode == .binary {
                self.finish(.success(data))
            } else {
                self.fail(self.refused)
            }
        }
    }

    private func stateChanged(to state: NWConnection.State, pinFailed: Bool) {
        if pinFailed { return fail(.identityMismatch) }
        switch state {
        case .ready:
            isOpen = true
            finish(.success(Data()))
        case .waiting(.posix(.ECONNREFUSED)), .failed:
            fail(isOpen ? refused : .unreachable)
        case .cancelled:
            fail(refused)
        default:
            // Other waits may end by themselves, for example when the user
            // answers the local network prompt. The deadline bounds them.
            break
        }
    }

    private func timedOut() {
        if isOpen {
            fail(.timedOut)
        } else if connection.currentPath?.unsatisfiedReason == .localNetworkDenied {
            fail(.localNetworkDenied)
        } else {
            fail(.unreachable)
        }
    }

    private func finish(_ result: Result<Data, any Error>) {
        deadline?.cancel()
        deadline = nil
        pending?.resume(with: result)
        pending = nil
    }

    /// Keeps the first failure, since canceling causes more of them.
    private func fail(_ error: MacClientError) {
        if failure == nil {
            failure = error
            connection.cancel()
        }
        finish(.failure(failure ?? error))
    }

    /// Written and read only on the connection's queue.
    private final class PinCheck: @unchecked Sendable {
        var hasFailed = false
    }
}
