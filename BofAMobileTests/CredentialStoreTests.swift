import XCTest
@testable import BofAMobile

private final class InMemoryPasscodeVault: PasscodeVault {
    var stored: String?

    func passcode() -> String? { stored }

    @discardableResult
    func setPasscode(_ passcode: String) -> Bool {
        stored = passcode
        return true
    }

    func removePasscode() { stored = nil }
}

final class CredentialStoreTests: XCTestCase {

    private let suiteName = "com.bofa.mobile.tests.CredentialStoreTests"
    private var defaults: UserDefaults!
    private var vault: InMemoryPasscodeVault!

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suiteName)
        defaults.removePersistentDomain(forName: suiteName)
        vault = InMemoryPasscodeVault()
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    private func defaultsContain(_ secret: String) -> Bool {
        let domain = defaults.persistentDomain(forName: suiteName) ?? [:]
        return domain.values.contains { ($0 as? String) == secret }
    }

    func testSaveKeepsPasscodeOutOfUserDefaults() {
        let store = CredentialStore(defaults: defaults, vault: vault)
        store.rememberMe = true

        store.save(onlineId: "dana.whitfield", passcode: "Welcome1!")

        XCTAssertFalse(defaultsContain("Welcome1!"))
        XCTAssertNil(defaults.object(forKey: "boa.login.passcode"))
        XCTAssertEqual(vault.stored, "Welcome1!")
        XCTAssertEqual(store.savedOnlineId, "dana.whitfield")
        XCTAssertEqual(store.savedPasscode, "Welcome1!")
    }

    func testClearRemovesOnlineIdAndPasscode() {
        let store = CredentialStore(defaults: defaults, vault: vault)
        store.save(onlineId: "dana.whitfield", passcode: "Welcome1!")

        store.clear()

        XCTAssertNil(store.savedOnlineId)
        XCTAssertNil(store.savedPasscode)
        XCTAssertNil(vault.stored)
    }

    func testLegacyPasscodeIsMovedOutOfUserDefaultsOnLaunch() {
        defaults.set(true, forKey: "boa.login.rememberMe")
        defaults.set("dana.whitfield", forKey: "boa.login.onlineId")
        defaults.set("Welcome1!", forKey: "boa.login.passcode")

        let store = CredentialStore(defaults: defaults, vault: vault)

        XCTAssertFalse(defaultsContain("Welcome1!"))
        XCTAssertEqual(store.savedPasscode, "Welcome1!")
        XCTAssertEqual(store.savedOnlineId, "dana.whitfield")
    }

    func testLegacyPasscodeIsDroppedWhenRememberMeIsOff() {
        defaults.set("Welcome1!", forKey: "boa.login.passcode")

        let store = CredentialStore(defaults: defaults, vault: vault)

        XCTAssertFalse(defaultsContain("Welcome1!"))
        XCTAssertNil(store.savedPasscode)
    }

    func testKeychainVaultRoundTripsPasscode() throws {
        let keychain = KeychainPasscodeVault(service: suiteName, account: "passcode")
        defer { keychain.removePasscode() }
        try XCTSkipUnless(keychain.setPasscode("Welcome1!"), "Keychain is not available to this test host")

        XCTAssertEqual(keychain.passcode(), "Welcome1!")
        keychain.setPasscode("Changed2@")
        XCTAssertEqual(keychain.passcode(), "Changed2@")
        keychain.removePasscode()
        XCTAssertNil(keychain.passcode())
    }
}
