// The code from the comment in testDnsOverride, with the two dates changed,
// plus the lines that write the two PEM files.
import X509
#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif
import Foundation
import SwiftASN1

let privateKey = P384.Signing.PrivateKey()
let name = try DistinguishedName {
    OrganizationName("Self Signed")
    CommonName("localhost")
}
let certificate = try Certificate(
    version: .v3,
    serialNumber: .init(),
    publicKey: .init(privateKey.publicKey),
    notValidBefore: Date(timeIntervalSince1970: 1_546_300_800),  // 2019-01-01T00:00:00Z
    notValidAfter: Date(timeIntervalSince1970: 4_102_444_800),  // 2100-01-01T00:00:00Z
    issuer: name,
    subject: name,
    signatureAlgorithm: .ecdsaWithSHA384,
    extensions: try .init {
        SubjectAlternativeNames([.dnsName("example.com")])
        try ExtendedKeyUsage([.serverAuth])
    },
    issuerPrivateKey: .init(privateKey)
)

let certPEM = try certificate.serializeAsPEM().pemString
let keyPEM = privateKey.pemRepresentation
try (certPEM + "\n").write(toFile: "example.com.cert.pem", atomically: true, encoding: .utf8)
try (keyPEM + "\n").write(toFile: "example.com.private-key.pem", atomically: true, encoding: .utf8)
print(certPEM)
