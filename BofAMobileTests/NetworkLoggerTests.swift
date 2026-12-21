import XCTest
@testable import BofAMobile

final class NetworkLoggerTests: XCTestCase {

    private let passcode = "Welcome1!"

    private func signedInPaymentRequest() -> URLRequest {
        let client = APIClient(environment: .local)
        client.basicCredentials = ("dana.whitfield", passcode)
        var request = client.makeRequest(for: .payees(cif: "100000001"))!
        request.httpMethod = "POST"
        request.httpBody = Data("{\"passcode\":\"\(passcode)\",\"amount\":\"125.00\"}".utf8)
        return request
    }

    func testRequestLogRedactsAuthorizationHeader() {
        let request = signedInPaymentRequest()
        let authorization = request.value(forHTTPHeaderField: "Authorization")!
        let token = String(authorization.dropFirst("Basic ".count))

        let output = NetworkLogger.describe(request: request)

        XCTAssertFalse(output.contains(token))
        XCTAssertFalse(output.contains("Basic "))
        XCTAssertTrue(output.contains("Authorization: \(NetworkLogger.redacted)"))
    }

    func testRequestLogRedactsPaymentsClientSecret() {
        let output = NetworkLogger.describe(request: signedInPaymentRequest())

        XCTAssertFalse(output.contains(AppEnvironment.local.paymentsClientSecret))
        XCTAssertTrue(output.contains("X-BOA-Client-Secret: \(NetworkLogger.redacted)"))
    }

    func testRequestLogRedactsUnknownHeaders() {
        var request = signedInPaymentRequest()
        request.setValue("session=abc123", forHTTPHeaderField: "Cookie")

        let output = NetworkLogger.describe(request: request)

        XCTAssertFalse(output.contains("abc123"))
    }

    func testRequestLogOmitsBodyAndQuery() {
        var request = signedInPaymentRequest()
        request.url = URL(string: "http://localhost:8080/api/v1/customers?lastName=Whitfield")

        let output = NetworkLogger.describe(request: request)

        XCTAssertFalse(output.contains(passcode))
        XCTAssertFalse(output.contains("125.00"))
        XCTAssertFalse(output.contains("Whitfield"))
        XCTAssertTrue(output.contains("--> POST http://localhost:8080/api/v1/customers\n"))
        XCTAssertTrue(output.contains("body: \(request.httpBody!.count) bytes"))
    }

    func testRequestLogKeepsCorrelationIdForSupport() {
        let request = signedInPaymentRequest()
        let correlationId = request.value(forHTTPHeaderField: "X-Correlation-Id")!

        XCTAssertTrue(NetworkLogger.describe(request: request).contains("X-Correlation-Id: \(correlationId)"))
    }

    func testResponseLogOmitsBody() {
        let request = signedInPaymentRequest()
        let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)
        let body = Data("{\"accountNumber\":\"104000123455\",\"balance\":\"9876.54\"}".utf8)

        let output = NetworkLogger.describe(response: response, data: body, error: nil, for: request)

        XCTAssertFalse(output.contains("104000123455"))
        XCTAssertFalse(output.contains("9876.54"))
        XCTAssertTrue(output.contains("<-- 200 "))
        XCTAssertTrue(output.contains("body: \(body.count) bytes"))
    }
}
