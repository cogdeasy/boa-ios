import XCTest
@testable import BofAMobile

final class EndpointTests: XCTestCase {

    func testTransactionsRequestUsesContractPathAndPaging() {
        let client = APIClient(environment: .local)
        let request = client.makeRequest(for: .transactions(accountNumber: "104000123455", page: 0, size: 50))

        XCTAssertEqual(request?.url?.path, "/api/v1/accounts/104000123455/transactions")
        XCTAssertEqual(request?.url?.query, "page=0&size=50")
    }

    func testPaymentsRequestsGoToPaymentsHub() {
        let client = APIClient(environment: .local)
        let request = client.makeRequest(for: .payees(cif: "100000001"))

        XCTAssertEqual(request?.url?.port, 8081)
        XCTAssertEqual(request?.url?.path, "/api/v1/payments/payees")
    }

    func testSendMoneyPhoneAcceptsLeadingCountryCode() {
        XCTAssertEqual(P2PRecipient.normalizedUSPhone("+1 (201) 555-0142"), "2015550142")
        XCTAssertEqual(P2PRecipient.normalizedUSPhone("1-201-555-0142"), "2015550142")
        XCTAssertEqual(P2PRecipient.normalizedUSPhone("(201) 555-0142"), "2015550142")
    }

    func testSendMoneyPhoneRejectsOtherLengthsAndCountryCodes() {
        XCTAssertNil(P2PRecipient.normalizedUSPhone("555-0142"))
        XCTAssertNil(P2PRecipient.normalizedUSPhone("+44 20 7946 0958"))
        XCTAssertNil(P2PRecipient.normalizedUSPhone("2-201-555-0142"))
        XCTAssertNil(P2PRecipient.normalizedUSPhone("+1 (201) 555-01421"))
        XCTAssertNil(P2PRecipient.normalizedUSPhone(""))
    }

    func testSendMoneyPhoneRejectsNonASCIIDigits() {
        XCTAssertNil(P2PRecipient.normalizedUSPhone("+1 (201) 555-014\u{0662}"))
        XCTAssertNil(P2PRecipient.normalizedUSPhone("(201) 555-014\u{0662}"))
    }
}
