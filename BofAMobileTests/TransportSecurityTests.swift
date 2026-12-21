import XCTest
@testable import BofAMobile

final class TransportSecurityTests: XCTestCase {

    private var transportSecurity: [String: Any] {
        let info = Bundle(for: APIClient.self).infoDictionary
        return (info?["NSAppTransportSecurity"] as? [String: Any]) ?? [:]
    }

    func testAppTransportSecurityIsNotDisabled() {
        let ats = transportSecurity

        XCTAssertNotEqual(ats["NSAllowsArbitraryLoads"] as? Bool, true)
        XCTAssertNotEqual(ats["NSAllowsArbitraryLoadsInWebContent"] as? Bool, true)
        XCTAssertNotEqual(ats["NSAllowsArbitraryLoadsForMedia"] as? Bool, true)
    }

    func testNoHostIsExemptFromAppTransportSecurity() {
        XCTAssertNil(transportSecurity["NSExceptionDomains"])
    }

    func testAPIClientLeavesServerTrustEvaluationToTheSystem() {
        let sessionChallenge = #selector(URLSessionDelegate.urlSession(_:didReceive:completionHandler:))
        let taskChallenge = #selector(URLSessionTaskDelegate.urlSession(_:task:didReceive:completionHandler:))

        for environment in [AppEnvironment.local, .uat, .production] {
            let client = APIClient(environment: environment)
            guard let delegate = client.session.delegate else { continue }

            XCTAssertFalse(delegate.responds(to: sessionChallenge), "\(environment.name) overrides server trust")
            XCTAssertFalse(delegate.responds(to: taskChallenge), "\(environment.name) overrides server trust")
        }
    }
}
