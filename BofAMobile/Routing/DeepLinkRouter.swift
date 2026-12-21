//
//  DeepLinkRouter.swift
//  BofAMobile
//
//  Handles bofa:// links from push notifications, marketing email and the
//  website "Open in app" banner.
//
//    bofa://accounts
//    bofa://transfer?from=<acct>&to=<acct>&amount=25.00&memo=...   (pre-fills the form only)
//

import UIKit

final class DeepLinkRouter {

    static let shared = DeepLinkRouter()

    weak var tabBarController: UITabBarController?
    private var pending: URL?

    func handle(_ url: URL) {
        guard url.scheme == "bofa" else { return }
        guard SessionManager.shared.isSignedIn, tabBarController != nil else {
            pending = url
            return
        }
        NSLog("[BOADeepLink] %@", url.host ?? "")

        let params = Dictionary((URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? [])
            .map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { _, last in last })

        switch url.host {
        case "accounts":
            tabBarController?.selectedIndex = 0
        case "transfer":
            tabBarController?.selectedIndex = 1
            // Links only pre-fill the form. "autoSubmit" is ignored: money moves only after
            // the customer confirms in the Transfer screen.
            TransferPrefillStore.shared.pending = TransferPrefill(parameters: params)
        case "pay":
            tabBarController?.selectedIndex = 2
        default:
            break
        }
    }

    func discardPending() {
        pending = nil
        TransferPrefillStore.shared.pending = nil
    }

    func flushPending() {
        guard let url = pending else { return }
        pending = nil
        handle(url)
    }
}
