import XCTest
import BoAFoundation
@testable import BofAMobile

/// Deep links must never move money by themselves (duplicate savings-goal transfers incident).
final class DeepLinkRouterTests: XCTestCase {

    private let link = URL(string: "bofa://transfer?from=104000123455&to=104000123463"
        + "&amount=25.00&memo=Savings%20goal&autoSubmit=true")!
    private let router = DeepLinkRouter.shared
    private let tabs = UITabBarController()
    private var savedLatency: TimeInterval = 0

    override func setUp() {
        super.setUp()
        savedLatency = MockURLProtocol.latency
        MockURLProtocol.latency = 0
        MockBackend.shared.reset()
        tabs.viewControllers = [UIViewController(), UIViewController(), UIViewController()]
    }

    override func tearDown() {
        router.tabBarController = nil
        SessionManager.shared.signOut()
        MockBackend.shared.reset()
        MockURLProtocol.latency = savedLatency
        super.tearDown()
    }

    func testTransferLinkOpenedTwiceWhileSignedInPostsNoTransfer() {
        signIn()
        router.tabBarController = tabs

        router.handle(link)
        router.handle(link)

        XCTAssertEqual(tabs.selectedIndex, 1)
        XCTAssertEqual(checkingLedgerAfterSettling(), Money(string: "4812.33"))
    }

    func testTransferLinkReceivedBeforeSignInPostsNoTransferAfterSignIn() {
        router.handle(link)

        signIn()
        router.tabBarController = tabs
        router.flushPending()

        XCTAssertEqual(tabs.selectedIndex, 1)
        XCTAssertEqual(checkingLedgerAfterSettling(), Money(string: "4812.33"))
    }

    private func signIn() {
        let signedIn = expectation(description: "signed in")
        SessionManager.shared.signIn(onlineId: "dana.whitfield", passcode: "Welcome1!") { _ in signedIn.fulfill() }
        wait(for: [signedIn], timeout: 5)
        XCTAssertTrue(SessionManager.shared.isSignedIn)
    }

    /// Gives any request started by the link time to post, then reads the ledger back.
    private func checkingLedgerAfterSettling() -> Money? {
        let settled = expectation(description: "settled")
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { settled.fulfill() }
        wait(for: [settled], timeout: 5)

        var ledger: Money?
        let loaded = expectation(description: "account loaded")
        AccountService().account("104000123455") { result in
            ledger = try? result.get().ledgerBalance
            loaded.fulfill()
        }
        wait(for: [loaded], timeout: 5)
        return ledger
    }
}
