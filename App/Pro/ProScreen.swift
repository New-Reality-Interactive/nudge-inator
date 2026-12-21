import StoreKit
import SwiftUI

/// The Pro screen (GLOSSARY.md, #476): what Pro adds, its price from the App Store, and Buy and
/// Restore Purchases; a Pro owner sees Thank You instead, with neither. It opens from Settings'
/// Purchase Pro row, and from every place that asks for Pro (the `1.7.0` mockup).
struct ProScreen: View {
    let pro: ProModel

    /// Apple's docs ask SwiftUI apps to buy through the environment's `PurchaseAction`, which shows
    /// the purchase sheet in this screen's own scene.
    @Environment(\.purchase) private var purchase

    var body: some View {
        List {
            Section {
                benefitRows
            } header: {
                // The star and heading sit in the header, over its words, as Settings' banners sit
                // over General: as a row of their own they started low in landscape (#476's phone check).
                VStack(alignment: .leading, spacing: 0) {
                    ProScreenHeader(isPro: pro.isPro)
                        .textCase(nil)
                    Text("Premium Features", comment: "Pro screen: the header over the list of what Pro adds.")
                }
            } footer: {
                if !pro.isPro {
                    Text("Your own reminders and the ones you receive stay free.",
                         comment: "Pro screen: under the list of what Pro adds, for a person without Pro.")
                }
            }
            if !pro.isPro {
                actions
            }
            #if DEBUG
            if pro.isPro {
                DebugProRefundSection()
            }
            #endif
        }
        .centeredInReadableColumn()
        // The header names the screen, so the bar has only Back (the mockup).
        .navigationBarTitleDisplayMode(.inline)
        .task { await pro.loadPrice() }
        .alert(
            pro.message.map { Text($0.text) } ?? Text(verbatim: ""),
            isPresented: Binding { pro.message != nil } set: { shown in
                if !shown { pro.messageShown() }
            }
        ) {
            Button(role: .cancel) {
            } label: {
                Text("OK", comment: "Pro screen: dismisses the message after a Buy or Restore that didn't bring Pro.")
            }
        }
    }

    @ViewBuilder private var benefitRows: some View {
        SettingsRow(
            tile: .tileBlue,
            symbol: "person.2",
            title: Text("Send Reminders", comment: "Pro screen: what Pro adds, sending reminders and Invites."),
            value: Text("Send reminders and Invites to your Connections.", comment: "Pro screen: under Send Reminders, what the feature does."),
            valueFont: .subheadline
        )
        SettingsRow(
            tile: .tileGray,
            symbol: "plus",
            title: Text("Future Pro Features", comment: "Pro screen: the row saying Pro features added in later updates come with Pro. It names no feature."),
            value: Text("Included as they're added.", comment: "Pro screen: under Future Pro Features."),
            valueFont: .subheadline
        )
    }

    private var actions: some View {
        Section {
            VStack(spacing: Design.Spacing.s3) {
                Button(action: buy) {
                    // The spinner sits before the tapped button's label while it works, as on
                    // Invite's button (the `1.7.0` mockup, #545).
                    ProWorkingLabel(isWorking: pro.working == .buying) { buyLabel }
                        .prominentButtonLabel()
                        // Wraps at the largest text size, so the price isn't cut off.
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(isBusy || pro.price.amount == nil)
                // Voice Control didn't answer to "Buy" or "Buy Pro" (#662), so each is a name.
                .accessibilityInputLabels(buyInputLabels)
                if pro.price == .unavailable {
                    Text("The price couldn't be loaded. Try again later.",
                         comment: "Pro screen: under the dimmed Buy button when the App Store gave no price for Pro.")
                        .font(.footnote)
                        .foregroundStyle(Color(uiColor: .secondaryLabel))
                        .multilineTextAlignment(.center)
                }
                Button(action: restore) {
                    ProWorkingLabel(isWorking: pro.working == .restoring) {
                        Text("Restore Purchases", comment: "Pro screen: asks the App Store again for Pro bought before, on this or another iPhone.")
                    }
                    .frame(maxWidth: .infinity)
                }
                // Borderless, so a tap on Restore doesn't count as a tap on the row Buy shares.
                .buttonStyle(.borderless)
                .disabled(isBusy)
            }
            .controlSize(.large)
        }
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets()) // the buttons fill the row on a clear background
    }

    private var buyLabel: Text {
        if let price = pro.price.amount {
            Text("Buy Pro for \(price)", comment: "Pro screen: the Buy button. The argument is Pro's price from the App Store, such as \"$4.99\".")
        } else {
            Text("Buy Pro", comment: "Pro screen: the Buy button, dimmed, while the App Store hasn't given Pro's price.")
        }
    }

    /// The visible text first, then shorter names, and Purchase, the word Apple's purchase sheet uses.
    private var buyInputLabels: [Text] {
        var labels = [buyLabel]
        // Without a price the visible text already is "Buy Pro".
        if pro.price.amount != nil {
            labels.append(Text("Buy Pro", comment: "Pro screen: the Buy button, dimmed, while the App Store hasn't given Pro's price."))
        }
        labels += [
            Text("Buy", comment: "A shorter Voice Control name for the Pro screen's Buy button: the first word of its text."),
            Text("Purchase Pro", comment: "Voice Control name for the Pro screen's Buy button: Purchase is the word Apple's purchase sheet and Settings' Purchase Pro row use."),
            Text("Purchase", comment: "A shorter Voice Control name for the Pro screen's Buy button: the word Apple's purchase sheet uses."),
        ]
        return labels
    }

    /// A Buy or Restore under way, so neither can be tapped twice.
    private var isBusy: Bool { pro.working != nil }

    private func buy() {
        Task { await pro.buy(using: { try await purchase($0) }) }
    }

    private func restore() {
        Task { await pro.restore() }
    }
}

/// A Pro screen button's label, with the system's spinner before it while that button's Buy or
/// Restore works. The spinner keeps its fixed size at every text size (the mockup).
private struct ProWorkingLabel<Label: View>: View {
    let isWorking: Bool
    @ViewBuilder let label: Label

    var body: some View {
        HStack(spacing: Design.Spacing.s2) {
            // Regular, not the buttons' large: the large spinner is taller than the label, so the
            // button grew and Restore jumped down at the tap (#545's phone check).
            if isWorking { ProgressView().controlSize(.regular) }
            label
        }
    }
}

/// The star, the heading and a line: Nudge-inator Pro for a person without it, Thank You for an
/// owner. The page's only heading, since the bar's title is empty.
private struct ProScreenHeader: View {
    let isPro: Bool

    @ScaledMetric(relativeTo: .title2) private var tile: CGFloat = Design.Size.proTile

    var body: some View {
        VStack(spacing: Design.Spacing.s2) {
            SquareTile(symbol: "star", color: .tileGray, size: tile, cornerRadius: Design.Radius.proTile)
                .padding(.bottom, Design.Spacing.s1)
            heading
                .font(.title2.bold())
                .foregroundStyle(Color(uiColor: .label))
                .accessibilityAddTraits(.isHeader)
            line
                .font(.body)
                .foregroundStyle(Color(uiColor: .secondaryLabel))
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        // No top padding: the list already leaves a gap above its first header, and with more the
        // star started low in landscape (#476's phone check).
        .padding(.bottom, Design.Spacing.s4)
    }

    private var heading: Text {
        isPro
            ? Text("Thank You", comment: "Pro screen: the heading for a person who has Pro.")
            : Text("Nudge-inator Pro", comment: "Pro screen: the heading, naming the purchase.")
    }

    private var line: Text {
        isPro
            ? Text("Pro is yours.", comment: "Pro screen, for a person who has Pro: under Thank You.")
            : Text("One purchase, yours to keep.", comment: "Pro screen, for a person without Pro: under the heading. Pro is a one-time purchase, not a subscription.")
    }
}

#if DEBUG
/// The App Store as previews show it: owned or not, with a price or none.
@MainActor
private final class PreviewProPurchasing: ProPurchasing {
    let owns: Bool
    let price: String?

    init(owns: Bool = false, price: String? = "$4.99") {
        self.owns = owns
        self.price = price
    }

    func ownsPro() async -> Bool { owns }
    func displayPrice() async -> String? { price }
    func buy(using sheet: ProPurchaseSheet) async throws -> ProPurchaseOutcome { .cancelled }
    func restore() async throws -> ProRestoreOutcome { .synced }
    func transactionChanges() -> AsyncStream<Void> { AsyncStream { _ in } }
}

@MainActor
private func previewPro(owns: Bool = false, price: String? = "$4.99") -> ProModel {
    let pro = ProModel(purchasing: PreviewProPurchasing(owns: owns, price: price))
    pro.start()
    return pro
}

#Preview("Free") {
    NavigationStack { ProScreen(pro: previewPro()) }
}

#Preview("No price") {
    NavigationStack { ProScreen(pro: previewPro(price: nil)) }
}

#Preview("Thank You") {
    NavigationStack { ProScreen(pro: previewPro(owns: true)) }
}

#Preview("Largest text") {
    NavigationStack { ProScreen(pro: previewPro()) }
        .dynamicTypeSize(.accessibility5)
}
#endif
