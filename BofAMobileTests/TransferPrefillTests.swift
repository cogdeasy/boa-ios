import XCTest
import Combine
import BoAFoundation
@testable import BofAMobile

final class TransferPrefillTests: XCTestCase {

    private let savingsGoal = TransferPrefill(fromAccount: "104000123455", toAccount: "104000123463",
                                              amount: Money(string: "25.00"), memo: "Savings goal")
    private var subject: CurrentValueSubject<TransferPrefill?, Never>!
    private var savedLatency: TimeInterval = 0

    override func setUp() {
        super.setUp()
        savedLatency = MockURLProtocol.latency
        MockURLProtocol.latency = 0
        MockBackend.shared.reset()
        subject = CurrentValueSubject(nil)
        let signedIn = expectation(description: "signed in")
        SessionManager.shared.signIn(onlineId: "dana.whitfield", passcode: "Welcome1!") { _ in signedIn.fulfill() }
        wait(for: [signedIn], timeout: 5)
    }

    override func tearDown() {
        DeepLinkRouter.shared.tabBarController = nil
        DeepLinkRouter.shared.transferPrefill.send(nil)
        SessionManager.shared.signOut()
        MockBackend.shared.reset()
        MockURLProtocol.latency = savedLatency
        super.tearDown()
    }

    func testTransferLinkPublishesPrefillFromQuery() {
        let tabs = UITabBarController()
        tabs.viewControllers = [UIViewController(), UIViewController()]
        DeepLinkRouter.shared.tabBarController = tabs

        DeepLinkRouter.shared.handle(URL(string: "bofa://transfer?from=104000123455&to=104000123463"
            + "&amount=25.00&memo=Savings%20goal&autoSubmit=true")!)

        XCTAssertEqual(DeepLinkRouter.shared.transferPrefill.value, savingsGoal)
    }

    func testPrefillFillsFormWithoutSubmitting() {
        loadAccounts()
        let model = TransferViewModel(prefill: subject)

        subject.send(savingsGoal)
        settle()

        XCTAssertEqual(model.fromAccount, "104000123455")
        XCTAssertEqual(model.toAccount, "104000123463")
        XCTAssertEqual(model.amountText, "25.00")
        XCTAssertEqual(model.memo, "Savings goal")
        XCTAssertTrue(model.canReview)
        XCTAssertFalse(model.showConfirm)
        XCTAssertFalse(model.isSubmitting)
        XCTAssertNil(model.result)
        XCTAssertNil(subject.value)
        XCTAssertEqual(checkingLedger(), Money(string: "4812.33"))
    }

    func testPrefillReceivedBeforeAccountsLoadLoadsThemAndFillsForm() {
        let model = TransferViewModel(prefill: subject)
        subject.send(savingsGoal)
        XCTAssertEqual(model.amountText, "")

        settle()

        XCTAssertEqual(model.amountText, "25.00")
        XCTAssertEqual(model.fromAccount, "104000123455")
        XCTAssertEqual(model.toAccount, "104000123463")
        XCTAssertEqual(model.memo, "Savings goal")
        XCTAssertTrue(model.canReview)
        XCTAssertNil(model.result)
    }

    func testPrefillIgnoresAccountsOfOtherCustomers() {
        loadAccounts()
        let model = TransferViewModel(prefill: subject)

        subject.send(TransferPrefill(fromAccount: "211000048218", toAccount: "211000048226",
                                     amount: Money(string: "-5.00"), memo: nil))
        settle()

        XCTAssertEqual(model.fromAccount, "104000123455")
        XCTAssertEqual(model.toAccount, "104000123463")
        XCTAssertEqual(model.amountText, "")
    }

    func testConfirmingPrefilledTransferPostsExactlyOne() {
        loadAccounts()
        let model = TransferViewModel(prefill: subject)
        subject.send(savingsGoal)
        settle()

        model.submit()
        settle()

        XCTAssertEqual(model.result?.status, "POSTED")
        XCTAssertEqual(checkingLedger(), Money(string: "4787.33"))
    }

    private func loadAccounts() {
        let loaded = expectation(description: "accounts loaded")
        AccountsStore.shared.refresh { _ in loaded.fulfill() }
        wait(for: [loaded], timeout: 5)
    }

    private func settle() {
        let settled = expectation(description: "settled")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { settled.fulfill() }
        wait(for: [settled], timeout: 5)
    }

    private func checkingLedger() -> Money? {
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
