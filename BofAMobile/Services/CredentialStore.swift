//
//  CredentialStore.swift
//  BofAMobile
//
//  Backs the "Remember me" switch on the sign-in screen.
//
//  The passcode is kept in the Keychain, never in UserDefaults: the preferences plist is
//  readable in an unencrypted device backup. The switch state and the Online ID stay in UserDefaults.
//

import Foundation
import Security

protocol PasscodeVault {
    func passcode() -> String?
    @discardableResult func setPasscode(_ passcode: String) -> Bool
    func removePasscode()
}

/// Generic-password Keychain item, readable only while the device is unlocked and never
/// included in backups or migrated to another device.
final class KeychainPasscodeVault: PasscodeVault {

    private let service: String
    private let account: String

    init(service: String = "com.bofa.mobile.login", account: String = "passcode") {
        self.service = service
        self.account = account
    }

    private var baseQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
    }

    func passcode() -> String? {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    @discardableResult
    func setPasscode(_ passcode: String) -> Bool {
        removePasscode()
        var attributes = baseQuery
        attributes[kSecValueData as String] = Data(passcode.utf8)
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        return SecItemAdd(attributes as CFDictionary, nil) == errSecSuccess
    }

    func removePasscode() {
        SecItemDelete(baseQuery as CFDictionary)
    }
}

final class CredentialStore {

    static let shared = CredentialStore()

    private let defaults: UserDefaults
    private let vault: PasscodeVault

    private enum Keys {
        static let rememberMe = "boa.login.rememberMe"
        static let onlineId = "boa.login.onlineId"
        /// Written by builds up to 4.12.0; only read to migrate it out of UserDefaults.
        static let legacyPasscode = "boa.login.passcode"
    }

    init(defaults: UserDefaults = .standard, vault: PasscodeVault = KeychainPasscodeVault()) {
        self.defaults = defaults
        self.vault = vault
        migrateLegacyPasscode()
    }

    var rememberMe: Bool {
        get { defaults.bool(forKey: Keys.rememberMe) }
        set { defaults.set(newValue, forKey: Keys.rememberMe) }
    }

    var savedOnlineId: String? { defaults.string(forKey: Keys.onlineId) }
    var savedPasscode: String? { vault.passcode() }

    func save(onlineId: String, passcode: String) {
        defaults.set(onlineId, forKey: Keys.onlineId)
        defaults.removeObject(forKey: Keys.legacyPasscode)
        vault.setPasscode(passcode)
    }

    func clear() {
        defaults.removeObject(forKey: Keys.onlineId)
        defaults.removeObject(forKey: Keys.legacyPasscode)
        vault.removePasscode()
    }

    /// The plaintext copy is removed even if the Keychain write fails; the customer then
    /// re-enters the passcode once.
    private func migrateLegacyPasscode() {
        guard let legacy = defaults.string(forKey: Keys.legacyPasscode) else { return }
        if rememberMe {
            vault.setPasscode(legacy)
        }
        defaults.removeObject(forKey: Keys.legacyPasscode)
    }
}
