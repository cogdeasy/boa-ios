import XCTest
@testable import BofAMobile

/// The in-process mock backend must exist in the Mock configuration only, and its
/// sign-ins must not be ones a real environment accepts.
final class MockIsolationTests: XCTestCase {

    #if MOCK_API

    func testMockSignInsAreMockOnly() {
        let usernames = MockBackend(seed: false).seedUsernames
        XCTAssertFalse(usernames.isEmpty)
        for username in usernames {
            XCTAssertTrue(username.hasPrefix("mock."), "\(username) is not a mock-only sign-in")
        }
    }

    func testMockEnvironmentUsesMockBackend() {
        XCTAssertTrue(AppEnvironment.current.usesMockBackend)
    }

    #else

    func testMockBackendIsNotCompiledIn() {
        XCTAssertNil(NSClassFromString("BofAMobile.MockURLProtocol"))
        XCTAssertFalse(AppEnvironment.current.usesMockBackend)
    }

    #endif
}
