import NudgeEngine
import SwiftUI

/// The New and Edit Reminder form, as the mockup's sheet: Title, Notes and Tags; Starts and
/// Repeat; Strength; Pace; Break Through Focus and its Sound row (#230). While the reminder is
/// Nudging the schedule fields are disabled, each with a `lock`, under a note that says why
/// (ticket 13). Save goes through the app model; without one (previews) it is disabled.
struct ReminderFormSheet: View {
    @Bindable var form: ReminderForm
    @Environment(AppModel.self) private var model: AppModel?
    @Environment(\.dismiss) private var dismiss
    /// The pages pushed over the form.
    @State private var pages: [ReminderFormPage] = []
    /// Whether the Custom repeat sheet is open over the form (#284).
    @State private var isShowingCustomRepeat = false
    /// Whether Send To's Invite Someone New is under way (ticket 198).
    @State private var isInviting = false

    var body: some View {
        NavigationStack(path: $pages) {
            Form {
                if form.isEditing { EditNoteSection(isLocked: !form.lockedFields.isEmpty, senderName: form.senderName, sendsAlarms: form.sendsAlarms) }
                WhatSection(form: form)
                if form.offersSendTo { SendToSection(form: form, isInviting: $isInviting) }
                ScheduleSection(form: form, isShowingCustomRepeat: $isShowingCustomRepeat)
                StrengthSection(form: form)
                PaceSection(form: form)
                BreakThroughFocusSection(form: form)
                HowItNudgesSection(howItNudges: form.howItNudges)
            }
            .scrollDismissesKeyboard(.interactively)
            .centeredInReadableColumn()
            // A received reminder's fields are locked because its sender owns them (ticket 200).
            .environment(\.lockHint, form.isContentLocked ? LockNote.senderHint(sendsAlarms: form.sendsAlarms) : LockNote.hint)
            .navigationTitle(form.isEditing
                ? Text("Edit Reminder", comment: "Title of the form that edits a reminder.")
                : Text("New Reminder", comment: "Title of the form that makes a reminder."))
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: ReminderFormPage.self) { page in
                switch page {
                case .tags: TagsPage(form: form)
                case .sendTo: SendToPage(form: form, isInviting: $isInviting) { if model != nil { pages.append(.pro) } }
                case .pro: model.map { ProScreen(pro: $0.pro) }
                case .sound: AlarmSoundPicker(title: Text(SoundRow.title), sound: $form.alarmSound)
                }
            }
            .toolbar { toolbar }
            // A sheet over the form, as Apple's Reminders shows Custom on iOS 27 (#284). Its
            // changes are the form's as they're made, so a swipe down keeps them, as Apply does.
            .sheet(isPresented: $isShowingCustomRepeat) {
                NavigationStack {
                    CustomRepeatPage(form: form)
                }
            }
        }
        .inviteFlow(sharing: form.sharing, isPresented: $isInviting)
        .alert(
            Text("Couldn't Send the Reminder", comment: "The reminder form: title of the message shown when Add couldn't send the reminder to the people chosen in Send To, or Save couldn't keep a change to a reminder already sent."),
            isPresented: $form.isShowingCouldntSend
        ) {
            Button {
            } label: {
                Text("OK", comment: "The reminder form: dismisses the message that the reminder couldn't be sent.")
            }
        } message: {
            if let pause = form.couldntSendPause {
                Text(pause.couldntSendText)
            } else {
                Text("Nothing was sent. Try again.", comment: "The reminder form: under Couldn't Send the Reminder.")
            }
        }
        .alert(
            Text("This Reminder Was Deleted", comment: "The Edit Reminder form of a reminder this person sent: title of the message shown when Save finds it was deleted while the form was open."),
            isPresented: $form.isShowingDeletedMeanwhile
        ) {
            Button {
                dismiss()
            } label: {
                Text("OK", comment: "The Edit Reminder form: closes the form of a sent reminder that was deleted while it was open.")
            }
        } message: {
            Text("It was deleted while you were editing it, so there's nothing to save.", comment: "The Edit Reminder form: under This Reminder Was Deleted.")
        }
        // On the stack, not its root: the root is covered by the Tags page and the Custom sheet,
        // which lock too when the reminder falls due while they're open.
        .task { await form.keepTheLockCurrent() }
        // The footer's message, spoken as it appears: VoiceOver is on the field that caused it.
        .speaksAsItChanges(form.saveBlock, sentence: \.message)
        // A swipe down mustn't lose changes; Cancel asks first instead.
        .interactiveDismissDisabled(form.hasChanges)
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            DiscardingCancelButton(hasChanges: form.hasChanges)
        }
        ToolbarItem(placement: .confirmationAction) {
            let name = form.isEditing
                ? Text("Save", comment: "The Edit Reminder form's confirm button (a checkmark).")
                : Text("Add", comment: "The New Reminder form's confirm button (a checkmark).")
            Button(role: .confirm) {
                guard let model else { return }
                if form.save(to: model) {
                    dismiss()
                } else if form.needsProToSend {
                    // Sending needs Pro (#540): the Pro screen says why.
                    form.needsProToSend = false
                    pages.append(.pro)
                }
            } label: {
                Label {
                    name
                } icon: {
                    Image(systemName: "checkmark")
                }
            }
            .disabled(model == nil || form.saveBlock != nil)
            .dimmedBecause(form.saveBlock?.message, label: name)
        }
    }
}

/// The pages the form pushes. Custom is a sheet over the form instead (#284).
enum ReminderFormPage: Hashable {
    case tags
    case sendTo
    /// The alarm sound picker, for this reminder (#230).
    case sound
    /// The Pro screen (#540): from a Connection on Send To without Pro, or an Add or Save that
    /// would send without it.
    case pro
}

/// The note at the top of the Edit form: who owns a received reminder (ticket 200), why the
/// schedule is locked, or when changes apply.
private struct EditNoteSection: View {
    let isLocked: Bool
    /// A received reminder's sender, or `nil` for the person's own.
    let senderName: LocalizedStringResource?
    /// Whether the reminder sends alarms, so a received one's note says its sound can be chosen
    /// (#230). Two whole sentences, not a joined fragment (#223's review).
    let sendsAlarms: Bool

    var body: some View {
        Section {
        } header: {
            Group {
                if let senderName {
                    Label {
                        if sendsAlarms {
                            Text("**\(senderName) owns this reminder.** You can add or remove your own tags and choose its alarm sound. Its title, notes, schedule, strength and pace stay as \(senderName) set them.",
                                 comment: "Top of the Edit Reminder form of a received reminder that rings alarms, whose sender owns everything but the tags and the alarm sound. Both placeholders are the sender's name.")
                        } else {
                            Text("**\(senderName) owns this reminder.** You can add or remove your own tags. Its title, notes, schedule, strength and pace stay as \(senderName) set them.",
                                 comment: "Top of the Edit Reminder form of a received reminder that never rings, whose sender owns everything but the tags. Both placeholders are the sender's name.")
                        }
                    } icon: {
                        LockGlyph()
                    }
                } else if isLocked {
                    Label {
                        Text("**Nudging now.** Start, repeat, strength, pace and Break Through Focus are locked while it's nudging. Mark it Done or pause it to change them. A new title shows from the next nudge.",
                             comment: "Top of the Edit Reminder form while the reminder is nudging: why five fields are locked.")
                    } icon: {
                        LockGlyph()
                    }
                } else {
                    Text("A new schedule applies from the next time it's due. A new strength, pace or Break Through Focus setting applies from the next nudge.",
                         comment: "Top of the Edit Reminder form when the reminder isn't nudging: when changes apply.")
                }
            }
            .font(.footnote)
            .foregroundStyle(Color(uiColor: .secondaryLabel))
            .textCase(nil)
            .notAHeading()
        }
    }
}

/// Title, Notes and Tags, which stay editable while nudging.
private struct WhatSection: View {
    @Bindable var form: ReminderForm
    @FocusState private var isTitleFocused: Bool

    var body: some View {
        Section {
            if form.isContentLocked {
                OwnedText(text: form.title, label: Text("Title", comment: "The reminder form's title field, which must be filled in."))
                if !form.notes.isEmpty {
                    OwnedText(text: form.notes, label: Text("Notes", comment: "The reminder form's notes field."))
                }
            } else {
                editableFields
            }
            // A sent reminder has no tags (ticket 198).
            if form.showsTags { tagsRow }
        } footer: {
            VStack(alignment: .leading, spacing: Design.Spacing.s1) {
                if form.saveBlock == .noTitle {
                    Text(ReminderForm.SaveBlock.noTitle.message)
                        .foregroundStyle(Color.negative)
                }
                Text("Notes and tags stay in the app. Notifications and alarms show the title, not these.",
                     comment: "Under the reminder form's Title, Notes and Tags.")
            }
        }
        .onAppear {
            // A new reminder starts at its title, as the mockup's sheet does.
            if form.title.isEmpty { isTitleFocused = true }
        }
    }

    @ViewBuilder private var editableFields: some View {
        TextField(text: $form.title, axis: .vertical) {
            Text("Title", comment: "The reminder form's title field, which must be filled in.")
        }
        .focused($isTitleFocused)
        .submitLabel(.done)
        // A vertical field takes Return as a new line. Return at the end ends editing instead,
        // as the mockup's "done" key; the form saves any pasted line breaks as spaces.
        .onChange(of: form.title) { _, title in
            guard title.last?.isNewline == true else { return }
            form.title.removeLast()
            isTitleFocused = false
        }
        TextField(text: $form.notes, axis: .vertical) {
            Text("Notes", comment: "The reminder form's notes field.")
        }
        .lineLimit(3...)
    }

    private var tagsRow: some View {
        let label = Text("Tags", comment: "The reminder form's row that opens the Tags page.")
        return NavigationLink(value: ReminderFormPage.tags) {
            LabeledContent {
                if let tags = form.chosenTagsText {
                    // The person's own tag names, never translated.
                    Text(verbatim: tags)
                } else {
                    Text("None", comment: "The reminder form's Tags row when no tag is chosen.")
                }
            } label: {
                label
            }
        }
        // On a received reminder's Edit form "Tap Tags" did nothing although the row is named Tags
        // (#267's Voice Control check), so the label is also its input label (#649).
        .accessibilityInputLabels([label])
    }
}

/// A received reminder's title or notes on its form (ticket 200): the sender's words as plain
/// text, as the mockup's read-only fields show them, never a field to type in. VoiceOver reads its
/// label, the words and why they can't change.
private struct OwnedText: View {
    let text: String
    let label: Text
    @Environment(\.lockHint) private var lockHint

    var body: some View {
        Text(verbatim: text)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityLabel(label)
            .accessibilityValue(Text(verbatim: text))
            .accessibilityHint(Text(lockHint))
    }
}

/// Starts and Repeat, locked while nudging.
private struct ScheduleSection: View {
    @Bindable var form: ReminderForm
    @Binding var isShowingCustomRepeat: Bool

    var body: some View {
        let locked = form.lockedFields
        Section {
            let starts = Text("Starts", comment: "The reminder form's start date and time.")
            if locked.contains(.dueTime) {
                // Plain text, as the other locked rows are: a disabled date picker's VoiceOver
                // element is its label alone, which never reads the lock's hint (ticket 200's
                // device check).
                LockedValueRow(label: starts, value: Text(form.dueTime, format: .dateTime.month(.abbreviated).day().year().hour().minute()))
            } else {
                DatePicker(selection: $form.dueTime) { starts }
            }
            RepeatRow(form: form, isLocked: locked.contains(.repeatRule), isShowingCustomRepeat: $isShowingCustomRepeat)
            if form.showsEndRepeat {
                EndRepeatRows(form: form, isLocked: locked.contains(.repeatRule))
            }
        } footer: {
            VStack(alignment: .leading, spacing: Design.Spacing.s1) {
                if form.saveBlock == .pastTime {
                    Text(ReminderForm.SaveBlock.pastTime.message)
                        .foregroundStyle(Color.negative)
                }
                // Only ever ends before it starts, or no times left.
                if let block = form.repeatBlock {
                    Text(block.message)
                        .foregroundStyle(Color.negative)
                }
                // Always, end included, even with the Custom row, which leaves the end out (#287).
                RepeatSummarySentence(summary: form.repeatSummary)
            }
        }
    }
}

/// The Repeat row: a pop-up menu of Never, the presets, a divider and Custom, as in Apple's
/// Reminders. A choice is the form's repeat at once (#283). Locked while nudging, it is plain
/// text, as the form's other locked rows are.
///
/// Only the value is a control, so Voice Control is given the row's label as its menu's first
/// name, then the value (#645). End Repeat's menu is named the same way.
private struct RepeatRow: View {
    let form: ReminderForm
    let isLocked: Bool
    @Binding var isShowingCustomRepeat: Bool

    var body: some View {
        let value = form.repeatPreset.map { Text($0.title) }
            ?? Text("Custom", comment: "The reminder form's Repeat row when the repeat is a custom rule.")
        let label = Text("Repeat", comment: "The reminder form's Repeat row, which opens a menu of repeats.")
        if isLocked {
            LockedValueRow(label: label, value: value)
        } else {
            LabeledContent {
                Menu {
                    ForEach(RepeatPreset.allCases, id: \.self) { preset in
                        RepeatMenuItem(title: Text(preset.title), isChecked: form.repeatPreset == preset) {
                            form.repeatPreset = preset
                        }
                    }
                    Divider()
                    RepeatMenuItem(title: Text("Custom", comment: "The Repeat menu's last item: a custom repeat."),
                                   isChecked: form.isCustomRepeat) {
                        form.chooseCustomRepeat()
                    }
                } label: {
                    value
                }
                .accessibilityInputLabels([label, value])
            } label: {
                label
            }
        }
        if form.isCustomRepeat {
            CustomRepeatRow(form: form, isLocked: isLocked, isShowingCustomRepeat: $isShowingCustomRepeat)
        }
    }
}

/// End Repeat, under Repeat and the Custom row, for every repeat but Never (#287): a pop-up menu of
/// Never, After and On Date, as in Apple's Reminders (which has Never and On Date). After adds a
/// stepper row; On Date adds End Date, whose date button opens a calendar no earlier than the start.
/// A choice is the form's at once. Locked while nudging, each row is plain text with the lock.
private struct EndRepeatRows: View {
    @Bindable var form: ReminderForm
    let isLocked: Bool

    private static let endings: [RepeatEnd.Ending] = [.never, .afterCount, .onDate]

    var body: some View {
        let value = Text(form.repeatEnd.ending.title)
        let label = Text("End Repeat", comment: "The reminder form's row under Repeat, which opens a menu of when the repeat ends.")
        if isLocked {
            LockedValueRow(label: label, value: value)
        } else {
            LabeledContent {
                Menu {
                    ForEach(Self.endings, id: \.self) { ending in
                        RepeatMenuItem(title: Text(ending.title), isChecked: form.repeatEnd.ending == ending) {
                            form.repeatEnd.ending = ending
                        }
                    }
                } label: {
                    value
                }
                .accessibilityInputLabels([label, value])
            } label: {
                label
            }
        }
        switch form.repeatEnd.ending {
        case .never:
            EmptyView()
        case .afterCount:
            LockableStepper(value: $form.repeatEnd.count, range: RepeatEnd.counts, isLocked: isLocked,
                            label: Text("After \(form.repeatEnd.count) times", comment: "The reminder form's stepper under End Repeat: how many times the reminder falls due before it ends."))
        case .onDate:
            // No earlier than the start. An end date already before it (the start moved later)
            // stays in range, or the picker would show the start in its place while the rule kept
            // the old date (device check, ticket 25); the reason under Starts says why.
            let startDay = Calendar.autoupdatingCurrent.startOfDay(for: form.dueTime)
            let endDate = Text("End Date", comment: "The reminder form's row under End Repeat: the last day the repeat can fall due.")
            if isLocked {
                // Plain text, as Starts is when locked, so VoiceOver reads the lock's hint.
                LockedValueRow(label: endDate, value: Text(form.repeatEnd.endDate, format: .dateTime.month(.abbreviated).day().year()))
            } else {
                DatePicker(selection: $form.repeatEnd.endDate, in: min(startDay, form.repeatEnd.endDate)..., displayedComponents: .date) { endDate }
            }
        }
    }
}

extension RepeatEnd.Ending {
    var title: LocalizedStringResource {
        switch self {
        case .never: LocalizedStringResource("Never", comment: "The reminder form's End Repeat choice: the repeat never ends.")
        case .afterCount: LocalizedStringResource("After", comment: "The reminder form's End Repeat choice: the repeat ends after a number of times.")
        case .onDate: LocalizedStringResource("On Date", comment: "The reminder form's End Repeat choice: the repeat ends on a date.")
        }
    }
}

/// An item of the Repeat or End Repeat menu, checked when it is the current choice. VoiceOver
/// reads it as selected, so the checkmark isn't the only signal.
private struct RepeatMenuItem: View {
    let title: Text
    let isChecked: Bool
    let choose: () -> Void

    var body: some View {
        Button(action: choose) {
            if isChecked {
                Label { title } icon: { Image(systemName: "checkmark") }
            } else {
                title
            }
        }
        .accessibilityAddTraits(isChecked ? .isSelected : [])
    }
}

/// Below Repeat once Custom is chosen: the repeat written out without its end, which End Repeat
/// says (#287), and with no "Custom" label (Repeat already says it). It opens the Custom repeat
/// sheet (#284), with a chevron as the Settings rows draw it. Locked while nudging, it is the same
/// text with the `lock` and no chevron.
private struct CustomRepeatRow: View {
    let form: ReminderForm
    let isLocked: Bool
    @Binding var isShowingCustomRepeat: Bool

    var body: some View {
        let summary = Text(form.repeatPatternSummary)
        if isLocked {
            LockableLabel(isLocked: true) { summary }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
                .lockedWhileNudging(true)
        } else {
            Button {
                isShowingCustomRepeat = true
            } label: {
                HStack {
                    summary
                        .foregroundStyle(Color(uiColor: .label))
                    Spacer()
                    Image(systemName: "chevron.forward")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color(uiColor: .tertiaryLabel))
                        .accessibilityHidden(true)
                }
            }
            .rowPressHighlight()
            .accessibilityHint(Text("Opens the custom repeat.", comment: "VoiceOver hint on the reminder form's row that writes out a custom repeat: it opens the Custom repeat sheet."))
        }
    }
}

/// Gentle, Firm or Relentless, locked while nudging.
private struct StrengthSection: View {
    @Bindable var form: ReminderForm

    var body: some View {
        SegmentedChoiceSection(
            label: Text("Strength", comment: "The reminder form's strength choice: Gentle, Firm or Relentless."),
            selection: $form.strength,
            selectedTitle: Text(form.strength.title),
            isLocked: form.lockedFields.contains(.strength)
        ) {
            ForEach(Strength.formOrder, id: \.self) { strength in
                Text(strength.title).tag(strength)
            }
        } footer: {
            VStack(alignment: .leading, spacing: Design.Spacing.s1) {
                form.strengthBlurb.text
                Text("Gives up after \(GiveUpLimit.shipped.nudgeCount) nudges or \(GiveUpLimit.shipped.spanText), whichever comes first.",
                     comment: "Under the reminder form's strength. 1: the give-up limit's nudge count. 2: its span, such as \"24 hours\".")
            }
        }
    }
}

/// The form's Pace and Every, locked while nudging, with the line under Pace.
private struct PaceSection: View {
    @Bindable var form: ReminderForm

    var body: some View {
        PaceControlsSection(choice: $form.paceChoice, wait: $form.consistentWait, isLocked: form.lockedFields.contains(.pace)) {
            form.paceBlurb.text
        }
    }
}

/// The Break Through Focus switch, locked while nudging. Relentless shows it on and dimmed, with
/// a footnote saying why (spec stories 30 and 45). Under it, while the reminder sends alarms, the
/// Sound row (#230), never locked, with its own line in the footer.
private struct BreakThroughFocusSection: View {
    @Bindable var form: ReminderForm

    var body: some View {
        let isLocked = form.lockedFields.contains(.breakThroughFocus)
        Section {
            Toggle(isOn: $form.breaksThroughFocus) {
                LockableLabel(isLocked: isLocked) {
                    Text("Break Through Focus", comment: "The reminder form's switch: whether its nudges get through a Focus.")
                }
            }
            .disabled(form.isBreakThroughFocusFixed)
            .lockedWhileNudging(isLocked)
            // Voice Control didn't flip this switch for its full title, set as a name or not, but
            // does for its first two words, so both are names, the title first (#646, checked on
            // the iPhone).
            .accessibilityInputLabels([
                Text("Break Through Focus", comment: "The reminder form's switch: whether its nudges get through a Focus."),
                Text("Break Through", comment: "A shorter Voice Control name for the Break Through Focus switch: the start of its title, in the words the title uses."),
            ])
            if form.showsSound { SoundRow(sound: form.alarmSound) }
        } footer: {
            VStack(alignment: .leading, spacing: Design.Spacing.s1) {
                switchFooter
                if form.showsSound { AlarmSoundFooter.text }
            }
        }
    }

    @ViewBuilder private var switchFooter: some View {
        switch (form.breaksThroughFocus, form.strength) {
        case _ where form.isBreakThroughFocusFixed:
            Text("Relentless always rings, so it always breaks through a Focus.",
                 comment: "Under Break Through Focus when the strength is Relentless, which shows the switch on and dimmed.")
        case (true, .gentle):
            Text("High nudges are Time Sensitive, so a Focus can't hold them. Gentle never reaches Urgent, so it never rings.",
                 comment: "Under Break Through Focus when it's on and the strength is Gentle.")
        case (true, _):
            Text("High nudges are Time Sensitive and Urgent nudges ring as alarms, so a Focus can't hold them.",
                 comment: "Under Break Through Focus when it's on and the strength is Firm.")
        case (false, _):
            Text("Every nudge is an ordinary notification, which a Focus can hold. Nothing rings.",
                 comment: "Under Break Through Focus when it's off.")
        }
    }
}

/// The form's Sound row (#230): the reminder's alarm sound by name, opening the picker. As the
/// Tags row draws it. Not private: How Alarm Sounds Work's tests check the sheet names the row
/// by this title.
struct SoundRow: View {
    let sound: AlarmSound

    /// The row's title, and the picker page's.
    nonisolated static let title = LocalizedStringResource("Sound", comment: "The reminder form's row that opens the alarm sound list, and that page's title. Beside the row, the sound chosen, such as \"Chime\".")

    var body: some View {
        NavigationLink(value: ReminderFormPage.sound) {
            LabeledContent {
                Text(sound.title)
            } label: {
                Text(Self.title)
            }
        }
    }
}

/// DESIGN.md's `lock`, always beside its reason as text, so VoiceOver skips it.
struct LockGlyph: View {
    var body: some View {
        Image(systemName: "lock")
            .foregroundStyle(Color(uiColor: .secondaryLabel))
            .accessibilityHidden(true)
    }
}

extension View {
    /// The mockup's segmented control, which becomes a menu at accessibility sizes so the names
    /// aren't cut short: Strength, Pace, and the Custom page's Frequency.
    @ViewBuilder
    func segmentedPickerStyle(isMenu: Bool) -> some View {
        if isMenu {
            pickerStyle(.menu)
        } else {
            pickerStyle(.segmented)
        }
    }

    /// Disables a field that is locked while nudging, or because its sender owns it (the name is
    /// older than received reminders), and gives it
    /// the reason (`lockHint`) as its VoiceOver hint, so the reason isn't only the dimmed look and
    /// the glyph.
    func lockedWhileNudging(_ isLocked: Bool) -> some View {
        modifier(LockedFieldModifier(isLocked: isLocked))
    }
}

/// `lockedWhileNudging`'s modifier, which reads the reason from the environment.
private struct LockedFieldModifier: ViewModifier {
    let isLocked: Bool
    @Environment(\.lockHint) private var lockHint

    func body(content: Content) -> some View {
        content
            .disabled(isLocked)
            .accessibilityHint(Text(lockHint), isEnabled: isLocked)
    }
}

extension EnvironmentValues {
    /// Why the form's locked fields are locked, as their VoiceOver hint: nudging (`LockNote.hint`),
    /// or a received reminder's sender owns them (`LockNote.senderHint(sendsAlarms:)`, ticket 200).
    @Entry var lockHint = LockNote.hint
}

/// Why a Nudging reminder's schedule is locked (ticket 13).
enum LockNote {
    /// The form's top note, for the Custom page. A separate catalog string from the note because
    /// it can't carry the bold.
    static let note = LocalizedStringResource(
        "Nudging now. Start, repeat, strength, pace and Break Through Focus are locked while it's nudging. Mark it Done or pause it to change them. A new title shows from the next nudge.",
        comment: "Top of the Custom page when the reminder started nudging while they were open: the note at the top of the Edit Reminder form, without its bold."
    )

    /// The reason on each locked field, kept brief because VoiceOver reads it after every one
    /// (ticket 08's VoiceOver check). The form's top note gives the rest.
    static let hint = LocalizedStringResource(
        "Locked while it's nudging. Mark it Done or pause it to change it.",
        comment: "VoiceOver hint on each field of the Edit Reminder form that is locked while the reminder is nudging."
    )

    /// The reason on each field of a received reminder's form (ticket 200), brief for the same reason.
    /// One that rings has a Sound row too, which the person can change (#230).
    static func senderHint(sendsAlarms: Bool) -> LocalizedStringResource {
        if sendsAlarms {
            LocalizedStringResource(
                "Its sender owns this. You can change only its tags and alarm sound.",
                comment: "VoiceOver hint on each field of a received reminder's Edit Reminder form, which only its sender can change, when the reminder rings alarms and so has a Sound row."
            )
        } else {
            LocalizedStringResource(
                "Its sender owns this. You can change only its tags.",
                comment: "VoiceOver hint on each field of a received reminder's Edit Reminder form, which only its sender can change."
            )
        }
    }
}

extension Strength {
    /// In the form's order, gentlest first.
    static let formOrder: [Strength] = [.gentle, .firm, .relentless]

    var title: LocalizedStringResource {
        switch self {
        case .gentle: LocalizedStringResource("Gentle", comment: "Strength name, in the form and the Reminders and Filter Sent sheets: the reminder nudges gently.")
        case .firm: LocalizedStringResource("Firm", comment: "Strength name, in the form and the Reminders and Filter Sent sheets.")
        case .relentless: LocalizedStringResource("Relentless", comment: "Strength name, in the form and the Reminders and Filter Sent sheets: the reminder nudges hardest.")
        }
    }
}

extension GiveUpLimit {
    /// The span in words, such as "24 hours", in the app's language.
    var spanText: LocalizedStringResource {
        .alone(Duration.seconds(span), format: .units(allowed: [.hours], width: .wide))
    }
}

/// A repeat summary as a sentence: the footer under Starts, Repeat and End Repeat.
struct RepeatSummarySentence: View {
    let summary: LocalizedStringResource

    var body: some View {
        Text("\(summary).", comment: "A repeat summary as a sentence, under the reminder form's Starts. The placeholder is the engine's summary, such as \"Every 3 days at 9:00 AM\".")
    }
}

#if DEBUG
#Preview("New") {
    ReminderFormSheet(form: .preview())
}

#Preview("New, dark") {
    ReminderFormSheet(form: .preview())
        .preferredColorScheme(.dark)
}

#Preview("Locked, largest text") {
    ReminderFormSheet(form: .previewNudging())
        .environment(\.dynamicTypeSize, .accessibility5)
}

#Preview("Received") {
    ReminderFormSheet(form: .previewReceived())
}

#Preview("Received, largest text") {
    ReminderFormSheet(form: .previewReceived())
        .environment(\.dynamicTypeSize, .accessibility5)
}

#Preview("Locked") {
    ReminderFormSheet(form: .previewNudging())
}
#endif
