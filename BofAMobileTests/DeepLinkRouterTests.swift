import XCTest
import UIKit
import BoAFoundation
@testable import BofAMobile

final class DeepLinkRouterTests: XCTestCase {

    private let checking = "104000123455"
    private let savings = "104000123463"
    private let otherCustomer = "211000048218"

    private var signedIn = true
    private var accounts: [Account] = []
    private var notifications: NotificationCenter!
    private var tabs: UITabBarController!
    private var router: DeepLinkRouter!

    override func setUp() {
        super.setUp()
        signedIn = true
        accounts = [account(checking, "DDA-CHK"), account(savings, "DDA-SAV")]
        notifications = NotificationCenter()
        tabs = UITabBarController()
        tabs.viewControllers = (0..<4).map { _ in UIViewController() }
        router = DeepLinkRouter(isSignedIn: { [unowned self] in self.signedIn },
                                ownedAccounts: { [unowned self] in self.accounts },
                                notificationCenter: notifications)
        router.tabBarController = tabs
    }

    private func account(_ number: String, _ productCode: String) -> Account {
        Account(accountNumber: number, maskedNumber: AccountNumbers.mask(number), cif: "100000001",
                productCode: productCode, nickname: nil, status: "OPEN",
                ledgerBalance: Money(string: "5000.00")!, availableBalance: Money(string: "5000.00")!,
                holdAmount: nil, openedOn: nil)
    }

    private func transferLink(from: String, to: String, amount: String = "25.00",
                              autoSubmit: Bool = true) -> URL {
        URL(string: "bofa://transfer?from=\(from)&to=\(to)&amount=\(amount)&memo=Goal"
            + (autoSubmit ? "&autoSubmit=true" : ""))!
    }

    func testAutoSubmitTransferLinkOnlyFillsInTheForm() {
        router.handle(transferLink(from: checking, to: savings))

        XCTAssertEqual(tabs.selectedIndex, 1)
        XCTAssertEqual(router.transferPrefill,
                       TransferPrefill(fromAccount: checking, toAccount: savings,
                                       amount: Money(string: "25.00")!, memo: "Goal"))
    }

    func testTransferLinkWithSourceAccountOfAnotherCustomerIsNotFilledIn() {
        router.handle(transferLink(from: otherCustomer, to: savings))

        XCTAssertNil(router.transferPrefill)
    }

    func testTransferLinkWithDestinationOutsideOwnAccountsIsNotFilledIn() {
        router.handle(transferLink(from: checking, to: otherCustomer))

        XCTAssertNil(router.transferPrefill)
    }

    func testTransferLinkIsNotFilledInBeforeAccountsAreLoaded() {
        accounts = []

        router.handle(transferLink(from: checking, to: savings))

        XCTAssertNil(router.transferPrefill)
    }

    func testTransferLinkWithInvalidAmountIsNotFilledIn() {
        for amount in ["-25.00", "0", "abc", ""] {
            router.handle(transferLink(from: checking, to: savings, amount: amount))
            XCTAssertNil(router.transferPrefill, "amount \(amount)")
        }
    }

    func testTransferLinkOpenedWhileSignedOutIsNotReplayedAfterSignIn() {
        signedIn = false
        router.handle(transferLink(from: checking, to: savings))

        signedIn = true
        router.flushPending()

        XCTAssertNil(router.transferPrefill)
        XCTAssertEqual(tabs.selectedIndex, 0)
    }

    func testAccountsLinkOpenedWhileSignedOutIsReplayedAfterSignIn() {
        tabs.selectedIndex = 3
        signedIn = false
        router.handle(URL(string: "bofa://accounts")!)

        signedIn = true
        router.flushPending()

        XCTAssertEqual(tabs.selectedIndex, 0)
    }

    func testPendingLinkIsDroppedOnSignOut() {
        tabs.selectedIndex = 3
        signedIn = false
        router.handle(URL(string: "bofa://accounts")!)

        notifications.post(name: .sessionDidEnd, object: nil)
        signedIn = true
        router.flushPending()

        XCTAssertEqual(tabs.selectedIndex, 3)
    }

    func testTransferPrefillIsDroppedOnSignOut() {
        router.handle(transferLink(from: checking, to: savings))

        notifications.post(name: .sessionDidEnd, object: nil)

        XCTAssertNil(router.transferPrefill)
    }

    func testLinkWithAnotherSchemeIsIgnored() {
        router.handle(URL(string: "https://transfer?from=\(checking)&to=\(savings)&amount=25.00")!)

        XCTAssertNil(router.transferPrefill)
        XCTAssertEqual(tabs.selectedIndex, 0)
    }
}
