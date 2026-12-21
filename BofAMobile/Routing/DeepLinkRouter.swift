//
//  DeepLinkRouter.swift
//  BofAMobile
//
//  Handles bofa:// links from push notifications, marketing email and the
//  website "Open in app" banner.
//
//    bofa://accounts
//    bofa://transfer?from=<acct>&to=<acct>&amount=25.00&memo=...
//
//  Links only navigate and pre-fill. They never move money: the customer always
//  goes through Review -> Confirm on the Transfer screen.
//

import UIKit
import Combine
import BoAFoundation

final class DeepLinkRouter {

    static let shared = DeepLinkRouter()

    weak var tabBarController: UITabBarController?
    private var pending: URL?

    /// Transfer form values from the latest bofa://transfer link, consumed by TransferViewModel.
    let transferPrefill = CurrentValueSubject<TransferPrefill?, Never>(nil)

    func handle(_ url: URL) {
        guard url.scheme == "bofa" else { return }
        guard SessionManager.shared.isSignedIn, tabBarController != nil else {
            pending = url
            return
        }
        NSLog("[BOADeepLink] %@", url.absoluteString)

        let params = Dictionary((URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? [])
            .map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { _, last in last })

        switch url.host {
        case "accounts":
            tabBarController?.selectedIndex = 0
        case "transfer":
            tabBarController?.selectedIndex = 1
            transferPrefill.send(TransferPrefill(fromAccount: params["from"], toAccount: params["to"],
                                                 amount: params["amount"].flatMap { Money(string: $0) },
                                                 memo: params["memo"]))
        case "pay":
            tabBarController?.selectedIndex = 2
        default:
            break
        }
    }

    func flushPending() {
        guard let url = pending else { return }
        pending = nil
        handle(url)
    }
}
