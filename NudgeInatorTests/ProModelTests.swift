import Foundation
import Testing
@testable import NudgeInator

/// Pro (#475), through the one place that answers "is this person Pro?", over the faked purchase
/// seam: free, Pro, and Pro revoked.
@MainActor
struct ProModelTests {
    @Test func aPersonWhoOwnsProIsProOnceChecked() async {
        let model = ProModel(purchasing: FakeProPurchasing(owns: true))
        await model.check()
        #expect(model.isPro)
    }

    @Test func aFreePersonIsFree() async {
        let model = ProModel(purchasing: FakeProPurchasing(owns: false))
        await model.check()
        #expect(!model.isPro)
    }

    // MARK: Price (#476)

    @Test func thePriceIsLoadingUntilTheAppStoreAnswers() {
        let model = ProModel(purchasing: FakeProPurchasing())
        #expect(model.price == .loading)
    }

    @Test func thePriceIsTheAppStoresOnceLoaded() async {
        let purchasing = FakeProPurchasing()
        purchasing.priceAnswer = "$4.99"
        let model = ProModel(purchasing: purchasing)
        await model.loadPrice()
        #expect(model.price == .available("$4.99"))
    }

    @Test func withNoProductThePriceIsUnavailable() async {
        let purchasing = FakeProPurchasing()
        purchasing.priceAnswer = nil
        let model = ProModel(purchasing: purchasing)
        await model.loadPrice()
        #expect(model.price == .unavailable)
    }

    @Test func aLaterLoadFindsThePrice() async {
        let purchasing = FakeProPurchasing()
        purchasing.priceAnswer = nil
        let model = ProModel(purchasing: purchasing)
        await model.loadPrice()
        purchasing.priceAnswer = "$4.99"
        await model.loadPrice()
        #expect(model.price == .available("$4.99"))
    }

    @Test func aLaterLoadThatFailsKeepsThePrice() async {
        let purchasing = FakeProPurchasing()
        purchasing.priceAnswer = "$4.99"
        let model = ProModel(purchasing: purchasing)
        await model.loadPrice()
        purchasing.priceAnswer = nil
        await model.loadPrice()
        #expect(model.price == .available("$4.99"))
    }

    // MARK: Buy

    @Test func buyingMarksProAtOnce() async {
        let purchasing = FakeProPurchasing(owns: false)
        let model = ProModel(purchasing: purchasing)
        await model.check()
        await model.buy(using: FakeProPurchasing.noSheet)
        #expect(model.isPro)
        #expect(model.message == nil)
    }

    /// A Buy that didn't go through, and what the person is told.
    nonisolated static let unfinishedBuys: [(Result<ProPurchaseOutcome, any Error>, ProMessage)] = [
        (.success(.cancelled), .purchaseCancelled),
        (.success(.pending), .purchasePending),
        (.failure(FakePurchaseError()), .purchaseFailed),
    ]

    @Test(arguments: unfinishedBuys)
    func aBuyThatDoesNotGoThroughChangesNothingAndSaysWhy(
        result: Result<ProPurchaseOutcome, any Error>,
        message: ProMessage
    ) async {
        let purchasing = FakeProPurchasing(owns: false)
        purchasing.buyResult = result
        let model = ProModel(purchasing: purchasing)
        await model.check()
        await model.buy(using: FakeProPurchasing.noSheet)
        #expect(!model.isPro)
        #expect(model.message == message)
    }

    @Test func aShownMessageGoes() async {
        let purchasing = FakeProPurchasing(owns: false)
        purchasing.buyResult = .success(.cancelled)
        let model = ProModel(purchasing: purchasing)
        await model.buy(using: FakeProPurchasing.noSheet)
        model.messageShown()
        #expect(model.message == nil)
    }

    // MARK: Restore

    /// A reinstall, or a new phone, whose first check found nothing yet: the App Store's purchases
    /// come back with Restore.
    @Test func restoreBringsProBack() async {
        let purchasing = FakeProPurchasing(owns: false)
        let model = ProModel(purchasing: purchasing)
        await model.check()
        purchasing.owns = true
        await model.restore()
        #expect(purchasing.restoreCount == 1)
        #expect(model.isPro)
        #expect(model.message == nil)
    }

    @Test func restoreWithNoPurchaseSaysSo() async {
        let model = ProModel(purchasing: FakeProPurchasing(owns: false))
        await model.restore()
        #expect(!model.isPro)
        #expect(model.message == .nothingToRestore)
    }

    @Test func aFailedRestoreChangesNothingAndSaysSo() async {
        let purchasing = FakeProPurchasing(owns: true)
        purchasing.restoreResult = .failure(FakePurchaseError())
        let model = ProModel(purchasing: purchasing)
        await model.check()
        await model.restore()
        #expect(model.isPro)
        #expect(model.message == .restoreFailed)
    }

    /// The person closed Apple's sign-in prompt: they backed out themselves, so nothing is said.
    @Test func aCancelledRestoreChangesNothingAndSaysNothing() async {
        let purchasing = FakeProPurchasing(owns: false)
        purchasing.restoreResult = .success(.cancelled)
        let model = ProModel(purchasing: purchasing)
        await model.check()
        await model.restore()
        #expect(!model.isPro)
        #expect(model.message == nil)
    }

    // MARK: Changes while the app runs

    /// A check asked before a purchase answers after a check asked since: the newer answer stays.
    @Test func anOlderAnswerArrivingLastIsDropped() async {
        let purchasing = FakeProPurchasing(owns: false)
        purchasing.holdsAnswers = true
        let model = ProModel(purchasing: purchasing)
        let older = Task { await model.check() }
        await waitUntil { purchasing.heldChecks.count == 1 }
        purchasing.owns = true
        let newer = Task { await model.check() }
        await waitUntil { purchasing.heldChecks.count == 2 }
        purchasing.answerHeldCheck(1)
        await newer.value
        purchasing.answerHeldCheck(0)
        await older.value
        #expect(model.isPro)
    }

    /// Which held check answers first: Restore's own, or the newer one.
    nonisolated static let answerOrders: [[Int]] = [[1, 0], [0, 0]]

    /// Restore's check is overtaken by a newer one that finds Pro, as when the restored purchase
    /// also arrives as a transaction change: whichever answers first, no "nothing to restore" stays.
    @Test(arguments: answerOrders)
    func aRestoreOvertakenByANewerCheckThatFindsProSaysNothing(answerOrder: [Int]) async {
        let purchasing = FakeProPurchasing(owns: false)
        purchasing.holdsAnswers = true
        let model = ProModel(purchasing: purchasing)
        let restoring = Task { await model.restore() }
        await waitUntil { purchasing.heldChecks.count == 1 }
        purchasing.owns = true
        let newer = Task { await model.check() }
        await waitUntil { purchasing.heldChecks.count == 2 }
        for index in answerOrder {
            purchasing.answerHeldCheck(index)
            await waitUntil { false }
        }
        await restoring.value
        await newer.value
        #expect(model.isPro)
        #expect(model.message == nil)
    }

    /// Yields until `condition` holds, for a change that reaches the model through its own task.
    func waitUntil(_ condition: () -> Bool) async {
        for _ in 0..<200 where !condition() {
            await Task.yield()
        }
    }

    @Test func startChecksAtOnce() async {
        let model = ProModel(purchasing: FakeProPurchasing(owns: true))
        model.start()
        await waitUntil { model.isPro }
        #expect(model.isPro)
    }

    /// Apple refunds Pro, or the person leaves the family that bought it.
    @Test func aRevokedPurchaseReturnsToFree() async {
        let purchasing = FakeProPurchasing(owns: true)
        let model = ProModel(purchasing: purchasing)
        model.start()
        await waitUntil { model.isPro }
        purchasing.transactionChanged(owns: false)
        await waitUntil { !model.isPro }
        #expect(!model.isPro)
    }

    /// Ask to Buy approved, or Pro bought on another phone.
    @Test func aPurchaseMadeElsewhereMarksPro() async {
        let purchasing = FakeProPurchasing(owns: false)
        let model = ProModel(purchasing: purchasing)
        model.start()
        await waitUntil { purchasing.listenCount > 0 }
        purchasing.transactionChanged(owns: true)
        await waitUntil { model.isPro }
        #expect(model.isPro)
    }

    @Test func startingAgainListensOnce() async {
        let purchasing = FakeProPurchasing(owns: false)
        let model = ProModel(purchasing: purchasing)
        model.start()
        model.start()
        await waitUntil { purchasing.listenCount > 0 }
        #expect(purchasing.listenCount == 1)
    }
}
