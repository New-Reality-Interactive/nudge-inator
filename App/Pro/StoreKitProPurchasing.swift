import os
import StoreKit

/// The purchase seam over StoreKit 2 (#475), the only code that talks to the App Store, apart from
/// Apple's refund sheet in a Debug build (`DebugProRefundSection`). Purchases are checked on the
/// iPhone with StoreKit's own verification: no server, no account.
@MainActor
final class StoreKitProPurchasing: ProPurchasing {
    /// Pro's product in App Store Connect (#482).
    static let productID = "com.newrealityinteractive.nudgeinator.pro"

    enum PurchaseError: Error {
        /// The App Store doesn't list the product, as when it can't be reached.
        case productUnavailable
        /// A purchase result newer than this code: treated as failed, since whether the person was
        /// charged isn't known.
        case unknownResult
    }

    func ownsPro() async -> Bool {
        await Self.ownedTransaction() != nil
    }

    /// The transaction that gives this person Pro now, if one does. Apple's docs: current
    /// entitlements leave out a refunded or revoked purchase, and hold one a family member shared. A
    /// transaction StoreKit couldn't verify doesn't count.
    static func ownedTransaction() async -> Transaction? {
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result, transaction.productID == productID,
                transaction.revocationDate == nil {
                return transaction
            }
        }
        return nil
    }

    func displayPrice() async -> String? {
        do {
            return try await Product.products(for: [Self.productID]).first?.displayPrice
        } catch {
            Self.logger.error("Pro's price couldn't be read: \(error, privacy: .public)")
            return nil
        }
    }

    func buy(using sheet: ProPurchaseSheet) async throws -> ProPurchaseOutcome {
        guard let product = try await Product.products(for: [Self.productID]).first else {
            throw PurchaseError.productUnavailable
        }
        let result: Product.PurchaseResult
        do {
            result = try await sheet(product)
        } catch StoreKitError.userCancelled {
            return .cancelled
        }
        switch result {
        case .success(.verified(let transaction)):
            // Finished once it is counted: the next `ownsPro()` reads it from the entitlements.
            await transaction.finish()
            return .bought
        case .success(.unverified(_, let error)):
            throw error
        case .pending:
            return .pending
        case .userCancelled:
            return .cancelled
        @unknown default:
            throw PurchaseError.unknownResult
        }
    }

    /// Apple's docs: `sync()` shows a sign-in prompt, so only the person's Restore calls it. A
    /// reinstall or a new phone has its purchases without it.
    func restore() async throws -> ProRestoreOutcome {
        do {
            try await AppStore.sync()
            return .synced
        } catch StoreKitError.userCancelled {
            return .cancelled
        }
    }

    /// Apple's docs ask for `Transaction.updates` to be listened to from launch, or a purchase
    /// made outside the app (an approval, another phone) can be missed. Each verified transaction
    /// is finished here.
    func transactionChanges() -> AsyncStream<Void> {
        AsyncStream { continuation in
            let task = Task {
                for await result in Transaction.updates {
                    if case .verified(let transaction) = result { await transaction.finish() }
                    continuation.yield()
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private static let logger = Logger(subsystem: "com.newrealityinteractive.nudgeinator", category: "Pro")
}
