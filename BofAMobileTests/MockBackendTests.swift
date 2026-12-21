import XCTest
import BoAFoundation
@testable import BofAMobile

final class MockBackendTests: XCTestCase {

    private let base = URL(string: "http://mock.bofa.local:8080/api/v1")!
    private var backend: MockBackend!

    override func setUp() {
        super.setUp()
        backend = MockBackend()
    }

    private func auth(_ user: String = "dana.whitfield", _ password: String = "Welcome1!") -> [String: String] {
        ["Authorization": "Basic " + Data("\(user):\(password)".utf8).base64EncodedString()]
    }

    func testRejectsBadPassword() {
        let reply = backend.handle(method: "GET", url: base.appendingPathComponent("customers/100000001"),
                                   headers: auth("dana.whitfield", "wrong"), body: nil)
        XCTAssertEqual(reply.status, 401)
    }

    func testCurrentCustomerResolvesSignedInCustomer() throws {
        let reply = backend.handle(method: "GET", url: base.appendingPathComponent("customers/me"),
                                   headers: auth(), body: nil)
        XCTAssertEqual(reply.status, 200)
        XCTAssertEqual(try JSONDecoder().decode(Customer.self, from: reply.body).cif, "100000001")
    }

    func testCurrentCustomerIsForbiddenForTeller() {
        let reply = backend.handle(method: "GET", url: base.appendingPathComponent("customers/me"),
                                   headers: auth("teller01", "Teller#2019"), body: nil)
        XCTAssertEqual(reply.status, 403)
    }

    func testCustomerCannotReadAnotherCustomersAccount() {
        let reply = backend.handle(method: "GET", url: base.appendingPathComponent("accounts/211000048218"),
                                   headers: auth(), body: nil)
        XCTAssertEqual(reply.status, 403)
    }

    func testTransferMovesFundsBetweenOwnAccounts() throws {
        let request = TransferRequest(fromAccount: "104000123455", toAccount: "104000123463",
                                      amount: Money(string: "250.00")!, memo: "Rainy day",
                                      idempotencyKey: UUID().uuidString)
        let reply = backend.handle(method: "POST", url: base.appendingPathComponent("transfers"),
                                   headers: auth(), body: try JSONEncoder().encode(request))
        XCTAssertEqual(reply.status, 201)

        let accountReply = backend.handle(method: "GET", url: base.appendingPathComponent("accounts/104000123455"),
                                          headers: auth(), body: nil)
        let account = try JSONDecoder().decode(Account.self, from: accountReply.body)
        XCTAssertEqual(account.availableBalance.apiString, "4462.33")
    }

    func testTransferOverAvailableBalanceIsNSF() throws {
        let request = TransferRequest(fromAccount: "104000123455", toAccount: "104000123463",
                                      amount: Money(string: "9000.00")!, memo: nil,
                                      idempotencyKey: UUID().uuidString)
        let reply = backend.handle(method: "POST", url: base.appendingPathComponent("transfers"),
                                   headers: auth(), body: try JSONEncoder().encode(request))
        XCTAssertEqual(reply.status, 422)
        let error = try JSONDecoder().decode(APIErrorBody.self, from: reply.body)
        XCTAssertEqual(error.code, "NSF")
    }

    // MARK: - Activity paging

    private func activityPage(_ page: Int, size: Int = 50) throws -> TransactionPage {
        var components = URLComponents(url: base.appendingPathComponent("accounts/104000123455/transactions"),
                                       resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "page", value: String(page)),
                                 URLQueryItem(name: "size", value: String(size))]
        let reply = backend.handle(method: "GET", url: components.url!, headers: auth(), body: nil)
        XCTAssertEqual(reply.status, 200)
        return try JSONDecoder().decode(TransactionPage.self, from: reply.body)
    }

    func testActivityBeyondFirstPageIsReachable() throws {
        var feed = TransactionFeed()
        feed.apply(try activityPage(0))
        XCTAssertEqual(feed.items.count, 50)
        XCTAssertGreaterThan(feed.total, 50)
        XCTAssertEqual(feed.nextPage, 1)

        var requests = 1
        while let next = feed.nextPage, requests < 10 {
            feed.apply(try activityPage(next))
            requests += 1
        }

        XCTAssertNil(feed.nextPage)
        XCTAssertEqual(feed.items.count, feed.total)
        XCTAssertEqual(Set(feed.items.map { $0.id }).count, feed.total)
    }

    func testRefreshReplacesLoadedActivity() throws {
        var feed = TransactionFeed()
        feed.apply(try activityPage(0))
        feed.apply(try activityPage(1))
        feed.apply(try activityPage(0))
        XCTAssertEqual(feed.items.count, 50)
        XCTAssertEqual(feed.nextPage, 1)
    }

    func testShortHistoryHasNoNextPage() {
        var feed = TransactionFeed()
        feed.apply(TransactionPage(content: [], page: 0, size: 50, total: 0))
        XCTAssertNil(feed.nextPage)
        XCTAssertFalse(TransactionPage(content: [], page: 0, size: 50, total: 50).hasMore)
        XCTAssertTrue(TransactionPage(content: [], page: 0, size: 50, total: 51).hasMore)
    }
}
