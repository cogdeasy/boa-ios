import XCTest
import UIKit
import BoAFoundation
@testable import BofAMobile

/// Drives the shared router against the in-process mock backend and checks that
/// opening a `bofa://transfer` link moves no money. Uses only API that predates the
/// fix, so it also runs (and fails) against the vulnerable router.
final class DeepLinkTransferRegressionTests: XCTestCase {

    private let checking = "104000123455"
    private let savings = "104000123463"
    private let link = URL(string:
        "bofa://transfer?from=104000123455&to=104000123463&amount=25.00&memo=Goal&autoSubmit=true")!

    private var tabs: UITabBarController!
    private var savedLatency: TimeInterval = 0

    override func setUpWithError() throws {
        try super.setUpWithError()
        try XCTSkipUnless(AppEnvironment.current.usesMockBackend, "Needs the BofAMobile-Mock scheme")
        savedLatency = MockURLProtocol.latency
        MockURLProtocol.latency = 0
        SessionManager.shared.signOut()
        tabs = UITabBarController()
        tabs.viewControllers = (0..<4).map { _ in UIViewController() }
    }

    override func tearDown() {
        if AppEnvironment.current.usesMockBackend {
            SessionManager.shared.signOut()
            MockURLProtocol.latency = savedLatency
        }
        DeepLinkRouter.shared.tabBarController = nil
        tabs = nil
        super.tearDown()
    }

    func testAutoSubmitLinkOpenedWhileSignedInSendsNoTransfer() throws {
        try signInAndLoadAccounts()
        DeepLinkRouter.shared.tabBarController = tabs
        let before = try checkingBalance()

        DeepLinkRouter.shared.handle(link)
        waitForNetwork()

        XCTAssertEqual(try checkingBalance(), before)
    }

    func testAutoSubmitLinkOpenedWhileSignedOutSendsNoTransferAfterSignIn() throws {
        let before = try checkingBalance()
        DeepLinkRouter.shared.handle(link)

        try signInAndLoadAccounts()
        DeepLinkRouter.shared.tabBarController = tabs
        DeepLinkRouter.shared.flushPending()
        waitForNetwork()

        XCTAssertEqual(try checkingBalance(), before)
    }

    func testLinkOpenedBeforeSignOutSendsNoTransferAfterNextSignIn() throws {
        let before = try checkingBalance()
        DeepLinkRouter.shared.handle(link)
        SessionManager.shared.signOut()

        try signInAndLoadAccounts()
        DeepLinkRouter.shared.tabBarController = tabs
        DeepLinkRouter.shared.flushPending()
        waitForNetwork()

        XCTAssertEqual(try checkingBalance(), before)
    }

    // MARK: - Helpers

    private func signInAndLoadAccounts() throws {
        let signedIn = expectation(description: "signed in")
        SessionManager.shared.signIn(onlineId: "dana.whitfield", passcode: "Welcome1!") { _ in
            signedIn.fulfill()
        }
        wait(for: [signedIn], timeout: 5)
        XCTAssertTrue(SessionManager.shared.isSignedIn)

        let loaded = expectation(description: "accounts loaded")
        AccountsStore.shared.refresh { _ in loaded.fulfill() }
        wait(for: [loaded], timeout: 5)
        XCTAssertNotNil(AccountsStore.shared.account(number: checking))
    }

    /// Gives a transfer request sent by the router time to reach the mock backend.
    private func waitForNetwork() {
        let done = expectation(description: "network settled")
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { done.fulfill() }
        wait(for: [done], timeout: 5)
    }

    private func checkingBalance() throws -> String {
        let token = Data("dana.whitfield:Welcome1!".utf8).base64EncodedString()
        let url = AppEnvironment.mock.coreBankingBaseURL.appendingPathComponent("accounts/\(checking)")
        let reply = MockBackend.shared.handle(method: "GET", url: url,
                                              headers: ["Authorization": "Basic \(token)"], body: nil)
        XCTAssertEqual(reply.status, 200)
        return try JSONDecoder().decode(Account.self, from: reply.body).availableBalance.apiString
    }
}
