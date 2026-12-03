import Foundation
@testable import NudgeInator

/// The purchase seam faked (#475): the test sets whether Pro is owned, what a Buy or a Restore does,
/// and sends the transaction changes StoreKit would (a refund, a family member removed).
@MainActor
final class FakeProPurchasing: ProPurchasing {
    /// What StoreKit's current entitlements hold: free, Pro, or revoked (no longer held).
    var owns: Bool
    /// What Buy answers. A `.bought` also makes Pro owned, as StoreKit's entitlements would.
    var buyResult: Result<ProPurchaseOutcome, any Error> = .success(.bought)
    /// What Restore answers. It never changes `owns` by itself, since a test sets what the App
    /// Store holds.
    var restoreResult: Result<ProRestoreOutcome, any Error> = .success(.synced)
    /// The price the App Store gives Pro, or nil when it has no product or can't be reached.
    var priceAnswer: String? = "$4.99"
    /// While true, each `ownsPro()` waits until `answerHeldCheck(_:)` lets it answer.
    var holdsAnswers = false
    /// While true, each Buy or Restore waits, as with Apple's sheet or sign-in prompt up, until
    /// `closeHeldPrompt()` lets it answer.
    var holdsPrompts = false
    /// The Buys and Restores waiting for their answer, oldest first.
    private(set) var heldPrompts: [CheckedContinuation<Void, Never>] = []
    private(set) var buyCount = 0
    private(set) var restoreCount = 0
    /// How many times the model asked for the change stream.
    private(set) var listenCount = 0
    /// The checks waiting for an answer, oldest first.
    private(set) var heldChecks: [CheckedContinuation<Void, Never>] = []
    private var continuation: AsyncStream<Void>.Continuation?

    init(owns: Bool = false) {
        self.owns = owns
    }

    /// The answer is what `owns` held when the check was asked, as StoreKit's would be.
    func ownsPro() async -> Bool {
        let answer = owns
        if holdsAnswers {
            await withCheckedContinuation { heldChecks.append($0) }
        }
        return answer
    }

    /// Lets the held check at `index` (oldest first, among those still held) answer.
    func answerHeldCheck(_ index: Int) {
        heldChecks.remove(at: index).resume()
    }

    /// Lets the oldest held Buy or Restore answer.
    func closeHeldPrompt() {
        heldPrompts.removeFirst().resume()
    }

    private func waitWhileHeld() async {
        if holdsPrompts {
            await withCheckedContinuation { heldPrompts.append($0) }
        }
    }

    func displayPrice() async -> String? {
        priceAnswer
    }

    func buy(using sheet: ProPurchaseSheet) async throws -> ProPurchaseOutcome {
        buyCount += 1
        await waitWhileHeld()
        let outcome = try buyResult.get()
        if outcome == .bought { owns = true }
        return outcome
    }

    func restore() async throws -> ProRestoreOutcome {
        restoreCount += 1
        await waitWhileHeld()
        return try restoreResult.get()
    }

    func transactionChanges() -> AsyncStream<Void> {
        listenCount += 1
        let (stream, continuation) = AsyncStream<Void>.makeStream()
        self.continuation = continuation
        return stream
    }

    /// A transaction changed in StoreKit: the entitlement is now `owns`, as after a refund, a
    /// family member removed, or an Ask to Buy approved.
    func transactionChanged(owns: Bool) {
        self.owns = owns
        continuation?.yield()
    }

    /// A purchase sheet for the fake's Buy, which never shows one.
    static let noSheet: ProPurchaseSheet = { _ in throw FakePurchaseError() }
}

extension ProModel {
    /// A free person's Pro, with no App Store behind it, for tests about something else.
    static var free: ProModel { ProModel(purchasing: FakeProPurchasing()) }
}

struct FakePurchaseError: Error {}
