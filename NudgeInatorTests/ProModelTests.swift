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

    // MARK: Working (#545)

    @Test func nothingIsWorkingAtFirst() {
        let model = ProModel(purchasing: FakeProPurchasing())
        #expect(model.working == nil)
    }

    /// From the tap on Restore Purchases, through Apple's sign-in prompt.
    @Test func restoreWorksWhileTheSignInPromptIsUp() async {
        let purchasing = FakeProPurchasing(owns: false)
        purchasing.holdsPrompts = true
        let model = ProModel(purchasing: purchasing)
        let restoring = Task { await model.restore() }
        await waitUntil { purchasing.heldPrompts.count == 1 }
        #expect(model.working == .restoring)
        purchasing.closeHeldPrompt()
        await restoring.value
        #expect(model.working == nil)
    }

    /// From the tap on Buy, through Apple's purchase sheet.
    @Test func buyWorksWhileThePurchaseSheetIsUp() async {
        let purchasing = FakeProPurchasing(owns: false)
        purchasing.holdsPrompts = true
        let model = ProModel(purchasing: purchasing)
        let buying = Task { await model.buy(using: FakeProPurchasing.noSheet) }
        await waitUntil { purchasing.heldPrompts.count == 1 }
        #expect(model.working == .buying)
        purchasing.closeHeldPrompt()
        await buying.value
        #expect(model.working == nil)
        #expect(model.isPro)
    }

    /// A second tap, on either button, while the first one's work is under way starts nothing.
    @Test func aSecondTapWhileWorkingStartsNothing() async {
        let purchasing = FakeProPurchasing(owns: false)
        purchasing.holdsPrompts = true
        let model = ProModel(purchasing: purchasing)
        let first = Task { await model.restore() }
        let again = Task { await model.restore() }
        let buy = Task { await model.buy(using: FakeProPurchasing.noSheet) }
        await waitUntil { purchasing.heldPrompts.count == 3 }
        #expect(purchasing.restoreCount == 1)
        #expect(purchasing.buyCount == 0)
        #expect(model.working == .restoring)
        while !purchasing.heldPrompts.isEmpty { purchasing.closeHeldPrompt() }
        await first.value
        await again.value
        await buy.value
        #expect(model.working == nil)
    }

    @Test func aFailedRestoreStopsWorkingAndSaysSo() async {
        let purchasing = FakeProPurchasing(owns: false)
        purchasing.restoreResult = .failure(FakePurchaseError())
        let model = ProModel(purchasing: purchasing)
        await model.restore()
        #expect(model.working == nil)
        #expect(model.message == .restoreFailed)
    }

    /// After the prompt closes, the App Store is checked: Restore still works, and "nothing to
    /// restore" waits until it is done.
    @Test func restoreWorksUntilItsMessageShows() async {
        let purchasing = FakeProPurchasing(owns: false)
        purchasing.holdsAnswers = true
        let model = ProModel(purchasing: purchasing)
        let restoring = Task { await model.restore() }
        await waitUntil { purchasing.heldChecks.count == 1 }
        #expect(model.working == .restoring)
        #expect(model.message == nil)
        purchasing.answerHeldCheck(0)
        await restoring.value
        #expect(model.working == nil)
        #expect(model.message == .nothingToRestore)
    }

    /// Closing Apple's sign-in prompt ends Restore with nothing said.
    @Test func aCancelledRestoreStopsWorkingAndSaysNothing() async {
        let purchasing = FakeProPurchasing(owns: false)
        purchasing.restoreResult = .success(.cancelled)
        let model = ProModel(purchasing: purchasing)
        await model.restore()
        #expect(model.working == nil)
        #expect(model.message == nil)
    }

    @Test func aRestoreThatBringsProStopsWorking() async {
        let model = ProModel(purchasing: FakeProPurchasing(owns: true))
        await model.restore()
        #expect(model.working == nil)
        #expect(model.isPro)
    }

    /// After Apple's purchase sheet closes, the purchase is checked: Buy still works, and its message
    /// waits until it is done, so the alert never shows over a busy screen.
    @Test(arguments: unfinishedBuys)
    func aBuyThatDoesNotGoThroughWorksUntilItsMessageShows(
        result: Result<ProPurchaseOutcome, any Error>,
        message: ProMessage
    ) async {
        let purchasing = FakeProPurchasing(owns: false)
        purchasing.buyResult = result
        purchasing.holdsAnswers = true
        let model = ProModel(purchasing: purchasing)
        let buying = Task { await model.buy(using: FakeProPurchasing.noSheet) }
        await waitUntil { purchasing.heldChecks.count == 1 }
        #expect(model.working == .buying)
        #expect(model.message == nil)
        purchasing.answerHeldCheck(0)
        await buying.value
        #expect(model.working == nil)
        #expect(model.message == message)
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
