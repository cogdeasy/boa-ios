import XCTest
import UIKit
import BoAFoundation
@testable import BofAMobile

/// A bofa://transfer link must never move money on its own: it may only pre-fill the
/// Transfer form, and the customer confirms in the app.
final class DeepLinkRouterTests: XCTestCase {

    private let base = URL(string: "http://mock.bofa.local:8080/api/v1")!
    private let checking = "104000123455"
    private let savings = "104000123463"
    private let reminder = URL(string:
        "bofa://transfer?from=104000123455&to=104000123463&amount=25.00&memo=Savings%20goal&autoSubmit=true")!
    private var tabs: UITabBarController!

    override func setUp() {
        super.setUp()
        MockURLProtocol.latency = 0
        MockBackend.shared.reset()
        TransferPrefillStore.shared.pending = nil
        if SessionManager.shared.isSignedIn { SessionManager.shared.signOut() }
        tabs = UITabBarController()
        tabs.viewControllers = (0..<4).map { _ in UIViewController() }
    }

    override func tearDown() {
        DeepLinkRouter.shared.tabBarController = nil
        if SessionManager.shared.isSignedIn { SessionManager.shared.signOut() }
        MockBackend.shared.reset()
        super.tearDown()
    }

    private func signIn() {
        let done = expectation(description: "signed in")
        SessionManager.shared.signIn(onlineId: "dana.whitfield", passcode: "Welcome1!") { _ in done.fulfill() }
        wait(for: [done], timeout: 5)
        XCTAssertTrue(SessionManager.shared.isSignedIn)
        DeepLinkRouter.shared.tabBarController = tabs
    }

    private func availableBalance(_ account: String) throws -> String {
        let headers = ["Authorization": "Basic " + Data("dana.whitfield:Welcome1!".utf8).base64EncodedString()]
        let reply = MockBackend.shared.handle(method: "GET", url: base.appendingPathComponent("accounts/\(account)"),
                                              headers: headers, body: nil)
        return try JSONDecoder().decode(Account.self, from: reply.body).availableBalance.apiString
    }

    /// Lets any request the router may have started reach the mock backend.
    private func drainNetwork() {
        let settled = expectation(description: "network settled")
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { settled.fulfill() }
        wait(for: [settled], timeout: 5)
    }

    func testOpeningReminderLinkTwiceMovesNoMoney() throws {
        signIn()
        let before = try availableBalance(checking)

        DeepLinkRouter.shared.handle(reminder)
        DeepLinkRouter.shared.handle(reminder)
        drainNetwork()

        XCTAssertEqual(try availableBalance(checking), before)
        XCTAssertEqual(tabs.selectedIndex, 1)
    }

    func testLinkOpenedWhileSignedOutMovesNoMoneyAfterSignIn() throws {
        let before = try availableBalance(checking)

        DeepLinkRouter.shared.handle(reminder)
        signIn()
        DeepLinkRouter.shared.flushPending()
        drainNetwork()

        XCTAssertEqual(try availableBalance(checking), before)
        XCTAssertEqual(tabs.selectedIndex, 1)
    }

    func testTransferLinkPrefillsTheForm() {
        signIn()

        DeepLinkRouter.shared.handle(reminder)

        let prefill = TransferPrefillStore.shared.pending
        XCTAssertEqual(prefill?.fromAccount, checking)
        XCTAssertEqual(prefill?.toAccount, savings)
        XCTAssertEqual(prefill?.amount, Money(string: "25.00"))
        XCTAssertEqual(prefill?.memo, "Savings goal")
    }

    func testPendingLinkIsDroppedWhenSessionEnds() {
        signIn()
        DeepLinkRouter.shared.handle(reminder)

        SessionManager.shared.signOut()

        XCTAssertNil(TransferPrefillStore.shared.pending)
    }

    func testMalformedTransferLinksAreIgnored() {
        let valid = ["from": checking, "to": savings, "amount": "25.00"]
        XCTAssertNotNil(TransferPrefill(parameters: valid))
        for (key, value) in [("from", "12345"), ("to", checking), ("amount", "-25.00"), ("amount", "abc"),
                             ("memo", String(repeating: "x", count: 141))] {
            var parameters = valid
            parameters[key] = value
            XCTAssertNil(TransferPrefill(parameters: parameters), "\(key)=\(value)")
        }
    }

    func testPrefillFillsFormWithoutSubmitting() throws {
        signIn()
        let loaded = expectation(description: "accounts loaded")
        AccountsStore.shared.refresh { _ in loaded.fulfill() }
        wait(for: [loaded], timeout: 5)
        let before = try availableBalance(checking)
        let model = TransferViewModel()

        DeepLinkRouter.shared.handle(reminder)
        drainNetwork()

        XCTAssertEqual(model.fromAccount, checking)
        XCTAssertEqual(model.toAccount, savings)
        XCTAssertEqual(model.amountText, "25.00")
        XCTAssertEqual(model.memo, "Savings goal")
        XCTAssertFalse(model.isSubmitting)
        XCTAssertNil(model.result)
        XCTAssertNil(TransferPrefillStore.shared.pending)
        XCTAssertEqual(try availableBalance(checking), before)
    }

    func testPrefillForAnotherCustomersAccountIsIgnored() {
        signIn()
        let loaded = expectation(description: "accounts loaded")
        AccountsStore.shared.refresh { _ in loaded.fulfill() }
        wait(for: [loaded], timeout: 5)
        let model = TransferViewModel()

        DeepLinkRouter.shared.handle(URL(string: "bofa://transfer?from=104000123455&to=211000048218&amount=25.00")!)
        drainNetwork()

        XCTAssertEqual(model.toAccount, savings)
        XCTAssertEqual(model.amountText, "")
    }

    func testReopeningLinkAfterLostResponseDoesNotPostTwice() throws {
        signIn()
        let loaded = expectation(description: "accounts loaded")
        AccountsStore.shared.refresh { _ in loaded.fulfill() }
        wait(for: [loaded], timeout: 5)
        let model = TransferViewModel()
        DeepLinkRouter.shared.handle(reminder)
        drainNetwork()
        model.submit()
        drainNetwork()
        let afterFirst = try availableBalance(checking)
        // The transfer posted, but the app never saw the response.
        model.result = nil
        model.errorMessage = "The request timed out"

        DeepLinkRouter.shared.handle(reminder)
        drainNetwork()
        model.submit()
        drainNetwork()

        XCTAssertEqual(try availableBalance(checking), afterFirst)
        XCTAssertNil(model.result)
    }

    func testPrefillLoadsAccountsWhenTransferOpensFirst() {
        signIn()
        XCTAssertTrue(AccountsStore.shared.accounts.isEmpty)
        DeepLinkRouter.shared.handle(reminder)
        let model = TransferViewModel()
        drainNetwork()

        XCTAssertEqual(model.fromAccount, checking)
        XCTAssertEqual(model.toAccount, savings)
        XCTAssertEqual(model.amountText, "25.00")
        XCTAssertNil(model.result)
    }
}
