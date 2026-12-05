import Foundation
import NudgeEngine
import Testing
@testable import NudgeInator

/// The My Day tab through `MyDayScreen`, what it draws, read from the real app model (in-memory
/// store, real adapters over the fakes) on ticket 16's fixture. Tests assert on the counts, the
/// rows and their text. Layout, the swipe, VoiceOver, the filter sheet and Dynamic Type are
/// screenshot and device checks.
@MainActor
struct MyDayScreenTests {
    let clock = FakeClock(now: NewYork.local(2026, 10, 16, 6))
    let center = FakeNotificationCenter()
    let manager = FakeAlarmManager()
    /// The day after ticket 16's day, for the screen on another day (#374).
    let tomorrow = CalendarDay(year: 2026, month: 10, day: 17)

    func launchedModel() async throws -> AppModel {
        let store = try ReminderStore(location: .inMemory)
        let model = AppModel(
            clock: clock,
            openStore: { store },
            notifications: NotificationAdapter(center: center, clock: clock),
            alarms: AlarmAdapter(manager: manager, clock: clock),
            doneQueue: .temporary,
            pro: .free,
            timeZone: NewYork.timeZone
        )
        await model.launch()
        return model
    }

    /// Ticket 16's day, at 13:00 on Friday 16 October. Meds and the dog were Done in the morning,
    /// the stand-up gave up, the stretch break was paused while nudging, Alex is nudging, Grandma
    /// is paused before her due time, and three are still to come. The dentist is tomorrow.
    struct Day {
        let model: AppModel
        let home: Tag, health: Tag, work: Tag
        let meds: Reminder, dog: Reminder, standUp: Reminder, stretch: Reminder, alex: Reminder
        let status: Reminder, grandma: Reminder, plants: Reminder, bins: Reminder, dentist: Reminder
    }

    func dayAtOnePM() async throws -> Day {
        let model = try await launchedModel()
        let home = try #require(try model.createTag(named: "home"))
        let health = try #require(try model.createTag(named: "health"))
        let work = try #require(try model.createTag(named: "work"))
        func at(_ hour: Int, _ minute: Int = 0) -> Date { NewYork.local(2026, 10, 16, hour, minute) }
        let meds = Reminder(title: "Morning meds", tagIDs: [health.id], dueTime: NewYork.local(2026, 10, 1, 6, 30), repeatRule: .everyDay, strength: .gentle)
        let dog = Reminder(title: "Walk the dog", tagIDs: [home.id], dueTime: NewYork.local(2026, 10, 1, 7), repeatRule: .everyDay, strength: .gentle)
        let standUp = Reminder(title: "Team stand-up", tagIDs: [work.id], dueTime: at(9, 30), strength: .relentless)
        let stretch = Reminder(title: "Stretch break", tagIDs: [health.id, work.id], dueTime: NewYork.local(2026, 10, 1, 10), repeatRule: .everyDay, strength: .firm)
        let alex = Reminder(title: "Reply to Alex", dueTime: at(12, 30), strength: .firm)
        let status = Reminder(title: "Send the status update", tagIDs: [work.id], dueTime: at(16, 30), strength: .gentle)
        let grandma = Reminder(title: "Call Grandma", dueTime: NewYork.local(2026, 10, 2, 17), repeatRule: .everyDay, strength: .gentle)
        let plants = Reminder(title: "Water the plants", tagIDs: [home.id], dueTime: at(18), strength: .gentle)
        let bins = Reminder(title: "Take the bins out", tagIDs: [home.id], dueTime: at(20), strength: .firm)
        let dentist = Reminder(title: "Dentist appointment", tagIDs: [health.id], dueTime: NewYork.local(2026, 10, 17, 13, 15), strength: .firm)
        for reminder in [bins, plants, grandma, status, alex, stretch, standUp, dog, meds, dentist] { model.add(reminder) }
        clock.now = at(7, 4)
        model.markDone(meds.id)
        clock.now = at(7, 18)
        model.markDone(dog.id)
        clock.now = at(10, 10)
        model.pause(stretch.id)
        clock.now = at(13)
        model.pause(grandma.id)
        await model.appOpened()
        await model.waitUntilApplied()
        return Day(model: model, home: home, health: health, work: work, meds: meds, dog: dog, standUp: standUp,
                   stretch: stretch, alex: alex, status: status, grandma: grandma, plants: plants, bins: bins, dentist: dentist)
    }

    @Test func theCountsAreTicket16sAndSkippedAndPausedAreInNone() async throws {
        let day = try await dayAtOnePM()

        let screen = MyDayScreen(engine: day.model.engine, filter: MyDayFilter(), now: clock.now)

        #expect(screen.counts.map(\.number) == [2, 1, 1, 3])
    }

    @Test func theRowsAreTodaysOccurrencesInTimeOrderWithTheirTimes() async throws {
        let day = try await dayAtOnePM()

        let screen = MyDayScreen(engine: day.model.engine, filter: MyDayFilter(), now: clock.now)

        #expect(screen.items.map(\.title) == [
            "Morning meds", "Walk the dog", "Team stand-up", "Stretch break", "Reply to Alex",
            "Send the status update", "Call Grandma", "Water the plants", "Take the bins out",
        ])
        #expect(screen.items.map(\.time.english) == ["6:30\u{202F}AM", "7:00\u{202F}AM", "9:30\u{202F}AM", "10:00\u{202F}AM", "12:30\u{202F}PM", "4:30\u{202F}PM", "5:00\u{202F}PM", "6:00\u{202F}PM", "8:00\u{202F}PM"])
    }

    /// The mockup's `note`: how a closed occurrence closed, as Last 24 Hours words it, and for
    /// a Done one when and after how many nudges (ticket 16). The meds, due 6:30 and Gentle, sent
    /// one nudge before they were Done at 7:04.
    @Test func aClosedRowSaysHowItClosed() async throws {
        let day = try await dayAtOnePM()
        let screen = MyDayScreen(engine: day.model.engine, filter: MyDayFilter(), now: clock.now)

        func note(_ reminder: Reminder) throws -> String {
            plain(try #require(screen.items.first { $0.reminder.id == reminder.id }).note(at: clock.now))
        }

        let meds = try note(day.meds)
        #expect(meds == "Done at 7:04\u{202F}AM after 1 nudge")
        #expect(try note(day.standUp) == "Missed: gave up after the limit")
        #expect(try note(day.stretch) == "Skipped: the reminder was paused")
    }

    /// Alex is Firm, due 12:30: nudge 1 at 12:30 and 2 at 13:00 have gone, 3 is at 13:15.
    @Test func anOpenRowSaysWhatIsNudgingOrComingAndAPausedOneThatItWillBeSkipped() async throws {
        let day = try await dayAtOnePM()
        let screen = MyDayScreen(engine: day.model.engine, filter: MyDayFilter(), now: clock.now)

        func note(_ reminder: Reminder) throws -> String {
            plain(try #require(screen.items.first { $0.reminder.id == reminder.id }).note(at: clock.now))
        }

        #expect(try note(day.alex) == "Nudging · 2 nudges · next 1:15\u{202F}PM")
        #expect(try note(day.grandma) == "Paused: this one will be skipped")
        let status = try note(day.status)
        // 3 h 30 min away: Foundation's relative formatter drops the half hour where the mockup rounds.
        #expect(status == "in 3 hr.")
    }

    /// Only the stretch break has both #health and #work; four have one of them; Alex and Grandma
    /// have no tags. The counts follow the filter: Match Any #health #work has Done 1 (the meds),
    /// Missed 1 (the stand-up) and Left 1 (the status update).
    @Test func matchAllAnyAndNoTagsGiveDifferentRowsAndCounts() async throws {
        let day = try await dayAtOnePM()
        func titles(_ filter: MyDayFilter) -> [String] {
            MyDayScreen(engine: day.model.engine, filter: filter, now: clock.now).items.map(\.title)
        }
        var all = MyDayFilter()
        all.toggle(day.health.id)
        all.toggle(day.work.id)
        var any = all
        any.match = .any
        var none = MyDayFilter()
        none.toggleNoTags()

        #expect(titles(all) == ["Stretch break"])
        #expect(titles(any) == ["Morning meds", "Team stand-up", "Stretch break", "Send the status update"])
        #expect(titles(none) == ["Reply to Alex", "Call Grandma"])
        #expect(MyDayScreen(engine: day.model.engine, filter: any, now: clock.now).counts.map(\.number) == [1, 0, 1, 1])
    }

    @Test func tappingMissedListsOnlyMissedRowsAndTappingItAgainListsAll() async throws {
        let day = try await dayAtOnePM()
        var filter = MyDayFilter()

        filter.tap(.missed)
        let missed = MyDayScreen(engine: day.model.engine, filter: filter, now: clock.now)
        #expect(missed.items.map(\.title) == ["Team stand-up"])
        // The counts cover every item the tag filter lets through, not just the chosen count.
        #expect(missed.counts.map(\.number) == [2, 1, 1, 3])

        filter.tap(.missed)
        #expect(MyDayScreen(engine: day.model.engine, filter: filter, now: clock.now).items.count == 9)
    }

    @Test func onlyANudgingRowOffersDoneAndDoneClosesItAsDone() async throws {
        let day = try await dayAtOnePM()
        let screen = MyDayScreen(engine: day.model.engine, filter: MyDayFilter(), now: clock.now)
        #expect(screen.items.filter(\.offersDone).map(\.title) == ["Reply to Alex"])

        let alex = try #require(screen.items.first(where: { $0.offersDone }))
        day.model.markDone(alex.reminder.id)
        await day.model.waitUntilApplied()

        let after = MyDayScreen(engine: day.model.engine, filter: MyDayFilter(), now: clock.now)
        #expect(after.items.filter(\.offersDone).isEmpty)
        #expect(after.counts.map(\.number) == [3, 0, 1, 3])
        #expect(day.model.engine.closedOccurrence(of: day.alex.id, dueAt: day.alex.dueTime)?.occurrence.state == .done)
        let doneRow = try #require(after.items.first(where: { $0.title == "Reply to Alex" }))
        let note = doneRow.note(at: clock.now)
        #expect(plain(note) == "Done at 1:00\u{202F}PM after 2 nudges")
    }

    /// The mockup's `tagLine`: the tags as "#health", the ones the filter chose in bold.
    @Test func aRowsTagsMarkTheOnesTheFilterChose() async throws {
        let day = try await dayAtOnePM()
        var filter = MyDayFilter()
        filter.toggle(day.health.id)
        let screen = MyDayScreen(engine: day.model.engine, filter: filter, now: clock.now)

        let stretch = try #require(screen.items.first(where: { $0.title == "Stretch break" }))

        #expect(stretch.tags.map(\.text) == ["#health", "#work"])
        #expect(stretch.tags.map(\.isChosen) == [true, false])
        let unfiltered = MyDayScreen(engine: day.model.engine, filter: MyDayFilter(), now: clock.now)
        #expect(unfiltered.items.first(where: { $0.title == "Stretch break" })?.tags.map(\.isChosen) == [false, false])
        #expect(unfiltered.items.first(where: { $0.title == "Reply to Alex" })?.tags.isEmpty == true)
    }

    /// The mockup's "Now, 9:07" marker sits among the rows where the time is: after Alex, due
    /// 12:30, and before the status update at 16:30. With a count chosen it sits among those rows,
    /// and an empty list has none.
    @Test func aNowMarkerSitsAmongTheRowsWhereTheTimeIs() async throws {
        let day = try await dayAtOnePM()
        func lines(_ filter: MyDayFilter) -> [String] {
            MyDayScreen(engine: day.model.engine, filter: filter, now: clock.now).rows.map {
                switch $0 {
                case .item(let item): item.title
                case .now(let time): "Now, \(time.english)"
                }
            }
        }

        #expect(lines(MyDayFilter()) == [
            "Morning meds", "Walk the dog", "Team stand-up", "Stretch break", "Reply to Alex",
            "Now, 1:00\u{202F}PM",
            "Send the status update", "Call Grandma", "Water the plants", "Take the bins out",
        ])
        var missed = MyDayFilter()
        missed.tap(.missed)
        #expect(lines(missed) == ["Team stand-up", "Now, 1:00\u{202F}PM"])
        var noTags = MyDayFilter()
        noTags.toggleNoTags()
        noTags.tap(.done)
        #expect(lines(noTags).isEmpty)
    }

    /// The mockup's `countButton`: a count of 0 can't be tapped, unless it's the chosen one, so it
    /// can be turned off again.
    @Test func aCountOfZeroCantBeTappedUnlessItIsTheChosenOne() async throws {
        let day = try await dayAtOnePM()
        var filter = MyDayFilter()
        filter.toggleNoTags()
        func cells() -> [String] {
            MyDayScreen(engine: day.model.engine, filter: filter, now: clock.now).counts.map {
                "\($0.number) \($0.isEnabled ? "enabled" : "disabled") \($0.isChosen ? "chosen" : "")"
            }
        }

        // Reply to Alex is nudging and Call Grandma is paused, so only Nudging has any.
        #expect(cells() == ["0 disabled ", "1 enabled ", "0 disabled ", "0 disabled "])

        filter.tap(.done)
        #expect(cells() == ["0 enabled chosen", "1 enabled ", "0 disabled ", "0 disabled "])
    }

    /// The line under the counts while one is chosen, a whole sentence for each, so a translation
    /// can agree the name with the rest.
    @Test(arguments: [
        (MyDayCount.done, "Showing only Done"),
        (.nudging, "Showing only Nudging"),
        (.missed, "Showing only Missed"),
        (.left, "Showing only Left"),
    ])
    func theChosenCountIsNamedInItsOwnSentence(count: MyDayCount, expected: String) {
        #expect(plain(count.showingOnly) == expected)
    }

    /// The mockup's `DAY_STATUS.empty`, for when the list has no rows. The tag filter isn't in the
    /// sentence: its tokens and summary are on screen, and gluing a clause on would build a
    /// sentence from fragments.
    @Test(arguments: [
        (nil, "Nothing is due today."),
        (MyDayCount.done, "Nothing is done yet today."),
        (.nudging, "Nothing is nudging you."),
        (.missed, "Nothing was missed today."),
        (.left, "Nothing is left to do today."),
    ] as [(MyDayCount?, String)])
    func anEmptyListSaysWhatIsNotThere(count: MyDayCount?, expected: String) async throws {
        let day = try await dayAtOnePM()
        var filter = MyDayFilter()
        if let count { filter.tap(count) }

        let screen = MyDayScreen(engine: day.model.engine, filter: filter, now: clock.now)

        #expect(plain(screen.emptyMessage) == expected)
    }

    /// The Filter button shows only when there is something to filter: a reminder today and a tag
    /// to filter it by (Decision 56). It is read from the whole day, not the rows the filter
    /// leaves, so a filter that empties the list never hides the button that clears it.
    @Test func theFilterButtonShowsOnlyWithAReminderTodayAndATag() async throws {
        let day = try await dayAtOnePM()
        func offers() -> Bool { MyDayScreen(engine: day.model.engine, filter: MyDayFilter(), now: clock.now).offersFilter }
        #expect(offers())

        for tag in [day.home, day.health, day.work] { day.model.deleteTag(tag.id) }
        await day.model.waitUntilApplied()
        #expect(!offers())

        let empty = try await launchedModel()
        #expect(!MyDayScreen(engine: empty.engine, filter: MyDayFilter(), now: clock.now).offersFilter)
        _ = try #require(try empty.createTag(named: "home"))
        #expect(!MyDayScreen(engine: empty.engine, filter: MyDayFilter(), now: clock.now).offersFilter)
    }

    @Test func aTagButNoReminderTodayHasNoFilterButtonUntilOneIsDue() async throws {
        let model = try await launchedModel()
        let home = try #require(try model.createTag(named: "home"))
        model.add(Reminder(title: "Dentist", tagIDs: [home.id], dueTime: NewYork.local(2026, 10, 17, 9), strength: .gentle))
        await model.waitUntilApplied()
        func offers() -> Bool { MyDayScreen(engine: model.engine, filter: MyDayFilter(), now: clock.now).offersFilter }
        #expect(!offers())

        model.add(Reminder(title: "Stretch", dueTime: NewYork.local(2026, 10, 16, 15), strength: .gentle))
        await model.waitUntilApplied()
        #expect(offers())
    }

    @Test func aFilterThatLeavesNoRowsKeepsTheFilterButton() async throws {
        let day = try await dayAtOnePM()
        var filter = MyDayFilter()
        filter.toggle(day.home.id)
        filter.toggle(day.work.id)
        filter.tap(.nudging)

        let screen = MyDayScreen(engine: day.model.engine, filter: filter, now: clock.now)

        #expect(screen.items.isEmpty)
        #expect(screen.offersFilter)
    }

    /// The mockup's filter tokens, one per chosen tag or "No Tags", and the line under them that
    /// says how they combine without naming them (ticket 20): "the selected tag" for one, from two
    /// on all or any by the Match setting, and "no tags" for No Tags.
    @Test func theChosenTagsShowAsTokensWithASummaryLine() async throws {
        let day = try await dayAtOnePM()
        var filter = MyDayFilter()
        func screen() -> MyDayScreen { MyDayScreen(engine: day.model.engine, filter: filter, now: clock.now) }
        #expect(screen().filterTokens.isEmpty)
        #expect(screen().filterSummary == nil)

        filter.toggle(day.health.id)
        #expect(screen().filterTokens.map(\.tagText) == ["#health"])
        #expect(screen().filterSummary.map(plain) == "Due today with the selected tag")

        filter.toggle(day.work.id)
        #expect(screen().filterTokens.map(\.tagText) == ["#health", "#work"])
        #expect(screen().filterSummary.map(plain) == "Due today with all selected tags")
        filter.match = .any
        #expect(screen().filterSummary.map(plain) == "Due today with any selected tags")

        filter.toggleNoTags()
        #expect(screen().filterTokens.map(\.kind) == [.noTags])
        #expect(screen().filterTokens.map(\.tagText) == [nil])
        #expect(screen().filterSummary.map(plain) == "Due today with no tags")
    }

    /// A tag deleted while it's chosen is no longer a filter. Left in, Match All would need a tag
    /// nothing has and show no rows.
    @Test func aChosenTagThatWasDeletedDropsOutOfTheFilter() async throws {
        let day = try await dayAtOnePM()
        var filter = MyDayFilter()
        filter.toggle(day.home.id)
        #expect(MyDayScreen(engine: day.model.engine, filter: filter, now: clock.now).items.map(\.title) == ["Walk the dog", "Water the plants", "Take the bins out"])

        day.model.deleteTag(day.home.id)
        await day.model.waitUntilApplied()

        let screen = MyDayScreen(engine: day.model.engine, filter: filter, now: clock.now)
        #expect(screen.items.count == 9)
        #expect(screen.filterTokens.isEmpty)
    }

    /// The mockup's `dayFilterSheet`: every tag by name with a check, No Tags, and above Reset how
    /// many reminders due today Apply would show. Match is always shown, and can be chosen from two
    /// tags; below that the Tags footer says why.
    @Test func theFilterSheetListsTheTagsAndCountsWhatApplyWouldShow() async throws {
        let day = try await dayAtOnePM()
        var draft = MyDayFilterChoices()
        func sheet() -> MyDayFilterSheet { MyDayFilterSheet(engine: day.model.engine, draft: draft, applied: MyDayFilterChoices()) }

        #expect(sheet().tags.map(\.text) == ["#health", "#home", "#work"])
        #expect(sheet().tags.map(\.isChecked) == [false, false, false])
        #expect(!sheet().canChooseMatch)
        #expect(plain(sheet().tagsFooter) == "Check one or more tags. Match needs two or more.")
        #expect(plain(sheet().result) == "Apply shows 9 reminders due today.")

        draft.toggle(day.health.id)
        #expect(sheet().tags.map(\.isChecked) == [true, false, false])
        #expect(!sheet().canChooseMatch)
        #expect(plain(sheet().tagsFooter) == "Check one or more tags. Match needs two or more.")
        #expect(plain(sheet().result) == "Apply shows 2 reminders due today.")

        draft.toggle(day.work.id)
        #expect(sheet().canChooseMatch)
        #expect(plain(sheet().tagsFooter) == "All Tags shows reminders with every checked tag. Any Tag shows those with at least one.")
        #expect(plain(sheet().result) == "Apply shows 1 reminder due today.")
        draft.match = .any
        #expect(plain(sheet().result) == "Apply shows 4 reminders due today.")

        draft.toggleNoTags()
        #expect(sheet().isNoTagsChecked)
        #expect(sheet().tags.map(\.isChecked) == [false, false, false])
        #expect(!sheet().canChooseMatch)
        #expect(plain(sheet().tagsFooter) == "Check one or more tags. Match needs two or more.")
        #expect(plain(sheet().result) == "Apply shows 2 reminders due today.")
    }

    /// As on the Reminders and Tags sheets: the X asks before discarding only once the draft differs
    /// from what's applied, and Reset has something to clear only while the draft chooses something.
    @Test func theFilterSheetKnowsWhenTheDraftHasChangesAndWhenResetCanClearIt() async throws {
        let day = try await dayAtOnePM()
        var applied = MyDayFilterChoices()
        applied.toggle(day.health.id)
        func sheet(_ draft: MyDayFilterChoices) -> MyDayFilterSheet { MyDayFilterSheet(engine: day.model.engine, draft: draft, applied: applied) }

        #expect(!sheet(applied).hasChanges)
        #expect(sheet(applied).canReset)

        var draft = applied
        draft.toggle(day.work.id)
        #expect(sheet(draft).hasChanges)
        draft.toggle(day.work.id)
        #expect(!sheet(draft).hasChanges)

        #expect(sheet(MyDayFilterChoices()).hasChanges)
        #expect(!sheet(MyDayFilterChoices()).canReset)
    }

    /// The screen lists the day it's asked for (#374), today when it's asked for none.
    @Test func withNoDayTheScreenListsToday() async throws {
        let day = try await dayAtOnePM()
        let engine = day.model.engine

        let screen = MyDayScreen(engine: engine, filter: MyDayFilter(), now: clock.now)
        let today = MyDayScreen(engine: engine, filter: MyDayFilter(), now: clock.now, day: engine.today)

        #expect(screen.items.map(\.id) == today.items.map(\.id))
        #expect(screen.rows.map(\.id) == today.rows.map(\.id))
    }

    /// Tomorrow: the daily ones and the dentist, the stretch break and Grandma Paused, since both
    /// are still paused. Nothing is Done, Nudging or Missed, and there's no Now marker.
    @Test func anotherDayListsWhatFallsDueOnItWithNoNowMarker() async throws {
        let day = try await dayAtOnePM()

        let screen = MyDayScreen(engine: day.model.engine, filter: MyDayFilter(), now: clock.now, day: tomorrow)

        #expect(screen.items.map(\.title) == ["Morning meds", "Walk the dog", "Stretch break", "Dentist appointment", "Call Grandma"])
        #expect(screen.items.map(\.status) == [.left, .left, .paused, .left, .paused])
        #expect(screen.counts.map(\.number) == [0, 0, 0, 3])
        #expect(!screen.rows.contains { if case .now = $0 { true } else { false } })
    }

    /// The reminders were all made this morning, so the range starts today, though their rules
    /// reach back to the first of the month: asked for yesterday, the screen stays on today (#375).
    @Test func aPastDayBeforeTheRemindersWereMadeIsOutsideTheRange() async throws {
        let day = try await dayAtOnePM()
        let yesterday = CalendarDay(year: 2026, month: 10, day: 15)

        let screen = MyDayScreen(engine: day.model.engine, filter: MyDayFilter(), now: clock.now, day: yesterday)

        #expect(screen.shown.isToday)
        #expect(screen.shown.previous == nil)
    }

    /// The filter sheet's "Apply shows" counts the day My Day shows: #home tomorrow is the dog alone.
    @Test func theFilterSheetCountsTheDayShown() async throws {
        let day = try await dayAtOnePM()
        var draft = MyDayFilterChoices()
        draft.toggle(day.home.id)

        let sheet = MyDayFilterSheet(engine: day.model.engine, draft: draft, applied: MyDayFilterChoices(), day: tomorrow)
        let todays = MyDayFilterSheet(engine: day.model.engine, draft: draft, applied: MyDayFilterChoices())

        #expect(sheet.dueCount == 1)
        #expect(todays.dueCount == 3)
    }

    /// The label under the title names the day (#375): today's date as before, Tomorrow before the
    /// date, any other day its date alone. The fixture's reminders were made this morning, so the
    /// range runs from today to 7 days ahead: no day before today, none after the 23rd.
    @Test(arguments: [
        (16, "Friday, October 16", nil, 17),
        (17, "Tomorrow, Saturday, October 17", 16, 18),
        (20, "Tuesday, October 20", 19, 21),
        (23, "Friday, October 23", 22, nil),
    ] as [(Int, String, Int?, Int?)])
    func theDayLabelNamesTheDayAndTheRangeEndsStopTheMove(day: Int, label: String, previous: Int?, next: Int?) async throws {
        let fixture = try await dayAtOnePM()
        let october = { (day: Int) in CalendarDay(year: 2026, month: 10, day: day) }

        let screen = MyDayScreen(engine: fixture.model.engine, filter: MyDayFilter(), now: clock.now, day: october(day))

        #expect(screen.shown.label.english == label)
        #expect(screen.shown.previous == previous.map(october))
        #expect(screen.shown.next == next.map(october))
        #expect(screen.shown.isToday == (day == 16))
    }

    /// Yesterday before the date, once there is a yesterday in the range; and a day outside the
    /// range, as after the reminders it reached back for are deleted, shows the nearest day in it.
    @Test func yesterdayIsNamedAndADayOutsideTheRangeShowsTheNearestEnd() async throws {
        let fixture = try await dayAtOnePM()
        fixture.model.addKeepingCreationDate(Reminder(title: "Pay rent", dueTime: NewYork.local(2026, 10, 1, 9), strength: .gentle, createdAt: NewYork.local(2026, 10, 1, 8)))
        await fixture.model.waitUntilApplied()
        let engine = fixture.model.engine
        let yesterday = CalendarDay(year: 2026, month: 10, day: 15)

        #expect(MyDayScreen(engine: engine, filter: MyDayFilter(), now: clock.now, day: yesterday).shown.label.english == "Yesterday, Thursday, October 15")
        let beyond = MyDayScreen(engine: engine, filter: MyDayFilter(), now: clock.now, day: CalendarDay(year: 2026, month: 11, day: 30))
        #expect(beyond.shown.day == CalendarDay(year: 2026, month: 10, day: 23))
        #expect(beyond.shown.next == nil)
    }

    /// Ticket 16's day with a reminder made on 1 October, so the range reaches back past yesterday.
    func dayWithAnOldReminder() async throws -> Day {
        let fixture = try await dayAtOnePM()
        fixture.model.addKeepingCreationDate(Reminder(title: "Pay rent", dueTime: NewYork.local(2026, 10, 1, 9), strength: .gentle, createdAt: NewYork.local(2026, 10, 1, 8)))
        await fixture.model.waitUntilApplied()
        return fixture
    }

    /// On another day the empty states say that day, each a whole sentence (#375; the mockup's
    /// `dayEmpty`): what was on a past day, what is yet to be on a future one. Today's are above.
    @Test(arguments: [
        (15, nil, "Nothing was due yesterday."),
        (15, MyDayCount.done, "Nothing was done yesterday."),
        (15, .nudging, "Nothing from yesterday is nudging you."),
        (15, .missed, "Nothing was missed yesterday."),
        (15, .left, "Nothing from yesterday is left to do."),
        (13, nil, "Nothing was due on Tue, Oct 13."),
        (13, .done, "Nothing was done on Tue, Oct 13."),
        (13, .nudging, "Nothing from Tue, Oct 13 is nudging you."),
        (13, .missed, "Nothing was missed on Tue, Oct 13."),
        (13, .left, "Nothing from Tue, Oct 13 is left to do."),
        (17, nil, "Nothing is due tomorrow."),
        (17, .done, "Nothing is done yet for tomorrow."),
        (17, .nudging, "Nothing from tomorrow is nudging you yet."),
        (17, .missed, "Nothing is missed yet for tomorrow."),
        (17, .left, "Nothing is left to do tomorrow."),
        (20, nil, "Nothing is due on Tue, Oct 20."),
        (20, .done, "Nothing is done yet for Tue, Oct 20."),
        (20, .nudging, "Nothing from Tue, Oct 20 is nudging you yet."),
        (20, .missed, "Nothing is missed yet for Tue, Oct 20."),
        (20, .left, "Nothing is left to do on Tue, Oct 20."),
    ] as [(Int, MyDayCount?, String)])
    func anotherDaysEmptyStateSaysThatDay(day: Int, count: MyDayCount?, expected: String) async throws {
        let fixture = try await dayWithAnOldReminder()
        var filter = MyDayFilter()
        if let count { filter.tap(count) }

        let screen = MyDayScreen(engine: fixture.model.engine, filter: filter, now: clock.now, day: CalendarDay(year: 2026, month: 10, day: day))

        #expect(plain(screen.emptyMessage) == expected)
    }

    /// The line under the filter tokens and the filter sheet's count say the day shown (#375). On
    /// tomorrow #health is the meds and the dentist; #work the stretch break.
    @Test(arguments: [
        (15, "yesterday", "yesterday"),
        (13, "on Tue, Oct 13", "on Tue, Oct 13"),
        (17, "tomorrow", "tomorrow"),
        (20, "on Tue, Oct 20", "on Tue, Oct 20"),
    ])
    func theFilterSummaryAndTheSheetSayTheDayShown(day: Int, inSummary: String, inSheet: String) async throws {
        let fixture = try await dayWithAnOldReminder()
        let shown = CalendarDay(year: 2026, month: 10, day: day)
        var filter = MyDayFilter()
        func summary() -> String? {
            MyDayScreen(engine: fixture.model.engine, filter: filter, now: clock.now, day: shown).filterSummary.map(plain)
        }

        filter.toggle(fixture.health.id)
        #expect(summary() == "Due \(inSummary) with the selected tag")
        filter.toggle(fixture.work.id)
        #expect(summary() == "Due \(inSummary) with all selected tags")
        filter.match = .any
        #expect(summary() == "Due \(inSummary) with any selected tags")
        filter.toggleNoTags()
        #expect(summary() == "Due \(inSummary) with no tags")

        var draft = MyDayFilterChoices()
        draft.toggle(fixture.work.id)
        let sheet = MyDayFilterSheet(engine: fixture.model.engine, draft: draft, applied: MyDayFilterChoices(), day: shown)
        #expect(plain(sheet.result) == "Apply shows \(sheet.dueCount) \(sheet.dueCount == 1 ? "reminder" : "reminders") due \(inSheet).")
    }

    /// A tag filter keeps applying as the person moves between days (#375): on a day with nothing
    /// due, the Filter button stays while a filter is on, so the filter isn't cleared with it.
    /// Today's rule is as before: an empty today has no Filter button.
    @Test func aFilterOnKeepsTheFilterButtonOnAnotherDayWithNothingDue() async throws {
        let model = try await launchedModel()
        let home = try #require(try model.createTag(named: "home"))
        model.add(Reminder(title: "Dentist", tagIDs: [home.id], dueTime: NewYork.local(2026, 10, 16, 15), strength: .gentle))
        await model.waitUntilApplied()
        let empty = CalendarDay(year: 2026, month: 10, day: 18)
        var filter = MyDayFilter()
        func offers(on day: CalendarDay?) -> Bool { MyDayScreen(engine: model.engine, filter: filter, now: clock.now, day: day).offersFilter }

        #expect(!offers(on: empty))
        filter.toggle(home.id)
        #expect(offers(on: empty))
        #expect(offers(on: nil))
    }

    /// A future day's row says how it repeats, as Coming Up's rows do, not "in 24 hr." (#375); a
    /// paused one still says it will be skipped. Today's rows say how soon, as before.
    @Test func aFutureDaysRowSaysHowItRepeats() async throws {
        let fixture = try await dayAtOnePM()
        let engine = fixture.model.engine
        func note(_ title: String, on day: CalendarDay?) throws -> String {
            let item = try #require(MyDayScreen(engine: engine, filter: MyDayFilter(), now: clock.now, day: day).items.first { $0.title == title })
            return plain(item.note(at: clock.now))
        }

        #expect(try note("Morning meds", on: tomorrow) == "Every day at 6:30\u{202F}AM")
        #expect(try note("Dentist appointment", on: tomorrow) == "Once, Tomorrow at 1:15\u{202F}PM")
        #expect(try note("Call Grandma", on: tomorrow) == "Paused: this one will be skipped")
        #expect(try note("Water the plants", on: nil) == "in 5 hr.")
    }

    /// VoiceOver announces the day moved to and how many are due on it with the filter (#375; the
    /// mockup's `goDay`). Today says it is today. With a filter on, the sentence says so, without
    /// naming the tags, which the tokens show (the developer's answer to question 2).
    @Test func aDayChangeIsAnnouncedWithItsLabelAndHowManyAreDue() async throws {
        let fixture = try await dayAtOnePM()
        let engine = fixture.model.engine
        var filter = MyDayFilter()
        func announcement(_ day: CalendarDay?) -> String {
            plain(MyDayScreen(engine: engine, filter: filter, now: clock.now, day: day).announcement)
        }

        #expect(announcement(tomorrow) == "Tomorrow, Saturday, October 17. 5 reminders due.")
        #expect(announcement(nil) == "Today, Friday, October 16. 9 reminders due.")
        #expect(announcement(CalendarDay(year: 2026, month: 10, day: 20)) == "Tuesday, October 20. 4 reminders due.")
        filter.toggle(fixture.home.id)
        #expect(announcement(tomorrow) == "Tomorrow, Saturday, October 17. 1 reminder due with your filter.")
        #expect(announcement(nil) == "Today, Friday, October 16. 3 reminders due with your filter.")
    }

    /// VoiceOver's name for the counts says the day too (#375; the mockup's "Counts for tomorrow").
    @Test(arguments: [
        (16, "Today's counts. Choose one to show only those."),
        (15, "Counts for yesterday. Choose one to show only those."),
        (17, "Counts for tomorrow. Choose one to show only those."),
        (20, "Counts for Tue, Oct 20. Choose one to show only those."),
    ])
    func theCountsAreNamedForTheDay(day: Int, expected: String) async throws {
        let fixture = try await dayWithAnOldReminder()

        let screen = MyDayScreen(engine: fixture.model.engine, filter: MyDayFilter(), now: clock.now, day: CalendarDay(year: 2026, month: 10, day: day))

        #expect(plain(screen.shown.countsLabel) == expected)
    }

    /// My Day pages through every day in its range, oldest first (#375): with the reminder made on
    /// 1 October, from then to 7 days ahead.
    @Test func thePagesAreEveryDayInTheRange() async throws {
        let fixture = try await dayWithAnOldReminder()

        let days = MyDayShownDay.days(of: fixture.model.engine)

        #expect(days.count == 23)
        #expect(days.first == CalendarDay(year: 2026, month: 10, day: 1))
        #expect(days.last == CalendarDay(year: 2026, month: 10, day: 23))
        #expect(MyDayShownDay.days(of: try await launchedModel().engine) == [CalendarDay(year: 2026, month: 10, day: 16)])
    }

    /// The test host and previews have no engine: My Day then shows nothing is due.
    @Test func withoutAnEngineNothingIsDue() {
        let screen = MyDayScreen(filter: MyDayFilter(), now: clock.now)

        #expect(screen.counts.map(\.number) == [0, 0, 0, 0])
        #expect(screen.rows.isEmpty)
        #expect(plain(screen.emptyMessage) == "Nothing is due today.")
    }

    /// The text as it shows, without its Markdown.
    func plain(_ resource: LocalizedStringResource) -> String {
        String(AttributedString(localized: resource).characters)
    }
}
