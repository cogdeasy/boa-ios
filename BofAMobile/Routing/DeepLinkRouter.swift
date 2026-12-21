//
//  DeepLinkRouter.swift
//  BofAMobile
//
//  Handles bofa:// links from push notifications, marketing email and the
//  website "Open in app" banner.
//
//    bofa://accounts
//    bofa://transfer?from=<acct>&to=<acct>&amount=25.00&memo=...
//    bofa://pay
//
//  A link is untrusted input: any web page, email or app can open one. A transfer
//  link only fills in the Transfer form. The customer still reviews it and confirms
//  it in the "Confirm transfer" alert; the router never submits a transfer.
//

import UIKit
import Combine
import BoAFoundation

/// Transfer form values taken from a `bofa://transfer` link.
struct TransferPrefill: Equatable {
    let fromAccount: String
    let toAccount: String
    let amount: Money
    let memo: String
}

final class DeepLinkRouter: ObservableObject {

    static let shared = DeepLinkRouter()

    weak var tabBarController: UITabBarController?

    /// Waiting for the Transfer form to pick it up. Cleared on sign-out.
    @Published private(set) var transferPrefill: TransferPrefill?

    private var pending: URL?
    private let isSignedIn: () -> Bool
    private let ownedAccounts: () -> [Account]
    private let notificationCenter: NotificationCenter
    private var sessionObserver: NSObjectProtocol?

    init(isSignedIn: @escaping () -> Bool = { SessionManager.shared.isSignedIn },
         ownedAccounts: @escaping () -> [Account] = { AccountsStore.shared.accounts },
         notificationCenter: NotificationCenter = .default) {
        self.isSignedIn = isSignedIn
        self.ownedAccounts = ownedAccounts
        self.notificationCenter = notificationCenter
        sessionObserver = notificationCenter.addObserver(forName: .sessionDidEnd, object: nil,
                                                         queue: nil) { [weak self] _ in
            self?.discardPending()
        }
    }

    deinit {
        if let sessionObserver = sessionObserver {
            notificationCenter.removeObserver(sessionObserver)
        }
    }

    func handle(_ url: URL) {
        guard url.scheme == "bofa", let host = url.host else { return }
        guard isSignedIn(), tabBarController != nil else {
            // A transfer link is never kept for replay after sign-in.
            pending = host == "transfer" ? nil : url
            return
        }

        switch host {
        case "accounts":
            tabBarController?.selectedIndex = 0
        case "transfer":
            tabBarController?.selectedIndex = 1
            transferPrefill = makeTransferPrefill(from: url)
        case "pay":
            tabBarController?.selectedIndex = 2
        default:
            return
        }
        NSLog("[BOADeepLink] opened %@", host)
    }

    func flushPending() {
        guard let url = pending else { return }
        pending = nil
        guard url.host != "transfer" else { return }
        handle(url)
    }

    /// Drops the waiting link and any transfer prefill. Called on sign-out.
    func discardPending() {
        pending = nil
        transferPrefill = nil
    }

    func clearTransferPrefill() {
        transferPrefill = nil
    }

    /// Returns nil unless both accounts are in the signed-in customer's loaded account
    /// list and the amount is a positive number.
    private func makeTransferPrefill(from url: URL) -> TransferPrefill? {
        let params = Dictionary((URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? [])
            .map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { _, last in last })
        let owned = Set(ownedAccounts().map { $0.accountNumber })

        guard let from = params["from"], let to = params["to"], from != to,
              owned.contains(from), owned.contains(to),
              let amount = params["amount"].flatMap({ Money(string: $0) }), amount.isPositive else {
            return nil
        }
        return TransferPrefill(fromAccount: from, toAccount: to, amount: amount, memo: params["memo"] ?? "")
    }
}
