#if DEBUG
import StoreKit
import SwiftUI

/// The sandbox refund check (#482), under Thank You on the Pro screen. The app has no refund sheet
/// of its own, since Apple handles refunds, so a Debug build opens Apple's for the Pro purchase;
/// Apple's docs say the sandbox approves a request. Nothing here checks Pro again: the app has to
/// see the revocation by itself, as it would a real one. Release builds hold none of this
/// (`scripts/check-release-has-no-seed.sh`).
struct DebugProRefundSection: View {
    /// The purchase to refund, once StoreKit has named it.
    @State private var transactionID: StoreKit.Transaction.ID?
    @State private var isShowingSheet = false
    /// How the sheet ended, for the person running the check. A refund that goes through takes Pro
    /// away, and this section with it, so this is mostly read after a decline or a failure.
    @State private var outcome: String?

    var body: some View {
        Section {
            Button {
                isShowingSheet = true
            } label: {
                Text(verbatim: "Refund Pro")
            }
            .disabled(transactionID == nil)
            .task { transactionID = await StoreKitProPurchasing.ownedTransaction()?.id }
            // 0 stands in until StoreKit names the purchase; the button is disabled until then.
            .refundRequestSheet(for: transactionID ?? 0, isPresented: $isShowingSheet) { result in
                outcome = switch result {
                case .success(let status): "Refund sheet: \(status)"
                case .failure(let error): "Refund sheet failed: \(error)"
                }
            }
        } footer: {
            Text(verbatim: outcome ?? "Debug builds only: asks the sandbox to refund Pro.")
        }
    }
}
#endif
