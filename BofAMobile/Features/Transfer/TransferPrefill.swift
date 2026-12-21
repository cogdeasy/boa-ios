import Foundation
import Combine
import BoAFoundation

/// Values a bofa://transfer link asks the Transfer form to start with. A link never
/// posts a transfer; the customer reviews and confirms in the form.
struct TransferPrefill: Equatable {

    static let maxMemoLength = 140

    let fromAccount: String
    let toAccount: String
    let amount: Money
    let memo: String?

    /// Returns nil unless every value is well formed; a malformed link is ignored, not repaired.
    init?(parameters: [String: String]) {
        guard let from = parameters["from"], let to = parameters["to"],
              AccountNumbers.isValid(from), AccountNumbers.isValid(to), from != to,
              let amount = parameters["amount"].flatMap({ Money(string: $0) }), amount.isPositive,
              (parameters["memo"] ?? "").count <= TransferPrefill.maxMemoLength else {
            return nil
        }
        self.fromAccount = from
        self.toAccount = to
        self.amount = amount
        self.memo = parameters["memo"]
    }
}

/// Hands a link's prefill to the Transfer form, which may not exist yet when the link arrives.
final class TransferPrefillStore: ObservableObject {

    static let shared = TransferPrefillStore()

    @Published var pending: TransferPrefill?
}
