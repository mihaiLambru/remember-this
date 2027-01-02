import CryptoKit
import Foundation
import Security

enum CertificatePin {
    /// What a certificate puts before a 2048-bit RSA key with a 3-byte exponent,
    /// the only kind of key a Mac receiver creates.
    private static let rsa2048Header = Data([
        0x30, 0x82, 0x01, 0x22, 0x30, 0x0d, 0x06, 0x09, 0x2a, 0x86, 0x48, 0x86,
        0xf7, 0x0d, 0x01, 0x01, 0x01, 0x05, 0x00, 0x03, 0x82, 0x01, 0x0f, 0x00
    ])
    private static let rsa2048KeySize = 270

    /// SHA-256 of the certificate's SubjectPublicKeyInfo, or nil for other keys.
    static func spkiSHA256(of certificate: SecCertificate) -> Data? {
        guard let key = SecCertificateCopyKey(certificate),
              let bytes = SecKeyCopyExternalRepresentation(key, nil) as Data?,
              bytes.count == rsa2048KeySize
        else { return nil }
        return Data(SHA256.hash(data: rsa2048Header + bytes))
    }
}
