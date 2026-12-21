import NudgeEngine
import SwiftUI

/// Now: the nudge cards with Done, Waiting for You (ticket 203), Coming Up (the next 7 days) and
/// the Last 24 Hours, from the engine's read-outs. They change as time passes with no change to the engine (a nudge fires,
/// an occurrence falls due or gives up), so the list is read again at the start of every minute.
struct NowTab: View {
    let state: ScreenState
    /// The reminders whose details are pushed, which the shell sets for the alarm's Open and a
    /// tap appends to.
    @Binding var path: [OpenedReminder]
    /// What previews show, since they have no app model.
    var preview: NowScreen?

    @Environment(AppModel.self) private var model: AppModel?

    var body: some View {
        NavigationStack(path: $path) {
            TabScreen(state: state) {
                TimelineView(.everyMinute) { context in
                    NowList(screen: screen, reach: model?.engine.reach, now: context.date) { reminderID in
                        model?.markDone(reminderID)
                    } accept: { reminderID in
                        model?.accept(reminderID) ?? false
                    } remove: { reminderID in
                        model?.delete(reminderID) ?? false
                    } openDetails: { reminderID in
                        path.append(OpenedReminder(id: reminderID))
                    }
                    .quietHoursHolding(model, at: context.date)
                }
            }
            .navigationTitle(Text(AppTab.now.title))
            .reminderDetailsDestination()
            .toolbar {
                ToolbarItem(placement: .primaryAction) { NewReminderButton() }
            }
        }
    }

    private var screen: NowScreen {
        model.map { NowScreen(engine: $0.engine, senders: $0.senders) } ?? preview ?? NowScreen()
    }
}

/// The sections, in the mockup's `viewNow` order. Waiting for You shows only with something in it.
private struct NowList: View {
    let screen: NowScreen
    /// What can still reach the person, for the permission banners under the subhead.
    let reach: Reach?
    let now: Date
    let markDone: (Reminder.ID) -> Void
    /// Starts a waiting copy, which nudges from then on. Returns whether it started.
    let accept: (Reminder.ID) -> Bool
    /// Remove on a Waiting for You row, once the person confirmed it. Returns whether it went.
    let remove: (Reminder.ID) -> Bool
    let openDetails: (Reminder.ID) -> Void

    /// A card Done was chosen on with VoiceOver, kept until VoiceOver moves on.
    @State private var held: HeldCard?

    var body: some View {
        let cards = screen.nudging(holding: held)
        List {
            Section {
                if cards.isEmpty {
                    EmptyRow(text: Text("**All clear.** Nothing needs you right now.", comment: "Now: the Nudging section when nothing is nudging."))
                } else {
                    ForEach(Array(cards.enumerated()), id: \.element.id) { index, card in
                        NudgeCardRow(card: card, now: now, markDone: { markDone(card.id) }, openDetails: { openDetails(card.id) }, isDoneHeld: heldBinding(for: card, at: index))
                    }
                }
            } header: {
                NowHeader(subhead: screen.subhead(on: now), reach: reach)
            }
            if !screen.waiting.isEmpty {
                Section {
                    ForEach(screen.waiting) { row in
                        WaitingRowView(row: row, accept: { accept(row.id) }, remove: { remove(row.id) }, openDetails: { openDetails(row.id) })
                    }
                } header: {
                    Text("Waiting for You", comment: "Now: section header for reminders someone sent that wait for the person to accept them (Ask me first).")
                } footer: {
                    Text("These won't nudge you until you accept them.", comment: "Now: under the Waiting for You section.")
                        // The list puts the next header right under a footer; the mockup's
                        // `waitingSection` leaves a section's gap before Coming Up (#203's phone check).
                        .padding(.bottom, Design.Spacing.s4)
                }
            }
            Section {
                if screen.comingUp.isEmpty {
                    EmptyRow(text: Text("Nothing scheduled this week.", comment: "Now: the Coming Up section when nothing is due in the next 7 days."))
                } else {
                    ForEach(screen.comingUp) { row in ComingUpRowView(row: row) { openDetails(row.reminder.id) } }
                }
            } header: {
                ComingUpHeader()
            }
            Section {
                if screen.lastDay.isEmpty {
                    EmptyRow(text: Text("Nothing closed yet today.", comment: "Now: the Last 24 Hours section when no occurrence closed in that time."))
                } else {
                    ForEach(screen.lastDay) { row in ClosedRowView(row: row) { openDetails(row.reminder.id) } }
                }
            } header: {
                Text("Last 24 Hours", comment: "Now: section header for occurrences closed in the last 24 hours.")
            }
        }
    }

    private func heldBinding(for card: NudgeCard, at index: Int) -> Binding<Bool> {
        Binding {
            held?.card.id == card.id
        } set: { isHeld in
            if isHeld {
                held = HeldCard(card: card, index: index)
            } else if held?.card.id == card.id {
                held = nil
            }
        }
    }
}

/// A nudge card as a list row: drawn on its own background, with the mockup's 12 pt between
/// cards, and the trailing Done swipe action.
private struct NudgeCardRow: View {
    let card: NudgeCard
    let now: Date
    let markDone: () -> Void
    let openDetails: () -> Void
    let isDoneHeld: Binding<Bool>

    var body: some View {
        NudgeCardView(card: card, now: now, markDone: markDone, openDetails: openDetails, isDoneHeld: isDoneHeld)
            .listRowInsets(EdgeInsets(top: Design.Spacing.s3 / 2, leading: 0, bottom: Design.Spacing.s3 / 2, trailing: 0))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            // No full swipe, so a stray swipe can't mark it Done. Hidden from VoiceOver, which
            // has the card's own Done button (the mockup's `swipeable`).
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                SwipeDoneTile(
                    label: Text("Done", comment: "Nudge card's swipe action: marks the reminder Done and stops its nudges."),
                    action: markDone
                )
                .accessibilityHidden(true)
            }
    }
}

/// Today's date and what's nudging, then the Nudging heading, as the mockup's subhead and title-3
/// section header.
private struct NowHeader: View {
    let subhead: LocalizedStringResource
    let reach: Reach?

    var body: some View {
        VStack(alignment: .leading, spacing: Design.Spacing.s3) {
            Text(Self.styled(subhead))
                .subheadStyle()
                .notAHeading()
            // Between the subhead and Nudging, as the mockup's `viewNow` puts it.
            if let reach {
                PermissionBanners(reach: reach)
            }
            QuietHoursBannerView()
            Text("Nudging", comment: "Now: section header for the reminders nudging you now.")
                .font(.title3.bold())
                // The label color, as the mockup's big section header: a list header's own
                // style would turn `.primary` gray.
                .foregroundStyle(Color(uiColor: .label))
                // Without this, VoiceOver read the title as plain text (docs/accessibility.md,
                // VO4). Set on the title alone so the subhead and banners stay non-headings (#627).
                .accessibilityAddTraits(.isHeader)
        }
        .textCase(nil)
    }

    /// The subhead's bold count in red, "needs you now", as the mockup's `<strong>`.
    private static func styled(_ subhead: LocalizedStringResource) -> AttributedString {
        // String needed: styled, its bold count turned red.
        var text = AttributedString(localized: subhead)
        for run in text.runs where run.inlinePresentationIntent?.contains(.stronglyEmphasized) == true {
            text[run.range].foregroundColor = .negative
        }
        return text
    }
}

/// "Coming Up" with "Next 7 days" at the trailing edge, stacked at accessibility sizes.
private struct ComingUpHeader: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout())
        layout {
            Text("Coming Up", comment: "Now: section header for reminders due soon.")
            if !dynamicTypeSize.isAccessibilitySize { Spacer() }
            Text("Next 7 days", comment: "Now: how far ahead the Coming Up section looks.")
        }
    }
}

#if DEBUG
#Preview("Light") {
    NowTab(state: .ready, path: .constant([]), preview: .preview())
}

#Preview("Dark") {
    NowTab(state: .ready, path: .constant([]), preview: .preview())
        .preferredColorScheme(.dark)
}

#Preview("Largest text") {
    NowTab(state: .ready, path: .constant([]), preview: .preview())
        .environment(\.dynamicTypeSize, .accessibility5)
}

#Preview("Landscape", traits: .landscapeLeft) {
    NowTab(state: .ready, path: .constant([]), preview: .preview())
}

#Preview("Empty") {
    NowTab(state: .ready, path: .constant([]))
}
#endif
