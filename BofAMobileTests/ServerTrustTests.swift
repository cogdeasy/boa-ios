import XCTest
import Security
@testable import BofAMobile

/// Regression tests for CWE-295: the app must not accept an untrusted server certificate
/// and must not switch App Transport Security off.
final class ServerTrustTests: XCTestCase {

    func testSelfSignedServerCertificateIsNotAccepted() throws {
        let trust = try makeSelfSignedTrust(host: "api.bofa.com")
        XCTAssertFalse(SecTrustEvaluateWithError(trust, nil), "fixture certificate must be untrusted")

        let challenge = URLAuthenticationChallenge(protectionSpace: ServerTrustSpace(host: "api.bofa.com", trust: trust),
                                                   proposedCredential: nil,
                                                   previousFailureCount: 0,
                                                   failureResponse: nil,
                                                   error: nil,
                                                   sender: ChallengeSender())
        let client = APIClient(environment: .production)

        var disposition: URLSession.AuthChallengeDisposition?
        var credential: URLCredential?
        client.urlSession(client.session, didReceive: challenge) { disposition = $0; credential = $1 }

        XCTAssertEqual(disposition, .performDefaultHandling)
        XCTAssertNil(credential, "an unevaluated server trust must never be returned as a credential")
    }

    func testAppTransportSecurityIsNotDisabled() {
        let ats = Bundle(for: APIClient.self).infoDictionary?["NSAppTransportSecurity"] as? [String: Any] ?? [:]

        XCTAssertNotEqual(ats["NSAllowsArbitraryLoads"] as? Bool, true)
        XCTAssertNil(ats["NSExceptionDomains"])
    }

    func testRemoteEnvironmentsUseHTTPS() {
        for environment in [AppEnvironment.uat, AppEnvironment.production] {
            XCTAssertEqual(environment.coreBankingBaseURL.scheme, "https")
            XCTAssertEqual(environment.paymentsBaseURL.scheme, "https")
            XCTAssertEqual(environment.statementsBaseURL.scheme, "https")
        }
    }

    // MARK: - Fixtures

    private func makeSelfSignedTrust(host: String) throws -> SecTrust {
        let der = try XCTUnwrap(Data(base64Encoded: Self.selfSignedCertificate))
        let certificate = try XCTUnwrap(SecCertificateCreateWithData(nil, der as CFData))
        var trust: SecTrust?
        let status = SecTrustCreateWithCertificates(certificate, SecPolicyCreateSSL(true, host as CFString), &trust)
        XCTAssertEqual(status, errSecSuccess)
        return try XCTUnwrap(trust)
    }

    /// Self-signed certificate for CN=api.bofa.com, as an intercepting proxy would present.
    private static let selfSignedCertificate = [
        "MIIDYjCCAkqgAwIBAgIUX3fbFNoKCZM9I3/az0NUiuOuKVMwDQYJKoZIhvcNAQELBQAwNDEVMBMGA1UEAwwMYXBpLmJvZmEuY29t",
        "MRswGQYDVQQKDBJJbnRlcmNlcHRpbmcgUHJveHkwHhcNMjYxMjIxMjEzNDU1WhcNMzYxMjE4MjEzNDU1WjA0MRUwEwYDVQQDDAxh",
        "cGkuYm9mYS5jb20xGzAZBgNVBAoMEkludGVyY2VwdGluZyBQcm94eTCCASIwDQYJKoZIhvcNAQEBBQADggEPADCCAQoCggEBAPWA",
        "knTdi/cbz5TjjPgpKPf5ha785KKPTovdJ/Gq1sII5J3paVny/3718PPNKN+6jWZJPygzH3g+2Fe6q3SZUOrFtzrIWaKVMhkdeWIK",
        "vjsZyhoRpIPPFop4+0dvhhUUjLChIpRugoSN+s20+2qI6u6ITZCQok0bl6/QbyZKEpUFx6Jl0LguwGh4BNsxSSq4Zhh0/pCg0QzE",
        "qlum7rqr3vyP4MIgrKNtdU1wTR74Nl3MQi9WBRs0TceZKRqwTYxr+BqQ3OftP0gbFgYKYRP6nxi/NWo+/ltUQGqu7PAvJDAZLHQa",
        "w4alzgShHus3n+uoMymKPbgJoXEJhu4eupld78MCAwEAAaNsMGowHQYDVR0OBBYEFPQy2DldulQALGT/bs+WVN7nQwavMB8GA1Ud",
        "IwQYMBaAFPQy2DldulQALGT/bs+WVN7nQwavMA8GA1UdEwEB/wQFMAMBAf8wFwYDVR0RBBAwDoIMYXBpLmJvZmEuY29tMA0GCSqG",
        "SIb3DQEBCwUAA4IBAQA6CFj/Ihgo8Bo/lb3htvqXUrm2jA9sp+XJh5vhvB9H5qlMpm5OhBBKhQq0Zlqsemk6dPP84BveFUI3n0xi",
        "rkE/0pfdJhwy7fF7Y8nkQFwVEDHmv7sjltAbvbJMERYNHyXSVmjElO8QGU8/1OJ6MsCE7iw4+l8lpWFospTiwQhd9tA4iHODMOg/",
        "3CnfdqFz0LSr2Kz/eu8us+M9mft/Hyuhrrnp2TQWThQM/+ImasAhH9QYA9v/xeDUDx0uUzKl99ZcVXQeDkjg59fzntkUaQc4w91W",
        "vHyMwt8i4mKW8RUoIJ66YvLESsd0Hhjcv6yDfIZbFMVhGW8NWUGWEWuHXqp9"
    ].joined()
}

private final class ServerTrustSpace: URLProtectionSpace {

    private var trust: SecTrust?

    convenience init(host: String, trust: SecTrust) {
        self.init(host: host, port: 443, protocol: NSURLProtectionSpaceHTTPS, realm: nil,
                  authenticationMethod: NSURLAuthenticationMethodServerTrust)
        self.trust = trust
    }

    override var serverTrust: SecTrust? { trust }
}

private final class ChallengeSender: NSObject, URLAuthenticationChallengeSender {
    func use(_ credential: URLCredential, for challenge: URLAuthenticationChallenge) {}
    func continueWithoutCredential(for challenge: URLAuthenticationChallenge) {}
    func cancel(_ challenge: URLAuthenticationChallenge) {}
}
