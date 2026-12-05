import Foundation

/// What the Pro screen says after a Buy or a Restore that didn't bring Pro (#475). Nothing about
/// Pro changed in any of them.
enum ProMessage: Equatable {
    case purchaseCancelled
    /// Waiting for approval, such as Ask to Buy.
    case purchasePending
    case purchaseFailed
    /// The App Store has no Pro purchase for this Apple Account.
    case nothingToRestore
    case restoreFailed

    var text: LocalizedStringResource {
        switch self {
        case .purchaseCancelled:
            LocalizedStringResource(
                "The purchase was canceled. You weren't charged.",
                comment: "Pro screen: message after the person canceled Apple's purchase sheet for Pro."
            )
        case .purchasePending:
            LocalizedStringResource(
                "The purchase is waiting for approval. Pro unlocks once it's approved.",
                comment: "Pro screen: message after a Pro purchase that needs someone's approval first, such as Ask to Buy."
            )
        case .purchaseFailed:
            LocalizedStringResource(
                "The purchase couldn't be completed. Try again later.",
                comment: "Pro screen: message after a Pro purchase failed, for example with no connection to the App Store. It doesn't say whether the person was charged, since that isn't known."
            )
        case .nothingToRestore:
            LocalizedStringResource(
                "No Pro purchase was found for this Apple Account.",
                comment: "Pro screen: message after Restore Purchases found no Pro purchase to bring back."
            )
        case .restoreFailed:
            LocalizedStringResource(
                "Purchases couldn't be restored. Try again later.",
                comment: "Pro screen: message after Restore Purchases failed, for example with no connection to the App Store."
            )
        }
    }
}
