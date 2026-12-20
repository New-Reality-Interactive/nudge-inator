import SwiftUI

/// The Filter button, in the bar beside New Reminder in both orientations (the filter-badge
/// mockup): an icon that turns accent-colored while the filter is on, with the system's badge
/// showing how many tags are chosen, and one more for From others. A count of 0 hides the badge.
///
/// While any tag, No Tags or From others is chosen a tap shows a menu, Filter and Clear All
/// Filters, the Reminders tab's words (ticket 209); with none, it opens the filter sheet. Not a
/// long press: at the accessibility text sizes the bar takes that for the Large Content Viewer, and
/// lifting the finger opens the sheet (ticket 20).
///
/// At the accessibility text sizes there is no badge. The bar's icons stay bar-sized, but on iOS 27
/// the system draws the badge at the text size, so it covers the icon (an iPhone on iOS 27.0.1 and
/// the iOS 27.0 simulator; not the iOS 26.5 simulator). There the chosen-tag tokens and the
/// VoiceOver label carry the count.
struct MyDayFilterButton: View {
    /// How many tags (or No Tags) are chosen, and one more for From others.
    let chosen: Int
    /// Whether the badge shows. False at the accessibility text sizes. The caller says, since inside
    /// a toolbar the Dynamic Type size is the bar's, which stays below them.
    var showsBadge = true
    let open: () -> Void
    /// Removes every tag, No Tags and From others from the filter.
    let clear: () -> Void

    /// The Reminders and Tags tabs' filter symbol: with From others the filter is more than tags
    /// (ticket 209), so it no longer draws the tag.
    private static let symbol = "line.3.horizontal.decrease"
    /// Removes every filter, as on Reminders and Tags.
    private static let clearSymbol = "xmark"

    private var badgeCount: Int { showsBadge ? chosen : 0 }

    var body: some View {
        control
            .badge(badgeCount)
            // The toolbar kept showing the old badge when a token took the count down (the iPhone and the
            // simulator, ticket 19), though the tint followed, so each count is its own button.
            .id(badgeCount)
            // The bar draws its icons monochrome, so the accent is set here, and only while the filter is
            // on, when the color means something (WWDC25, "Build a SwiftUI app with the new design").
            .tint(chosen > 0 ? Color.accentColor : nil)
            .accessibilityLabel(Text("Filter", comment: "VoiceOver label of My Day's filter button."))
            // The count is the value, not part of the label: with it in the label, VoiceOver read it twice,
            // the badge adding its own after the label (an iPhone, iOS 27.0.1, ticket 19).
            .accessibilityValue(value)
    }

    @ViewBuilder private var control: some View {
        if chosen > 0 {
            Menu {
                Button(action: open) {
                    Label {
                        Text("Filter", comment: "My Day: the item in the Filter button's menu that opens the filter.")
                    } icon: {
                        Image(systemName: Self.symbol)
                    }
                }
                Button(action: clear) {
                    Label {
                        Text("Clear All Filters", comment: "My Day: the item in the Filter button's menu that removes every tag, No Tags and From others from the filter.")
                    } icon: {
                        Image(systemName: Self.clearSymbol)
                    }
                }
            } label: {
                Image(systemName: Self.symbol)
            }
        } else {
            Button(action: open) {
                Image(systemName: Self.symbol)
            }
        }
    }

    private var value: Text {
        if chosen > 0 {
            Text("\(chosen) chosen", comment: "VoiceOver value of My Day's filter button while tags or From others are chosen. The placeholder is how many: the tags, and one for From others.")
        } else {
            Text(verbatim: "")
        }
    }
}

/// The chosen tags as DESIGN.md's filter tokens, each removing itself when tapped, wrapping to at
/// most three rows so the counts below stay near the top, then the summary line. Tokens past the
/// third row go into "+N more", which opens the filter sheet, where every tag is listed. Clearing
/// them all is in the Filter button's menu (ticket 20). From others follows on a row of its own
/// after the tags, as the mockup's, so it never goes into "+N more"; after No Tags it shares the
/// row (ticket 209).
struct MyDayFilterTokens: View {
    let tokens: [MyDayScreen.FilterToken]
    let summary: LocalizedStringResource?
    let remove: (MyDayScreen.FilterToken) -> Void
    let openFilter: () -> Void

    private static let maxRows = 3

    /// Each token's own width, and "+N more"'s at its widest, from the hidden copies in `measured`.
    @State private var widths: [MyDayScreen.FilterToken.ID: CGFloat] = [:]
    @State private var moreWidth: CGFloat = 0
    @State private var rowWidth: CGFloat?
    /// The shown token VoiceOver is on, by its place in the row.
    @AccessibilityFocusState private var focusedPlace: Int?

    /// From others on a row of its own, when tag tokens come before it.
    private var ownRowToken: MyDayScreen.FilterToken? {
        guard tokens.contains(where: \.isTag) else { return nil }
        return tokens.first { $0.kind == .fromOthers }
    }

    /// The tokens that wrap together, with "+N more" after the third row.
    private var flowTokens: [MyDayScreen.FilterToken] {
        tokens.filter { $0.id != ownRowToken?.id }
    }

    /// A token not measured yet, just chosen, counts as a whole row, so the row never draws more
    /// than three rows on its way to the right count.
    private var shown: Int {
        guard let rowWidth else { return flowTokens.count }
        return FlowLayout().shownCount(
            widths: flowTokens.map { widths[$0.id] ?? rowWidth }, moreWidth: moreWidth, in: rowWidth, maxRows: Self.maxRows
        )
    }

    var body: some View {
        if !tokens.isEmpty {
            VStack(alignment: .leading, spacing: Design.Spacing.s2) {
                FlowLayout {
                    // By place, not by tag: a removed token's place goes to the token after it, so
                    // VoiceOver stays on that place and reads the new token, instead of leaving its
                    // cursor over an empty spot (ticket 20; ticket 33 found the same with Done).
                    ForEach(Array(flowTokens.prefix(shown).enumerated()), id: \.offset) { place, token in
                        FilterTokenView(token: token) { remove(token, at: place) }
                            .accessibilityFocused($focusedPlace, equals: place)
                    }
                    if shown < flowTokens.count {
                        MoreTokenView(count: flowTokens.count - shown, open: openFilter)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { rowWidth = $0 }
                .background(alignment: .topLeading) { measured }
                if let ownRowToken {
                    FilterTokenView(token: ownRowToken) { remove(ownRowToken) }
                }
                if let summary {
                    Text(summary)
                        .subheadStyle()
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text("Filtering by", comment: "VoiceOver label of the group of tokens for the tags, and From others, My Day is filtered by."))
        }
    }

    /// The last shown token has no token after it to take its place, so VoiceOver moves to the
    /// one before, in the same tap: moved after the token went, VoiceOver had begun reading the
    /// removed token and was cut off. With the only token gone the row goes too, and VoiceOver
    /// finds its own place (Brian's choice).
    private func remove(_ token: MyDayScreen.FilterToken, at place: Int) {
        if place == flowTokens.count - 1, place > 0, focusedPlace == place {
            focusedPlace = place - 1
        }
        remove(token)
    }

    /// Every token at its own size, drawn hidden, so `shown` knows their widths before choosing.
    private var measured: some View {
        ZStack(alignment: .topLeading) {
            ForEach(flowTokens) { token in
                FilterTokenView(token: token) {}
                    .fixedSize()
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { widths[token.id] = $0 }
            }
            MoreTokenView(count: flowTokens.count, open: {})
                .fixedSize()
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { moreWidth = $0 }
        }
        .hidden()
        .accessibilityHidden(true)
    }
}

/// DESIGN.md's `filter-token`: a 44 pt capsule on the tertiary fill with the tag and an `xmark`.
private struct FilterTokenView: View {
    let token: MyDayScreen.FilterToken
    let remove: () -> Void

    var body: some View {
        Button(action: remove) {
            HStack(spacing: Design.Spacing.s2) {
                switch token.kind {
                case .tag:
                    Text(verbatim: token.tagText ?? "")
                case .noTags:
                    Text("No Tags", comment: "My Day: the filter token that shows only reminders without tags.")
                case .fromOthers:
                    Text("From others", comment: "My Day: the filter token that shows only reminders someone sent this person.")
                }
                Image(systemName: "xmark")
                    .font(.caption.weight(.bold))
                    .accessibilityHidden(true)
            }
            .tokenCapsule()
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityInputLabels(inputLabels)
        // The next token's label, in a removed token's place, is spoken after what VoiceOver is
        // saying, not over it.
        .speechAnnouncementsQueued()
    }

    /// What Voice Control calls the token: what it shows, as the label starts with "Remove"
    /// (#648). A tag is its name, then its first word, since a long name wasn't always heard whole
    /// (#647's VC14).
    private var inputLabels: [Text] {
        switch token.kind {
        case .tag:
            let name = String((token.tagText ?? "").dropFirst())
            let firstWord = name.split(separator: " ").first.map(String.init) ?? name
            return name == firstWord ? [Text(verbatim: name)] : [Text(verbatim: name), Text(verbatim: firstWord)]
        case .noTags:
            return [Text("No Tags", comment: "My Day: the filter token that shows only reminders without tags.")]
        case .fromOthers:
            return [Text("From others", comment: "My Day: the filter token that shows only reminders someone sent this person.")]
        }
    }

    private var label: Text {
        switch token.kind {
        case .tag:
            Text("Remove \(token.tagText ?? "") from the filter", comment: "VoiceOver label of a tag's filter token on My Day. The placeholder is the tag, such as \"#home\".")
        case .noTags:
            Text("Remove No Tags from the filter", comment: "VoiceOver label of My Day's No Tags filter token.")
        case .fromOthers:
            Text("Remove From others from the filter", comment: "VoiceOver label of My Day's From others filter token.")
        }
    }
}

/// The token after the third row's, for the tags that didn't fit: opens the filter sheet.
private struct MoreTokenView: View {
    let count: Int
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            Text("+\(count) more", comment: "My Day: the filter token after the tags that fit in three rows. The placeholder is how many more are chosen. Opens the filter.")
                .tokenCapsule()
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("\(count) more tags", comment: "VoiceOver label of My Day's \"+N more\" filter token. The placeholder is how many more tags are chosen."))
    }
}

private extension View {
    /// DESIGN.md's `filter-token` capsule.
    func tokenCapsule() -> some View {
        font(.subheadline.weight(.semibold))
            .foregroundStyle(Color.accentColor)
            .padding(.horizontal, Design.Spacing.s3)
            .frame(minHeight: Design.Spacing.rowMin)
            .background(Capsule().fill(Color(uiColor: .tertiarySystemFill)))
    }
}

#Preview("Filter button and tokens") {
    VStack(alignment: .leading, spacing: Design.Spacing.s3) {
        MyDayFilterButton(chosen: 0, open: {}, clear: {})
        MyDayFilterButton(chosen: 2, open: {}, clear: {})
        MyDayFilterTokens(
            tokens: [
                .init(kind: .tag(UUID()), tagText: "#health"),
                .init(kind: .tag(UUID()), tagText: "#work"),
            ],
            summary: LocalizedStringResource("Due today with all selected tags", comment: "My Day: under the filter tokens when two or more tags are chosen and Match is All Tags."),
            remove: { _ in },
            openFilter: {}
        )
        MyDayFilterTokens(tokens: [.init(kind: .noTags, tagText: nil), .init(kind: .fromOthers, tagText: nil)], summary: nil, remove: { _ in }, openFilter: {})
    }
    .padding()
}
