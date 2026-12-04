import Foundation
import Observation
import os
import StoreKit

/// How a Buy ended, short of an error.
enum ProPurchaseOutcome: Sendable, Equatable {
    case bought
    case cancelled
    /// Waiting for someone's approval, such as Ask to Buy. If it is approved, the change comes
    /// through `transactionChanges()`.
    case pending
}

/// How a Restore ended, short of an error.
enum ProRestoreOutcome: Sendable, Equatable {
    /// The App Store was asked again.
    case synced
    /// The person closed Apple's sign-in prompt.
    case cancelled
}

/// Pro's price as the Pro screen shows it (#476): from the App Store, in the person's own
/// storefront and currency.
enum ProPrice: Equatable {
    /// The App Store hasn't answered yet.
    case loading
    /// Its price, formatted by the App Store, such as "$4.99".
    case available(String)
    /// The App Store has no Pro product, or can't be reached.
    case unavailable

    /// The price, once the App Store has given one.
    var amount: String? {
        if case .available(let amount) = self { amount } else { nil }
    }
}

/// Shows Apple's purchase sheet for a product: the Pro screen's `PurchaseAction`, which Apple's
/// docs ask SwiftUI apps to buy through, since it shows the sheet in the screen's own scene.
typealias ProPurchaseSheet = @MainActor (Product) async throws -> Product.PurchaseResult

/// The one door to the App Store for Pro (#475): the app model's `ProModel` asks it, and nothing
/// else touches StoreKit, but for a Debug build's refund sheet. Tests fake it as free, Pro and
/// revoked.
@MainActor
protocol ProPurchasing: AnyObject {
    /// Whether the App Store says this person owns Pro now: bought, restored, or shared by their
    /// family. A refunded or revoked purchase isn't owned.
    func ownsPro() async -> Bool
    /// Pro's price, formatted by the App Store, or nil when it has no Pro product or can't be
    /// reached.
    func displayPrice() async -> String?
    /// Buys Pro through `sheet` and says how it ended.
    func buy(using sheet: ProPurchaseSheet) async throws -> ProPurchaseOutcome
    /// Asks the App Store for this person's purchases again, which shows Apple's sign-in prompt.
    /// Only for the person's Restore Purchases.
    func restore() async throws -> ProRestoreOutcome
    /// Yields each time a transaction changes while the app runs: a purchase on another device, an
    /// approval, a refund, a family member removed.
    func transactionChanges() -> AsyncStream<Void>
}

/// The person's Buy or Restore under way on the Pro screen (#545).
enum ProWork: Equatable {
    case buying
    case restoring
}

/// What holds the person's `ProModel`: the app model, which hands it to sharing for the Free
/// connection's rules (#477).
@MainActor
protocol ProOwning: AnyObject {
    var pro: ProModel { get }
}

/// Whether this person has Pro (GLOSSARY.md), and Buy and Restore (#475). Everything that needs to
/// know asks `isPro` here.
@MainActor
@Observable
final class ProModel {
    private(set) var isPro = false
    /// What the last Buy or Restore that didn't bring Pro has to say, until it is shown.
    private(set) var message: ProMessage?
    /// The Buy or Restore under way, from the tap until its answer, so the Pro screen shows it and
    /// neither can be tapped twice.
    private(set) var working: ProWork?
    /// Pro's price, for Buy, once `loadPrice()` has it.
    private(set) var price = ProPrice.loading
    private let purchasing: any ProPurchasing
    /// Listens for transaction changes, made at launch.
    private var listening: Task<Void, Never>?
    /// The check `start()` makes.
    private var firstCheck: Task<Void, Never>?
    /// Counts the checks made, so only the newest one's answer is kept.
    private var checks = 0

    init(purchasing: any ProPurchasing) {
        self.purchasing = purchasing
    }

    /// At launch: checks, and from then on checks again on each transaction change, so a purchase
    /// approved, made on another phone, refunded or revoked from the family shows while the app
    /// runs. Apple asks for the listener as soon as the app launches, or a purchase made outside it
    /// can be missed. Nothing waits for the App Store: the person is free until it answers. Calling
    /// it again does nothing.
    func start() {
        guard listening == nil else { return }
        // Listening first, so no change between the check and the listener is missed.
        let changes = purchasing.transactionChanges()
        listening = Task { [weak self] in
            for await _ in changes {
                guard let self else { return }
                await check()
            }
        }
        firstCheck = Task { [weak self] in await self?.check() }
    }

    /// Returns once the check `start()` made has its answer, for `AppModel.waitUntilApplied()`.
    func waitUntilStarted() async {
        await firstCheck?.value
    }

    /// Reads the App Store's answer again. Checks can overlap (a transaction change, App opened, a
    /// Buy, a Restore), and their answers can come back out of order: an older answer that comes
    /// back after a newer check started is dropped. A newer answer that brings Pro also takes back
    /// a Restore's "nothing to restore".
    func check() async {
        checks += 1
        let this = checks
        let owns = await purchasing.ownsPro()
        guard this == checks else { return }
        isPro = owns
        if owns, message == .nothingToRestore { message = nil }
    }

    /// Asks the App Store for Pro's price, each time the Pro screen shows. A price it gave before
    /// stays when a later ask fails, so Buy isn't dimmed by a moment without a connection.
    func loadPrice() async {
        let answer = await purchasing.displayPrice()
        price = (answer ?? price.amount).map(ProPrice.available) ?? .unavailable
    }

    /// The person's Buy: Apple's purchase sheet, shown by `sheet`, then Pro at once if it went
    /// through. Its message waits for the check, so it shows as the Buy ends. Does nothing while a
    /// Buy or Restore is already under way.
    func buy(using sheet: ProPurchaseSheet) async {
        guard working == nil else { return }
        working = .buying
        defer { working = nil }
        message = nil
        let messageAfterCheck: ProMessage?
        do {
            switch try await purchasing.buy(using: sheet) {
            case .bought: messageAfterCheck = nil
            case .cancelled: messageAfterCheck = .purchaseCancelled
            case .pending: messageAfterCheck = .purchasePending
            }
        } catch {
            Self.logger.error("The Pro purchase failed: \(error, privacy: .public)")
            messageAfterCheck = .purchaseFailed
        }
        await check()
        message = messageAfterCheck
    }

    /// The person's Restore Purchases: the App Store is asked again, so Pro bought on another
    /// phone, or before a reinstall, comes back. Closing Apple's sign-in prompt changes nothing
    /// and says nothing: the person backed out themselves. Does nothing while a Buy or Restore is
    /// already under way.
    func restore() async {
        guard working == nil else { return }
        working = .restoring
        defer { working = nil }
        message = nil
        do {
            guard try await purchasing.restore() == .synced else { return }
        } catch {
            Self.logger.error("Restoring purchases failed: \(error, privacy: .public)")
            message = .restoreFailed
            return
        }
        await check()
        // The newest answer so far, which may not be this Restore's own.
        if !isPro { message = .nothingToRestore }
    }

    /// The Pro screen has shown `message`.
    func messageShown() {
        message = nil
    }

    private static let logger = Logger(subsystem: "com.newrealityinteractive.nudgeinator", category: "Pro")
}
