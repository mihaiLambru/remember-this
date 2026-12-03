import CryptoKit
import Foundation
import Security

/// A per-Mac TLS identity. The PKCS#12 container is Keychain-protected; the
/// generated certificate is self-signed and trusted by mobile clients only via
/// the QR-bound public-key pin.
final class LocalTLSIdentity: @unchecked Sendable {
    static let shared = LocalTLSIdentity()
    let identity: SecIdentity
    let spkiSHA256: Data

    private static let service = "com.rememberthis.app.transport.v2.rsa"

    private init() {
        let bundle = Self.loadOrCreateBundle()
        identity = Self.importIdentity(bundle)
        var certificate: SecCertificate?
        precondition(SecIdentityCopyCertificate(identity, &certificate) == errSecSuccess)
        let certificateData = SecCertificateCopyData(certificate!) as Data
        // Pin the SubjectPublicKeyInfo, not the whole certificate.  The latter
        // changes on every certificate re-issue even if the receiver key stays
        // the same, and is not the value described by the protocol.
        spkiSHA256 = Data(SHA256.hash(data: Self.subjectPublicKeyInfo(for: certificateData)))
    }

    private static func loadOrCreateBundle() -> Data {
        if let stored = read(account: "pkcs12") { return stored }
        let directory = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("remember-this-tls-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        try! FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let key = directory.appendingPathComponent("key.pem")
        let certificate = directory.appendingPathComponent("certificate.pem")
        let bundle = directory.appendingPathComponent("identity.p12")
        let password = UUID().uuidString
        run("req", "-x509", "-newkey", "rsa:2048", "-nodes", "-keyout", key.path, "-out", certificate.path, "-days", "3650", "-subj", "/CN=Remember This Local")
        run("pkcs12", "-export", "-inkey", key.path, "-in", certificate.path, "-out", bundle.path, "-passout", "pass:\(password)")
        let archive = try! Data(contentsOf: bundle)
        save(archive, account: "pkcs12")
        save(Data(password.utf8), account: "pkcs12-password")
        return archive
    }

    private static func importIdentity(_ bundle: Data) -> SecIdentity {
        let password = String(data: read(account: "pkcs12-password")!, encoding: .utf8)!
        var items: CFArray?
        precondition(SecPKCS12Import(bundle as CFData, [kSecImportExportPassphrase as String: password] as CFDictionary, &items) == errSecSuccess)
        return ((items! as NSArray)[0] as! [String: Any])[kSecImportItemIdentity as String] as! SecIdentity
    }

    private static func run(_ arguments: String...) {
        let process = Process(); process.executableURL = URL(fileURLWithPath: "/usr/bin/openssl"); process.arguments = arguments
        try! process.run(); process.waitUntilExit(); precondition(process.terminationStatus == 0)
    }

    private static func subjectPublicKeyInfo(for certificate: Data) -> Data {
        let file = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("remember-this-cert-\(UUID().uuidString).der")
        defer { try? FileManager.default.removeItem(at: file) }
        try! certificate.write(to: file, options: [.atomic])

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/openssl")
        process.arguments = ["x509", "-inform", "DER", "-in", file.path, "-pubkey", "-noout"]
        let output = Pipe()
        process.standardOutput = output
        try! process.run()
        process.waitUntilExit()
        precondition(process.terminationStatus == 0)
        let pem = String(data: output.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)!
        let body = pem
            .split(whereSeparator: \.isNewline)
            .filter { !$0.hasPrefix("-----") }
            .joined()
        guard let der = Data(base64Encoded: body) else { preconditionFailure("Unable to read TLS certificate SPKI") }
        return der
    }
    private static func read(account: String) -> Data? { var item: CFTypeRef?; let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account, kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]; guard SecItemCopyMatching(q as CFDictionary, &item) == errSecSuccess else { return nil }; return item as? Data }
    private static func save(_ value: Data, account: String) { let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account, kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly, kSecValueData as String: value]; precondition(SecItemAdd(q as CFDictionary, nil) == errSecSuccess) }
}
