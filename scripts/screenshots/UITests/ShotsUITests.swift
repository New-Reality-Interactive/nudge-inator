import notify
import UIKit
import XCTest

/// Walks every screen of the harness app and saves a screenshot of each to `SHOTS_DIR` (set by
/// scripts/screenshots.sh as `TEST_RUNNER_SHOTS_DIR`), named `<screen>.png`. `SHOTS_ORIENTATION`
/// is `portrait` or `landscape`; the text size is the simulator's, which the script sets.
/// `SHOTS_DIRECTION` `rtl` launches the app under Xcode's Right-to-Left Pseudolanguage (#122), and
/// the walk's swipes and taps that depend on a side follow it.
@MainActor
final class ShotsUITests: XCTestCase {
    /// The harness's `SHOT_SCENARIO`s (`ShotsApp.Scenario`, which can't be imported here).
    enum ShotScenario: String {
        case app, onboarding, notificationsOff, alarmsOff, timeSensitiveOff, badgesOff, badgesNotSet, customLocking, noReminders, spareTag, rowLeaves, sharing, sharingOff
    }

    /// The harness's `SHOT_PRO` App Stores (`ShotsProPurchasing.Store`, which can't be imported
    /// here): Pro not owned or owned, both selling it at `price`.
    enum ShotPro: String {
        case free, owned

        /// `ShotsProPurchasing`'s price: change both together.
        static let price = "$4.99"
    }

    private var app: XCUIApplication!
    private let directory = URL(filePath: ProcessInfo.processInfo.environment["SHOTS_DIR"] ?? NSTemporaryDirectory())

    private let isRightToLeft = ProcessInfo.processInfo.environment["SHOTS_DIRECTION"] == "rtl"

    override func setUp() async throws {
        continueAfterFailure = true
        XCUIDevice.shared.orientation = variantOrientation
    }

    /// The orientation the variant runs in.
    private var variantOrientation: UIDeviceOrientation {
        ProcessInfo.processInfo.environment["SHOTS_ORIENTATION"] == "landscape" ? .landscapeLeft : .portrait
    }

    /// A new harness app, under the Right-to-Left Pseudolanguage when the variant asks for it. The
    /// arguments are the ones Xcode's scheme option passes (Xcode 27's IDEFoundation); Apple's docs
    /// name the option, not its arguments. A launch argument lasts only that launch.
    private func makeApp() -> XCUIApplication {
        let app = XCUIApplication()
        if isRightToLeft {
            app.launchArguments += ["-AppleTextDirection", "YES", "-NSForceRightToLeftWritingDirection", "YES"]
        }
        return app
    }

    /// `now` (`HH:mm`) sets the harness clock to that time today (`SHOT_NOW`, #297); without it, the
    /// run's `SHOTS_NOW` does, and without that the clock is the real one.
    /// `pro` sets the App Store the harness answers with (`SHOT_PRO`, #534); without it, the
    /// simulator's, which has no Pro product.
    private func launch(_ scenario: ShotScenario, dark: Bool = false, now: String? = nil, standIn: String? = nil, pro: ShotPro? = nil) {
        app = makeApp()
        app.launchEnvironment["SHOT_SCENARIO"] = scenario.rawValue
        if let pro { app.launchEnvironment["SHOT_PRO"] = pro.rawValue }
        // The Debug stand-in's sharing (`seeded`, `sent` or `empty`), for the `sharing` scenario.
        if let standIn { app.launchEnvironment["NUDGE_SHARING_STANDIN"] = standIn }
        app.launchEnvironment["SHOT_DARK"] = dark ? "1" : "0"
        if let now = now ?? ProcessInfo.processInfo.environment["SHOTS_NOW"], !now.isEmpty {
            app.launchEnvironment["SHOT_NOW"] = now
        }
        app.launch()
        // The seed and the first plan.
        _ = app.tabBars.firstMatch.waitForExistence(timeout: 10)
        pause(1.5)
        assertDirection()
    }

    /// Now is the first tab, so it sits on the leading side: a run that lost `SHOTS_DIRECTION` fails
    /// here instead of shooting the wrong direction. Onboarding has no tab bar.
    private func assertDirection() {
        let now = app.tabBars.buttons["Now"].firstMatch
        guard now.exists else { return }
        let onRight = now.frame.midX > app.windows.firstMatch.frame.midX
        XCTAssertEqual(onRight, isRightToLeft, "The layout isn't \(isRightToLeft ? "right to left" : "left to right")")
    }

    /// Drags the window's middle by most of a screen: down shows what's below. Not `swipeUp()`,
    /// which didn't scroll in landscape (iOS 26.5 simulator, seen before #300; not rechecked).
    private func scroll(down: Bool) {
        let window = app.windows.firstMatch
        // A scroll up from under the search field moves nothing, and one from Mine | Sent switches
        // the list (#522), so it starts below them.
        let (lowY, highY) = !down && pinnedControlsCoverScrollStart
            ? (0.95, startBelowPinnedControls)
            : (0.78, 0.22)
        let low = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: lowY))
        let high = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: highY))
        let (from, to) = down ? (low, high) : (high, low)
        from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.2)
    }

    /// Reminders' Mine | Sent control, there only with sharing.
    private var mineOrSent: XCUIElement {
        app.segmentedControls.containing(.button, identifier: "Sent").firstMatch
    }

    /// Whether Mine | Sent is there to take touches: under a sheet it stays in the hierarchy.
    private var isMineOrSentPinned: Bool {
        mineOrSent.exists && mineOrSent.isHittable
    }

    /// The bottom of what stays put over a list and takes the touches that land on it: the search
    /// field, and Mine | Sent under it. 0 with neither.
    private var pinnedBottom: CGFloat {
        let search = app.searchFields.firstMatch
        let pinned = (search.exists ? [search] : []) + (isMineOrSentPinned ? [mineOrSent] : [])
        return pinned.map(\.frame.maxY).max() ?? 0
    }

    /// Whether they cover where a scroll up normally starts: at the largest text in landscape, where
    /// the bar and the field fill the top half of the window (#285), and with Mine | Sent in
    /// portrait too.
    private var pinnedControlsCoverScrollStart: Bool {
        pinnedBottom > app.windows.firstMatch.frame.height * 0.22
    }

    /// Where a drag starts to stay off the pinned controls, as a fraction of the window's height:
    /// just below them, since a drag that starts on one works it instead.
    private var startBelowPinnedControls: CGFloat {
        (pinnedBottom + 16) / app.windows.firstMatch.frame.height
    }

    /// Four scrolls up, or ten when the search field covers where one usually starts. Fifteen where
    /// Mine | Sent under it leaves a scroll less than the usual 0.56 of the window's height, as at
    /// the largest text in landscape.
    private func scrollToTop() {
        let search = app.searchFields.firstMatch
        let searchCoversStart = search.exists && search.frame.maxY > app.windows.firstMatch.frame.height * 0.22
        let isShort = isMineOrSentPinned && 0.95 - startBelowPinnedControls < 0.56
        let scrolls = isShort ? 15 : searchCoversStart ? 10 : 4
        for _ in 0..<scrolls { scroll(down: false) }
    }

    /// Drags the list down until `row`'s middle, where a tap or a swipe lands, is clear of the
    /// pinned controls. A short drag, only clearing the middle: at the largest text in landscape a
    /// tall row dragged clear whole ends up with its middle at the tab bar (#285). It is never
    /// shorter than the clearance, so it isn't taken for a tap. Returns whether it dragged: an
    /// element found by its place in a query may be another one afterwards.
    private func dragClearOfPinnedControls(_ row: XCUIElement) -> Bool {
        let bottom = pinnedBottom
        let clearance: CGFloat = 40
        guard bottom > 0, row.frame.midY < bottom + clearance else { return false }
        let from = app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: startBelowPinnedControls))
        let distance = max(bottom + clearance - row.frame.midY, clearance)
        from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: distance)), withVelocity: .slow, thenHoldForDuration: 0.2)
        pause(0.5)
        return true
    }

    /// With Reduce Transparency on, drags the list up until `row`'s middle, where a tap lands, is
    /// clear of the tab bar. A row under the tab bar reports hittable either way. By default a tap
    /// there reaches the row; with Reduce Transparency on (alone, as with Increase Contrast and Bold
    /// Text too) the opaque tab bar takes it, as a tap on the current tab, which scrolls the list
    /// back to the top (#596, iOS 27.2 simulator). So a default run is left as it was. Returns
    /// whether it dragged, as `dragClearOfPinnedControls` does.
    private func dragClearOfTabBar(_ row: XCUIElement) -> Bool {
        let bar = app.tabBars.firstMatch
        let clearance: CGFloat = 40
        guard UIAccessibility.isReduceTransparencyEnabled, bar.exists,
              row.frame.midY > bar.frame.minY - clearance else { return false }
        let from = app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
        let distance = max(row.frame.midY - bar.frame.minY + clearance, clearance)
        from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: -distance)), withVelocity: .slow, thenHoldForDuration: 0.2)
        pause(0.5)
        return true
    }

    private func pause(_ seconds: TimeInterval) {
        RunLoop.current.run(until: Date(timeIntervalSinceNow: seconds))
    }

    /// Saves the screen, then `pages - 1` more, scrolling down most of a screen before each.
    /// With `stopsAtEnd`, `pages` is a limit: it stops once a scroll leaves the screen as one of
    /// the last two pages, for a page whose length differs a lot between the variants. Two, since
    /// at the end a scroll expands or collapses the tab bar, so the last pages alternate.
    /// In the audit pass (`isAuditing`) the pages are audited too: each page by the audit types
    /// that leave it as it is, then, unless the shot has something open (`shotsWithSomethingOpen`),
    /// the shown page by the two that don't, last, so a scroll they cause can't change which pages
    /// the pass reaches.
    private func shot(_ name: String, pages: Int = 1, stopsAtEnd: Bool = false) {
        pause(0.8)
        var lastTwo: [(data: Data, screen: String)] = []
        var shown = name
        for page in 1...pages {
            let suffix = pages > 1 ? "-\(page)" : ""
            let data = XCUIScreen.main.screenshot().pngRepresentation
            if stopsAtEnd, let same = lastTwo.first(where: { $0.data == data }) {
                shown = same.screen
                break
            }
            shown = "\(name)\(suffix)"
            lastTwo = Array((lastTwo + [(data, shown)]).suffix(2))
            try? data.write(to: directory.appending(path: "\(shown).png"))
            if isAuditing {
                audit(shown, for: Self.auditsThatLeaveTheScreen)
            }
            if page < pages {
                scroll(down: true)
                pause(0.8)
            }
        }
        if isAuditing {
            if let open = Self.shotsWithSomethingOpen[name] {
                print("AUDIT \(shown): dynamicType and textClipped skipped: \(open.whySkipped)")
            } else {
                audit(shown, for: Self.auditsThatDisturbTheScreen)
            }
        }
    }

    // MARK: The audit pass (#269)

    /// `SHOTS_AUDIT` `1` (`scripts/screenshots.sh`): this run is the accessibility audit pass, apart
    /// from the screenshot walk, which never audits (#259's findings 2). Off by default. The pass
    /// audits every shot the walk takes, in whichever variant it runs (#270).
    private let isAuditing = ProcessInfo.processInfo.environment["SHOTS_AUDIT"] == "1"

    /// The pass's skipped audits, all of them: every shot taken with something open, by its name,
    /// and what is open. These skip `dynamicType` and `textClipped` (`OpenOnScreen.whySkipped`) and
    /// get the other five. A shot taken with a menu, swipe actions, a question or a popover open
    /// goes here; the screen under it is audited in full in the shots on either side.
    private static let shotsWithSomethingOpen: [String: OpenOnScreen] = [
        // Menus.
        "tags-sort-menu": .menu,
        "tags-sort-menu-fewest": .menu,
        "tags-filter-menu": .menu,
        "reminders-sort-menu": .menu,
        "reminders-sort-menu-due-date": .menu,
        "reminders-filter-menu": .menu,
        "form-repeat-menu": .menu,
        "form-end-menu": .menu,
        // Swipe actions.
        "tags-swipe": .swipeActions,
        "reminders-swipe-nudging": .swipeActions,
        "reminders-swipe-other": .swipeActions,
        "reminders-tile-tags": .swipeActions,
        "reminders-tile-no-tags": .swipeActions,
        "sent-swipe": .swipeActions,
        // Questions: Delete's, Discard Changes', Use for All's.
        "tags-delete": .question,
        "tags-delete-row-leaves-before": .question,
        "reminders-delete": .question,
        "reminders-delete-row-leaves-before": .question,
        "details-delete": .question,
        "sent-delete": .question,
        "tags-filter-discard": .question,
        "reminders-filter-discard": .question,
        "form-discard": .question,
        "settings-use-for-all-confirm": .question,
        // Popovers.
        "reminders-due-date-picker": .popover,
    ]

    /// The audit types that leave the screen as it is: run alone over 23 shots each on both
    /// simulators, none closed or moved anything (#259's findings 1).
    private static let auditsThatLeaveTheScreen: XCUIAccessibilityAuditType =
        [.contrast, .elementDetection, .hitRegion, .sufficientElementDescription, .trait]

    /// The two that change the text size to measure: they close an open menu, swipe actions, Delete
    /// question or popover, and scroll lists and sheets (#259's findings 1).
    private static let auditsThatDisturbTheScreen: XCUIAccessibilityAuditType = [.dynamicType, .textClipped]

    /// What a shot has open, which `dynamicType` and `textClipped` would close: the shot gets the
    /// other five audit types only (#259's findings 2, decision 3). Listed in `shotsWithSomethingOpen`.
    private enum OpenOnScreen {
        case menu, swipeActions, question, popover

        var whySkipped: String {
            switch self {
            case .menu: "they close an open Filter menu and scroll the list behind a Sort menu"
            case .swipeActions: "they close a row's swipe actions"
            case .question: "they close an open question, such as Delete's"
            case .popover: "they close an open popover"
            }
        }
    }

    /// Audits the screen shown, named `screen`, for `types`, and fails the test on each issue that
    /// isn't excused, naming the screen, the issue type and the element. Issues are reported only
    /// after a complete audit, so the one retry after "Audit failed to complete in time" can't
    /// report one twice; a second timeout fails.
    private func audit(_ screen: String, for types: XCUIAccessibilityAuditType) {
        for attempt in 1...2 {
            var issues: [XCUIAccessibilityAuditIssue] = []
            do {
                try app.performAccessibilityAudit(for: types) { issue in
                    issues.append(issue)
                    return true // handled here: reported below, once the audit has completed
                }
            } catch where Self.isAuditTimeout(error) && attempt == 1 {
                print("AUDIT \(screen): timed out, auditing again")
                continue
            } catch {
                XCTFail("Audit: \(screen): the audit didn't complete: \(error.localizedDescription)")
                return
            }
            for issue in issues {
                report(issue, on: screen)
            }
            return
        }
    }

    /// "Audit failed to complete in time": error -56 of the audit's domain, as #259's spike saw it.
    private static func isAuditTimeout(_ error: Error) -> Bool {
        let error = error as NSError
        return error.domain == "com.apple.xcode.xctest.accessibilityAudit" && error.code == -56
    }

    /// Logs every issue in full (an `AUDIT` line), then fails the test on one that isn't excused.
    private func report(_ issue: XCUIAccessibilityAuditIssue, on screen: String) {
        let type = Self.name(of: issue.auditType)
        // The element the audit named can be gone by the time its issue is reported, and reading a
        // gone element's label fails the test; its snapshot throws instead (#270, iOS 27.2, landscape).
        let element = try? issue.element?.snapshot()
        let label = element.map { "\"\($0.label)\"" } ?? (issue.element == nil ? "none named" : "named, but gone")
        let elementDetails = element.map { "\($0.elementType.rawValue) id=\"\($0.identifier)\"" } ?? "-"
        print("AUDIT \(screen) | \(type) | \(issue.compactDescription) | \(label) | \(elementDetails) | \(issue.detailedDescription)")
        if let excusal = Self.excusal(for: issue) {
            print("AUDIT \(screen): excused, \(excusal)")
            return
        }
        XCTFail("Audit: \(screen): \(issue.compactDescription) (\(type)), element: \(label)")
    }

    /// The issue's audit type by its name in `XCUIAccessibilityAuditType`.
    private static func name(of type: XCUIAccessibilityAuditType) -> String {
        switch type {
        case .contrast: "contrast"
        case .elementDetection: "elementDetection"
        case .hitRegion: "hitRegion"
        case .sufficientElementDescription: "sufficientElementDescription"
        case .dynamicType: "dynamicType"
        case .textClipped: "textClipped"
        case .trait: "trait"
        default: "type \(type.rawValue)"
        }
    }

    /// An issue in what the system draws, which the app can't change: excused by its audit type
    /// and the class its detailed description names ("This <class> is …" or "The size of this
    /// <class> is …"), never by type alone.
    private struct Excusal {
        let type: XCUIAccessibilityAuditType
        let className: String
        let reason: String
    }

    private static let excusals = [
        // The keyboard's predictive text cells, over the search field while it is typed in.
        Excusal(type: .sufficientElementDescription, className: "TUIPredictionViewCell",
                reason: "the system keyboard's predictive text cell"),
        // The search field's clear button (Clear text), 20 pt, which UIKit draws and sizes.
        Excusal(type: .hitRegion, className: "_UITextFieldClearButton",
                reason: "the search field's clear button, which the system draws and sizes"),
    ]

    /// Why the issue is excused, or nil.
    private static func excusal(for issue: XCUIAccessibilityAuditIssue) -> String? {
        excusals.first { excusal in
            issue.auditType == excusal.type && issue.detailedDescription.range(of: "this \(excusal.className) ", options: .caseInsensitive) != nil
        }?.reason
    }

    /// In the audit pass, `dynamicType` and `textClipped` can leave a list scrolled (#259's findings
    /// 1), so a step that needs the list at its top scrolls it back first. The walk never audits,
    /// so there this does nothing and the walk's steps stay as they were.
    private func scrollBackAfterAudit() {
        if isAuditing { scrollToTop() }
    }

    /// In the audit pass, an audit can leave a sheet's row under its bar (#270: the Custom row and
    /// the Repeat menu, landscape), so it is dragged clear. The walk never audits, so there this
    /// does nothing.
    private func dragClearOfSheetBarAfterAudit(_ row: XCUIElement) {
        guard isAuditing, row.exists else { return }
        dragClearOfSheetBar(row)
    }

    /// Scrolls to the top first: scrolling down collapses the tab bar to the current tab. The Now
    /// tab's label carries its badge, so it is matched by its start.
    private func tab(_ title: String) {
        scrollToTop()
        let button = app.tabBars.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
        // A short page may leave it collapsed; tapping the one tab left expands it.
        let collapsed = app.tabBars.buttons.matching(NSPredicate(format: "value == 'Collapsed'")).firstMatch
        if !button.exists, collapsed.exists {
            collapsed.tap()
        }
        guard button.waitForExistence(timeout: 3) else {
            XCTFail("No \(title) tab:\n\(app.debugDescription)")
            return
        }
        button.tap()
        pause(0.5)
    }

    /// The first element on screen whose label is `label`, of any type, scrolling down up to
    /// `scrolls` times to find it.
    private func scrollTo(_ label: String, scrolls: Int = 14) -> XCUIElement? {
        // A row's label can carry its value: "Repeat, Never". Not the tab bar's buttons, named by
        // their symbols, which stay in the hierarchy under a sheet.
        let query = app.descendants(matching: .any).matching(NSPredicate(
            format: "(label == %@ OR label BEGINSWITH %@) AND NOT (identifier IN %@)",
            label, "\(label), ", ["bell", "calendar", "tag", "gearshape"]
        ))
        // The first one on screen: a sheet leaves the screens under it in the hierarchy.
        func onScreen() -> XCUIElement? { query.allElementsBoundByIndex.first { $0.isHittable } }
        var tries = 0
        while onScreen() == nil, tries < scrolls {
            scroll(down: true)
            tries += 1
        }
        return onScreen()
    }

    /// Scrolls a sheet up until `label` shows, since `tapText` in a sheet scrolls only down: for a
    /// row above what the last step reached, at the largest text (#631) or where the audit pass left
    /// the sheet (#270). Where `label` shows already, clear of the sheet's bar, nothing moves. It
    /// stops once `label` shows, so it doesn't pull at the sheet from its top unless `label` is there.
    private func scrollUpInSheet(to label: String) {
        let mostScrolls = 6 // a bound, not a measure: if `label` never shows, `tapText` fails next, by name
        var row = scrollTo(label, scrolls: 0)
        for _ in 0..<mostScrolls where row == nil {
            scroll(down: false)
            row = scrollTo(label, scrolls: 0)
        }
        if let row { dragClearOfSheetBar(row) }
    }

    /// Drags a sheet's content down until `row`'s middle is clear of the sheet's bar: a row under the
    /// bar still reports hittable, but a tap at its middle lands on the bar. The drag is never shorter
    /// than the clearance, so it isn't taken for a tap. Does nothing where `row` is clear.
    private func dragClearOfSheetBar(_ row: XCUIElement) {
        let barBottom = app.navigationBars.allElementsBoundByIndex.map(\.frame.maxY).max() ?? 0
        let clearance: CGFloat = 40
        guard row.frame.midY < barBottom + clearance else { return }
        let from = app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let distance = max(barBottom + clearance - row.frame.midY, clearance)
        from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: distance)), withVelocity: .slow, thenHoldForDuration: 0.2)
        pause(0.5)
    }

    /// The first element whose label is `label`, of any type, scrolling down to find it: from the
    /// top unless `inSheet`, where swiping down would close the sheet.
    private func tapText(_ label: String, inSheet: Bool = false, scrolls: Int = 14) {
        if !inSheet {
            scrollToTop()
        }
        guard var element = scrollTo(label, scrolls: scrolls) else {
            XCTFail("No \(label):\n\(app.debugDescription)")
            return
        }
        // A row under a pinned control still counts as hittable, and its tap lands on the control.
        if !inSheet, dragClearOfPinnedControls(element) {
            guard let again = scrollTo(label, scrolls: 0) else {
                XCTFail("No \(label) after the drag:\n\(app.debugDescription)")
                return
            }
            element = again
        }
        // Not in a sheet, which covers the tab bar but leaves it in the hierarchy at its frame.
        if !inSheet, dragClearOfTabBar(element) {
            guard let again = scrollTo(label, scrolls: 0) else {
                XCTFail("No \(label) after the drag:\n\(app.debugDescription)")
                return
            }
            element = again
        }
        element.tap()
        pause(0.8)
    }

    /// Scrolls to the top first, unless `inSheet`: a list drops rows scrolled out of view.
    private func tapButton(containing text: String, inSheet: Bool = false) {
        if !inSheet {
            scrollToTop()
        }
        app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", text)).firstMatch.tap()
        pause(0.8)
    }

    /// Runs a tap on a navigation bar button. In landscape such a tap never landed (iOS 26.5
    /// simulator, seen before #300; not rechecked) though rows and tabs did, so the phone is turned to portrait for it and back.
    private func barTap(_ tap: () -> Void) {
        let landscape = XCUIDevice.shared.orientation.isLandscape
        if landscape {
            XCUIDevice.shared.orientation = .portrait
            pause(1)
        }
        tap()
        if landscape {
            XCUIDevice.shared.orientation = .landscapeLeft
            pause(1)
        }
    }

    /// Taps the bar button, then waits for the sheet titled `title`.
    private func openSheet(_ button: String, title: String) {
        barTap {
            tapButton(containing: button)
            XCTAssert(app.navigationBars[title].waitForExistence(timeout: 3), "No \(title) sheet")
        }
    }

    /// My Day's Filter button, and with a tag chosen its menu (ticket 20), which also has an item
    /// named Filter: the button is the topmost.
    private var myDayFilterButtons: XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "label == %@", "Filter"))
    }

    /// Opens My Day's filter sheet: with a tag chosen, through the Filter menu's Filter.
    private func openMyDayFilter() {
        barTap {
            scrollToTop()
            myDayFilterButtons.firstMatch.tap()
            if app.buttons["Clear All Filters"].waitForExistence(timeout: 2) {
                myDayFilterButtons.allElementsBoundByIndex.max { $0.frame.minY < $1.frame.minY }?.tap()
            }
            XCTAssert(app.navigationBars["Filter My Day"].waitForExistence(timeout: 3), "No Filter My Day sheet")
        }
    }

    /// A return in the focused title hides the keyboard, so the rows under it can be reached.
    /// Taps one of My Day's day buttons (Previous Day, Today, Next Day) and lets the page settle.
    private func tapDayButton(_ label: String) {
        let button = app.buttons[label].firstMatch
        XCTAssert(button.waitForExistence(timeout: 3), "No \(label) on My Day:\n\(app.debugDescription)")
        button.tap()
        pause(0.8)
    }

    /// Asserts My Day shows the day whose title starts with `day`, such as "Tomorrow".
    private func assertMyDay(on day: String, line: UInt = #line) {
        let title = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", day)).firstMatch
        XCTAssert(title.waitForExistence(timeout: 3), "My Day isn't on \(day.lowercased())", line: line)
    }

    private func hideKeyboard() {
        if app.keyboards.firstMatch.waitForExistence(timeout: 2) { app.typeText("\n") }
    }

    /// The simulator's first keyboard shows a tip about sliding to type, over the sheet. Dismissing
    /// it is for good, simulator-wide (device-testing.md, Simulator screenshots).
    private func dismissKeyboardTip() {
        let tip = app.buttons["Continue"]
        if tip.waitForExistence(timeout: 2) { tip.tap() }
    }

    /// The topmost screen's back button: a sheet's page leaves the screen under it in the hierarchy.
    private func back() {
        barTap {
            let buttons = app.navigationBars.buttons.matching(identifier: "BackButton")
            let visible = (0..<buttons.count).map { buttons.element(boundBy: $0) }.last { $0.isHittable }
            (visible ?? buttons.firstMatch).tap()
        }
        pause(0.8)
    }

    func testNow() {
        launch(.app)
        shot("now", pages: 3)
        tapText("Take the bins out")
        shot("details-nudging", pages: 4)
        openSheet("Edit", title: "Edit Reminder")
        // Nine pages, so the largest text size reaches the locked Pace and Every rows.
        shot("form-edit-locked", pages: 9)
        barTap { tapButton(containing: "Cancel", inSheet: true) }
        back()
        tapText("Water the plants")
        shot("details-coming-up", pages: 4)
    }

    func testMyDay() {
        launch(.app)
        tab("My Day")
        shot("myday", pages: 20, stopsAtEnd: true)
        openMyDayFilter()
        shot("myday-filter")
        // The Filter button with a tag chosen: its badge shows the count.
        tapText("#health", inSheet: true)
        barTap { tapButton(containing: "Apply", inSheet: true) }
        shot("myday-filtered")
        // Another day (#374, #375): tomorrow, then back past today to yesterday, unfiltered.
        launch(.app)
        tab("My Day")
        tapDayButton("Next Day")
        assertMyDay(on: "Tomorrow")
        shot("myday-tomorrow", pages: 20, stopsAtEnd: true)
        tapDayButton("Today")
        tapDayButton("Previous Day")
        assertMyDay(on: "Yesterday")
        shot("myday-yesterday", pages: 20, stopsAtEnd: true)
    }

    /// My Day's zero counts (#609, SC6): tomorrow has three, in light and dark, for measuring their
    /// contrast; each count's enabled state is in the test log (`ACCESSIBILITY` lines), and a zero
    /// stays disabled, which VoiceOver reads as dimmed.
    func testMyDayZeroCountsStayDisabledAndUndimmed() {
        for dark in [false, true] {
            launch(.app, dark: dark)
            tab("My Day")
            tapDayButton("Next Day")
            assertMyDay(on: "Tomorrow")
            // The pages either side stay in the hierarchy, so look only in tomorrow's counts.
            let counts = app.otherElements["Counts for tomorrow. Choose one to show only those."].firstMatch
            XCTAssert(counts.waitForExistence(timeout: 3), "No counts for tomorrow:\n\(app.debugDescription)")
            var zeros = 0
            for kind in ["Done", "Nudging", "Missed", "Left"] {
                let count = counts.buttons.matching(NSPredicate(format: "label ENDSWITH %@", ", \(kind)")).firstMatch
                XCTAssert(count.exists, "No \(kind) count:\n\(app.debugDescription)")
                print("ACCESSIBILITY count \(dark ? "dark" : "light"): label=\"\(count.label)\" enabled=\(count.isEnabled)")
                if count.label.hasPrefix("0") {
                    zeros += 1
                    XCTAssertFalse(count.isEnabled, "A zero \(kind) count can be tapped")
                }
            }
            XCTAssertGreaterThan(zeros, 0, "Tomorrow has no zero count to measure")
            shot("myday-zero-counts\(dark ? "-dark" : "")")
            app.terminate()
        }
    }

    /// My Day's bar (#161): the Filter button is a glass circle of its own with New apart from it,
    /// and with no tags and no reminder today there is no Filter button.
    func testMyDayFilterButtonStandsApartAndHides() {
        launch(.app)
        tab("My Day")
        let filter = myDayFilterButtons.firstMatch
        let new = app.buttons["New Reminder"].firstMatch
        XCTAssert(filter.waitForExistence(timeout: 3), "No Filter button on a day with reminders and tags")
        // A button in the same glass group would sit a few points from New; apart, the bar's spacer
        // is between them.
        let gap = isRightToLeft ? filter.frame.minX - new.frame.maxX : new.frame.minX - filter.frame.maxX
        print("BAR gap between Filter and New: \(gap) pt")
        XCTAssertGreaterThan(gap, 12, "The Filter button shares New's glass group")
        shot("myday-bar-filter-apart")
        launch(.noReminders)
        tab("My Day")
        XCTAssertFalse(myDayFilterButtons.firstMatch.exists, "A Filter button with no tags and no reminder today")
        shot("myday-no-filter")
    }

    /// What VoiceOver gets for the Filter button with none, one and two tags chosen: its label and
    /// value, in the test log (`ACCESSIBILITY` lines). VoiceOver speaks the label, then the value.
    func testMyDayFilterAccessibility() {
        launch(.app)
        tab("My Day")
        func report(_ count: Int) {
            let button = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Filter")).firstMatch
            print("ACCESSIBILITY \(count) tags: label=\"\(button.label)\" value=\"\(button.value as? String ?? "nil")\"")
        }
        report(0)
        openMyDayFilter()
        tapText("#health", inSheet: true)
        barTap { tapButton(containing: "Apply", inSheet: true) }
        report(1)
        openMyDayFilter()
        tapText("#work", inSheet: true)
        barTap { tapButton(containing: "Apply", inSheet: true) }
        report(2)
    }

    /// The seed's tags, as the filter sheet lists them.
    private let seedTags = ["#appointments", "#health", "#home", "#money", "#morning", "#travel", "#work"]

    /// Where each tag row on screen is, by its tag.
    private func tagRowFrames() -> [String: CGRect] {
        var frames: [String: CGRect] = [:]
        for tag in seedTags {
            let row = app.buttons.matching(NSPredicate(format: "label == %@", tag)).allElementsBoundByIndex.first { $0.isHittable }
            frames[tag] = row?.frame
        }
        return frames
    }

    /// Checks that `tap` left every tag row on screen where it was (ticket 23). One it can't find
    /// afterwards fails too, and so does one that only then comes on screen. With no tag row on
    /// screen before, it fails unless `needsRow` is false.
    private func keepingTagRows(_ what: String, needsRow: Bool = true, _ tap: () -> Void) {
        let before = tagRowFrames()
        tap()
        let after = tagRowFrames()
        if needsRow { XCTAssertFalse(before.isEmpty, "\(what): no tag row on screen") }
        for tag in seedTags {
            XCTAssertEqual(after[tag], before[tag], "\(what) moved \(tag)")
        }
    }

    /// `tapText` in the filter sheet, checking the tag rows stay where they were. It scrolls to the
    /// row first, so only the tap is measured.
    private func tapKeepingTagRows(_ label: String) {
        _ = scrollTo(label)
        keepingTagRows("Tapping \(label)") { tapText(label, inSheet: true) }
    }

    /// Taps Reset in the filter sheet, checking every tag row stays where it was. At the largest text
    /// no tag row is on screen with Reset, so the rows are measured with the sheet at its top, before
    /// and after, as well as around the tap when one is on screen then. It needs the sheet just
    /// opened, so at its top, with a filter applied: what Reset leaves then differs from what's
    /// applied, so pulling the sheet from its top doesn't close it.
    private func resetKeepingTagRows() {
        keepingTagRows("Reset, then back at the top") {
            guard let reset = scrollTo("Reset") else {
                XCTFail("No Reset:\n\(app.debugDescription)")
                return
            }
            XCTAssert(reset.isEnabled, "Reset has nothing to clear")
            keepingTagRows("Reset", needsRow: false) {
                reset.tap()
                pause(0.8)
            }
            // Found again: `reset` is found by its place in a query.
            XCTAssertEqual(scrollTo("Reset", scrolls: 0)?.isEnabled, false, "Reset didn't clear the choices")
            scrollToTop()
            pause(0.8)
        }
    }

    /// Checking or unchecking a tag, checking or unchecking No Tags, and Reset leave every tag row
    /// where it was, starting from one tag and from two (ticket 23): Match is always shown above the
    /// rows, so nothing appears there as the count crosses two.
    func testMyDayFilterRowsStayPut() {
        launch(.app)
        tab("My Day")
        // A to Z, since tapText scrolls only down.
        for start in [["#appointments"], ["#appointments", "#health"]] {
            openMyDayFilter()
            start.forEach(tapKeepingTagRows)
            tapKeepingTagRows("#home")
            tapKeepingTagRows("#home")
            barTap { tapButton(containing: "Apply", inSheet: true) }
            openMyDayFilter()
            // Not a bar button, but measured in portrait: landscape may show no tag row at the sheet's top.
            barTap { resetKeepingTagRows() }
            start.forEach(tapKeepingTagRows)
            // Checking No Tags unchecks the tags, so this applies nothing.
            tapKeepingTagRows("No Tags")
            tapKeepingTagRows("No Tags")
            barTap { tapButton(containing: "Apply", inSheet: true) }
        }
    }

    /// The filter sheet's Match choice with no tag, one tag and No Tags (dimmed) and with two tags
    /// (working), light and dark (ticket 23). What VoiceOver gets for it is in the test log
    /// (`ACCESSIBILITY` lines).
    func testMyDayFilterMatch() {
        for dark in [false, true] {
            launch(.app, dark: dark)
            let suffix = dark ? "-dark" : ""
            tab("My Day")
            openMyDayFilter()
            func report(_ state: String) {
                // A segmented control, whose segments carry the text, or at the accessibility sizes a
                // menu button. A list drops it once scrolled out of view.
                let segmented = app.segmentedControls.firstMatch
                let menu = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Match")).firstMatch
                if segmented.exists {
                    let segments = segmented.buttons.allElementsBoundByIndex.map { "\($0.label)\($0.isSelected ? " (selected)" : "")" }
                    print("ACCESSIBILITY Match, \(state): segments=\(segments) enabled=\(segmented.isEnabled)")
                } else if menu.exists {
                    print("ACCESSIBILITY Match, \(state): label=\"\(menu.label)\" value=\"\(menu.value as? String ?? "nil")\" enabled=\(menu.isEnabled)")
                } else {
                    print("ACCESSIBILITY Match, \(state): scrolled out of view")
                }
            }
            shot("myday-filter-0\(suffix)")
            report("no tags checked")
            tapText("#appointments", inSheet: true)
            shot("myday-filter-1\(suffix)")
            report("one tag")
            tapText("#health", inSheet: true)
            shot("myday-filter-2\(suffix)")
            report("two tags")
            tapText("No Tags", inSheet: true)
            shot("myday-filter-no-tags\(suffix)")
            report("No Tags")
            app.terminate()
        }
    }

    /// The Filter button's badge at counts the seed can't reach: 12 (two digits) and 999 (the most).
    func testMyDayFilterBadge() {
        for count in [12, 999] {
            app = makeApp()
            app.launchEnvironment["SHOT_BADGE_COUNT"] = "\(count)"
            app.launch()
            _ = app.navigationBars.firstMatch.waitForExistence(timeout: 10)
            shot("myday-badge-\(count)")
            app.terminate()
        }
    }

    func testTags() {
        launch(.app)
        tab("Tags")
        shot("tags", pages: 2)
        // A tag row opens its details page (#376), whose Reminders row opens its reminders.
        tapText("#home")
        shot("tag-details")
        // The page's row, not the tab bar's Reminders tab.
        let remindersRow = app.collectionViews.buttons["Reminders"].firstMatch
        XCTAssert(remindersRow.waitForExistence(timeout: 3), "No Reminders row on the Tag details page:\n\(app.debugDescription)")
        remindersRow.tap()
        pause(0.8)
        shot("tag-home", pages: 2)
        back()
        back()
        openSheet("New Tag", title: "New Tag")
        dismissKeyboardTip()
        shot("tag-new")
    }

    /// The mockup's `tags-sort-menu`, `tags-sort-z-a`, `tags-sort-most` and `tags-sort-fewest` (#140):
    /// the bar's Sort menu open at Name, A to Z, then each other choice, with the menu open again
    /// at the last to show it checked.
    func testTagsSort() {
        launch(.app)
        tab("Tags")
        assertTagHeaderAndTopRows("#appointments", "#health")
        let sort = app.buttons["Sort"].firstMatch
        sort.tap()
        shot("tags-sort-menu")
        app.buttons["Z to A"].firstMatch.tap()
        pause(0.5)
        // The open menu's audit left the list behind it scrolled once (iOS 26.5, largest text).
        scrollBackAfterAudit()
        assertTagHeaderAndTopRows("#work", "#travel")
        shot("tags-sort-z-a")
        scrollBackAfterAudit() // a new sort keeps the list where it is
        sort.tap()
        pause(0.5)
        app.buttons["Most First"].firstMatch.tap()
        pause(0.5)
        assertTagHeaderAndTopRows("#home", "#health")
        shot("tags-sort-most")
        scrollBackAfterAudit()
        sort.tap()
        pause(0.5)
        app.buttons["Fewest First"].firstMatch.tap()
        pause(0.5)
        // A tie on the count: both have 1 reminder, by name, A to Z.
        assertTagHeaderAndTopRows("#appointments", "#travel")
        shot("tags-sort-fewest")
        sort.tap()
        shot("tags-sort-menu-fewest")
    }

    /// The mockup's `tags-search-*` and `tags-no-match-search` (#141): the field under the title, the
    /// bar during a search, a leading `#`, the no-match state and its Clear Search, the search kept
    /// going into a tag and back, and Cancel ending the search in one tap.
    func testTagsSearch() {
        launch(.app)
        tab("Tags")
        shot("tags-search-empty")
        let field = app.searchFields.firstMatch
        XCTAssert(field.waitForExistence(timeout: 5), "No search field:\n\(app.debugDescription)")
        field.tap()
        field.typeText("#ho")
        pause(0.5)
        XCTAssert(app.buttons["Sort"].firstMatch.isHittable, "The bar's Sort button left during a search:\n\(app.debugDescription)")
        XCTAssert(app.buttons["New Tag"].firstMatch.isHittable, "The bar's New Tag button left during a search:\n\(app.debugDescription)")
        assertTagCount(startsWith: "1 tag out of ")
        shot("tags-search")
        field.typeText("zzz")
        pause(0.5)
        assertTagCount(startsWith: "0 tags out of ")
        XCTAssertFalse(app.staticTexts["No Tags"].exists, "No Tags showed while tags exist")
        shot("tags-no-match-search")
        let clearSearch = app.buttons["Clear Search"].firstMatch
        XCTAssert(clearSearch.exists, "No Clear Search:\n\(app.debugDescription)")
        clearSearch.tap()
        pause(0.8)
        shot("tags-search-cleared")
        assertListAtTop(below: field, after: "Clear Search")
        assertTagCount(startsWith: "7 tags out of 7")
        XCTAssertFalse(app.keyboards.firstMatch.exists, "Clear Search left the keyboard up")
        // Going into a tag and back keeps the search.
        field.tap()
        field.typeText("home")
        pause(0.5)
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "#home")).firstMatch.tap()
        pause(0.8)
        back()
        XCTAssertEqual(field.value as? String, "home", "Back from a tag lost the search")
        assertTagCount(startsWith: "1 tag out of ")
        shot("tags-search-back")
        // Cancel ends the search in one tap and returns the list as it was.
        let cancel = app.buttons.matching(NSPredicate(format: "label ==[c] %@ OR label ==[c] %@", "cancel", "close")).firstMatch
        XCTAssert(cancel.exists, "No Cancel after Back from a tag:\n\(app.debugDescription)")
        cancel.tap()
        pause(1)
        shot("tags-search-closed")
        XCTAssertFalse(app.keyboards.firstMatch.exists, "One tap on Cancel left the keyboard up")
        XCTAssertFalse(cancel.exists, "One tap on Cancel left the search open")
        assertTagCount(startsWith: "7 tags out of 7")
        assertListAtTop(below: field, after: "Cancel")
    }

    /// The mockup's `tags-filter-*` and `tags-no-match-*` (#142): the Filter button without and with
    /// its badge and its menu, the sheet, a clean draft closing and a changed one asking first, the
    /// no-match state under the filter alone and with a search, and Reset. Every tag of the walk's
    /// data has reminders, so the walk makes #spare for the filter to find.
    func testTagsFilter() {
        launch(.app)
        tab("Tags")
        shot("tags-filter-bar")
        openFilter(titled: "Filter Tags")
        shot("tags-filter")
        swipeSheetDown(titled: "Filter Tags")
        pause(1)
        XCTAssertFalse(app.navigationBars["Filter Tags"].exists, "A swipe down on a clean draft didn't close the sheet")

        openFilter(titled: "Filter Tags")
        chooseInSheet("Has no reminders")
        shot("tags-filter-changed")
        askToDiscard(titled: "Filter Tags")
        shot("tags-filter-discard")
        keepEditing(titled: "Filter Tags")
        swipeSheetDown(titled: "Filter Tags")
        pause(1)
        XCTAssert(app.navigationBars["Filter Tags"].exists, "A swipe down lost a changed draft")

        // Discard Changes drops the draft: the tags are all still listed.
        askToDiscard(titled: "Filter Tags")
        discardChanges(titled: "Filter Tags")
        assertTagCount(startsWith: "7 tags out of 7")
        openFilter(titled: "Filter Tags")
        chooseInSheet("Has no reminders")

        // Every tag has reminders: the filter alone leaves nothing.
        applyFilter(titled: "Filter Tags")
        assertTagCount(startsWith: "0 tags out of 7")
        XCTAssertFalse(app.staticTexts["No Tags"].exists, "No Tags showed while tags exist")
        XCTAssert(app.staticTexts["No tags with this filter."].exists, "The no-match state doesn't name the filter:\n\(app.debugDescription)")
        shot("tags-no-match-filter")
        filterButtons.firstMatch.tap()
        XCTAssert(app.buttons["Clear All Filters"].waitForExistence(timeout: 3), "No Filter menu")
        shot("tags-filter-menu")
        app.buttons["Clear All Filters"].firstMatch.tap()
        pause(0.5)
        assertTagCount(startsWith: "7 tags out of 7")

        openSheet("New Tag", title: "New Tag")
        dismissKeyboardTip()
        app.typeText("spare")
        barTap { app.navigationBars["New Tag"].buttons["Done"].tap() }
        pause(0.8)
        openFilter(titled: "Filter Tags")
        chooseInSheet("Has no reminders")
        applyFilter(titled: "Filter Tags")
        assertTagCount(startsWith: "1 tag out of 8")
        shot("tags-filter-badge")

        // A search under the filter that finds nothing names both, and clears both.
        let field = app.searchFields.firstMatch
        field.tap()
        field.typeText("zzz")
        pause(0.5)
        XCTAssert(app.staticTexts["No tags with this filter match this search."].exists, "The no-match state doesn't name the search and the filter:\n\(app.debugDescription)")
        shot("tags-no-match-both")
        // At the largest text the keyboard covers the button, as on Reminders (#141).
        hideKeyboard()
        guard let clear = scrollTo("Clear Search and Filter") else {
            XCTFail("No Clear Search and Filter:\n\(app.debugDescription)")
            return
        }
        clear.tap()
        pause(0.8)
        assertTagCount(startsWith: "8 tags out of 8")
        shot("tags-filter-cleared")

        // Reset clears the draft, and nothing changes until Apply.
        openFilter(titled: "Filter Tags")
        chooseInSheet("Has no reminders")
        scrollTo("Reset")?.tap()
        shot("tags-filter-reset")
        applyFilter(titled: "Filter Tags")
        assertTagCount(startsWith: "8 tags out of 8")
    }

    /// Whether a list row with this title is there, scrolling down to it. The label also carries the
    /// row's other text. By existence, not hittability: at the largest text a scroll can step past
    /// the middle of a tall row, and a row's middle can be under the bar.
    private func rowExists(_ title: String) -> Bool {
        let row = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "\(title), ")).firstMatch
        var scrolls = 0
        while !row.exists, scrolls < 8 {
            scroll(down: true)
            scrolls += 1
        }
        return row.exists
    }

    private func assertTagCount(startsWith text: String, line: UInt = #line) {
        let count = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", text)).firstMatch
        XCTAssert(count.exists, "No count starting \(text):\n\(app.debugDescription)", line: line)
    }

    /// The mockup's `tags-swipe`, `tags-delete` and the no-tags empty state (#139): Edit and Delete
    /// on the trailing swipe, nothing on the leading one, the rename sheet, the Delete question
    /// cancelled and then confirmed, and Back returning to the list where it was.
    func testTagsSwipe() {
        launch(.app)
        tab("Tags")
        swipe("#home")
        assertRoundTile("Edit", on: "Tags")
        assertRoundTile("Delete", on: "Tags")
        shot("tags-swipe")
        app.buttons["Edit"].firstMatch.tap()
        XCTAssert(app.navigationBars["Rename Tag"].waitForExistence(timeout: 3), "No Rename Tag sheet")
        dismissKeyboardTip()
        shot("tags-rename")

        // A new launch rather than closing the sheet: it holds the keyboard, and the bar's taps need the turn.
        launch(.app)
        tab("Tags")
        guard let home = scrollTo("#home") else {
            XCTFail("No #home:\n\(app.debugDescription)")
            return
        }
        swipeLeading(home)
        pause(0.8)
        XCTAssertFalse(app.buttons["Edit"].exists, "A leading swipe showed Edit")
        XCTAssertFalse(app.buttons["Delete"].exists, "A leading swipe showed Delete")

        // A new launch: on the simulator a right swipe opens a list row, on every screen (#139's Comments).
        launch(.app)
        tab("Tags")
        swipe("#home")
        app.buttons["Delete"].firstMatch.tap()
        deleteQuestion(titled: "Delete #home?", saying: "use this tag")
        shot("tags-delete")
        closeDeleteQuestion(titled: "Delete #home?")
        XCTAssertNotNil(scrollTo("#home", scrolls: 0), "Closing the question changed the list")

        swipe("#home")
        app.buttons["Delete"].firstMatch.tap()
        confirmDelete("Delete Tag", titled: "Delete #home?")
        XCTAssertNil(scrollTo("#home", scrolls: 0), "#home is still in the list")
        shot("tags-after-delete")

        launch(.app)
        tab("Tags")
        scroll(down: true)
        pause(0.8)
        guard let row = scrollTo("#morning") else {
            XCTFail("No #morning:\n\(app.debugDescription)")
            return
        }
        let frameBeforeOpening = row.frame
        row.tap()
        pause(0.8)
        back()
        pause(0.8)
        // Not in landscape: `back()` turns the phone for its tap, and turning moves the list.
        if !XCUIDevice.shared.orientation.isLandscape {
            XCTAssertEqual(scrollTo("#morning", scrolls: 0)?.frame, frameBeforeOpening, "Back moved the list")
        }

        launch(.noReminders)
        tab("Tags")
        shot("tags-empty", pages: 2)
    }

    /// #277: a Tags row's Delete question is up, and the row leaves the list under it, as when Has no
    /// reminders is on and its tag gets a reminder. Nothing on screen can remove a tag while the
    /// question covers it, so the harness does it when this test posts a Darwin notification
    /// (`ShotsSeed.giveSpareAReminderNotification`). The question goes with its row, deletes nothing, and
    /// the list and its count are right.
    func testTagsRowLeavesWithItsDeleteQuestionUp() {
        launch(.spareTag)
        tab("Tags")
        openFilter(titled: "Filter Tags")
        chooseInSheet("Has no reminders")
        applyFilter(titled: "Filter Tags")
        assertTagCount(startsWith: "1 tag out of 8")
        swipe("#spare")
        app.buttons["Delete"].firstMatch.tap()
        let question = deleteQuestion(titled: "Delete #spare?", saying: "use this tag")
        shot("tags-delete-row-leaves-before")

        // #spare gets a reminder, so the filter no longer shows it. The name is the harness's
        // `ShotsSeed.giveSpareAReminderNotification`, which this target can't import.
        notify_post("com.newreality.nudgeinator.shots.giveSpareAReminder")
        XCTAssert(question.waitForNonExistence(timeout: 5), "The Delete question stayed after its row left:\n\(app.debugDescription)")
        pause(1)
        XCTAssertEqual(app.state, .runningForeground, "The app isn't running after its row left")
        XCTAssert(app.tabBars.firstMatch.exists, "No tab bar after the row left")
        assertTagCount(startsWith: "0 tags out of 8")
        XCTAssertNil(scrollTo("#spare", scrolls: 0), "#spare is still in the filtered list")
        XCTAssert(app.staticTexts["No tags with this filter."].exists, "No no-match state:\n\(app.debugDescription)")
        shot("tags-delete-row-leaves-after")

        // Nothing was deleted: #spare and the seven others are all there.
        filterButtons.firstMatch.tap()
        XCTAssert(app.buttons["Clear All Filters"].waitForExistence(timeout: 3), "No Filter menu")
        app.buttons["Clear All Filters"].firstMatch.tap()
        pause(0.8)
        assertTagCount(startsWith: "8 tags out of 8")
        scrollToTop()
        // In the list's A to Z order: the lookup only scrolls down.
        for name in ["#appointments", "#health", "#home", "#money", "#morning", "#spare", "#travel", "#work"] {
            XCTAssertNotNil(scrollTo(name), "\(name) is missing from the list")
        }
        XCTAssertEqual(deleteQuestions.count, 0, "A Delete question came back")
    }

    /// #280: a Reminders row's Delete question is up, and the row leaves the list under it, as when the
    /// Nudging status is on and its reminder is marked Done. Nothing on screen can change a reminder
    /// while the question covers it, so the harness marks "Take the bins out" Done when this test posts a
    /// Darwin notification (`ShotsSeed.markTheBinsDoneNotification`). The question goes with its row,
    /// deletes nothing, and the list and its count are right.
    func testRemindersRowLeavesWithItsDeleteQuestionUp() {
        launch(.rowLeaves)
        tab("Reminders")
        openRemindersFilter()
        chooseInSheet("Nudging")
        applyRemindersFilter()
        // The count is read, not written in, so the test doesn't hold the seed's number of Nudging rows.
        let total = 14
        guard let before = shownReminderCount() else { return }
        XCTAssertEqual(before.total, total, "The walk's data isn't \(total) reminders")
        swipe("Take the bins out")
        app.buttons["Delete"].firstMatch.tap()
        let question = deleteQuestion(titled: "Delete “Take the bins out”?", saying: reminderDeleteMessage)
        shot("reminders-delete-row-leaves-before")

        // The bins are marked Done, so the Nudging status no longer shows them. The name is the
        // harness's `ShotsSeed.markTheBinsDoneNotification`, which this target can't import.
        notify_post("com.newreality.nudgeinator.shots.markTheBinsDone")
        XCTAssert(question.waitForNonExistence(timeout: 5), "The Delete question stayed after its row left:\n\(app.debugDescription)")
        pause(1)
        XCTAssertEqual(app.state, .runningForeground, "The app isn't running after its row left")
        XCTAssert(app.tabBars.firstMatch.exists, "No tab bar after the row left")
        let after = shownReminderCount()
        XCTAssertEqual(after?.shown, before.shown - 1, "The count didn't drop by the one row that left")
        XCTAssertEqual(after?.total, total, "A reminder was deleted")
        XCTAssertNil(scrollTo("Take the bins out", scrolls: 0), "The bins are still in the Nudging list")
        shot("reminders-delete-row-leaves-after")

        // Nothing was deleted: with the filter cleared all 14 are listed, the bins among them.
        filterButtons.firstMatch.tap()
        XCTAssert(app.buttons["Clear All Filters"].waitForExistence(timeout: 3), "No Filter menu")
        app.buttons["Clear All Filters"].firstMatch.tap()
        pause(0.8)
        let cleared = shownReminderCount()
        XCTAssertEqual(cleared?.shown, total, "Not every reminder is listed")
        XCTAssertEqual(cleared?.total, total, "A reminder was deleted")
        scrollToTop()
        XCTAssertNotNil(scrollTo("Take the bins out"), "The bins were deleted")
        XCTAssertEqual(deleteQuestions.count, 0, "A Delete question came back")
    }

    /// The header row's count, "3 reminders out of 14": the reminders shown and every reminder.
    /// Scrolls to the top, where the header is. Fails the test and returns nil when there is none.
    private func shownReminderCount(line: UInt = #line) -> (shown: Int, total: Int)? {
        scrollToTop()
        let count = app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", #"\d+ reminders? out of \d+"#)).firstMatch
        guard count.waitForExistence(timeout: 3) else {
            XCTFail("No reminder count:\n\(app.debugDescription)", line: line)
            return nil
        }
        let numbers = count.label.split(separator: " ").compactMap { Int($0) }
        guard numbers.count == 2 else {
            XCTFail("Can't read the count \(count.label)", line: line)
            return nil
        }
        return (numbers[0], numbers[1])
    }

    /// The mockup's `reminders` and `reminders-empty`: every reminder in creation-date order, a
    /// row in each status, then a row's details pushed on the tab (#109).
    func testReminders() {
        launch(.app)
        tab("Reminders")
        shot("reminders", pages: 20, stopsAtEnd: true)
        // A new launch rather than scrolling back: at the largest text four drags don't reach the top.
        launch(.app)
        tab("Reminders")
        tapText("Pay rent")
        shot("reminders-details")
        launch(.noReminders)
        tab("Reminders")
        shot("reminders-empty")
    }

    /// What the mockup shows for each seeded reminder (its status, and the minutes from its 8:20 AM
    /// when the row's day is checked too), at times of day on both sides of midnight and of the 1 AM
    /// hour a daylight saving change repeats (#297). The seed places every time as an offset from
    /// "now", so the statuses must not depend on the hour. Writes what the rows said to
    /// `seed-statuses.txt`, so the statuses at each time are on record.
    func testSeedHoldsAtAnyHour() {
        let expected: [(title: String, status: String, minutes: Double?)] = [
            ("Take the bins out", "Nudging", -50),
            ("Reply to Alex about the lease", "Nudging", -10),
            ("Morning meds", "Coming up", nil),
            ("Stretch break", "Coming up", nil),
            ("Water the plants", "Coming up", 580),
            ("Pay rent", "Coming up", nil),
            ("Dentist appointment", "Coming up", nil),
            ("Renew passport", "Done", nil),
            ("Team stand-up", "Coming up", nil),
            ("Send the weekly status update", "Coming up", nil),
            ("Walk the dog", "Coming up", nil),
            ("Call Grandma", "Paused", nil),
            ("Book the car service", "Missed", nil),
            ("Physio exercises", "Skipped", nil)
        ]
        let calendar = Calendar.current
        var report = ""
        for time in ["00:30", "01:30", "08:20", "23:50"] {
            launch(.app, now: time)
            tab("Reminders")
            let parts = time.split(separator: ":").compactMap { Int($0) }
            var today = calendar.dateComponents([.year, .month, .day], from: .now)
            (today.hour, today.minute) = (parts[0], parts[1])
            let now = calendar.date(from: today)!
            let labels = rowLabels(of: expected.map(\.title))
            for (title, status, minutes) in expected {
                guard let label = labels[title] else {
                    XCTFail("No row for \(title) at \(time)")
                    report += "\(time) | \(title) | no row\n"
                    continue
                }
                report += "\(time) | \(label)\n"
                let fields = label.components(separatedBy: ", ")
                XCTAssertEqual(fields.dropFirst().first, status, "\(title) at \(time): \(label)")
                guard let minutes else { continue }
                let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: now.addingTimeInterval(minutes * 60))).day
                let day = ["-1": "Yesterday", "0": "Today", "1": "Tomorrow"][days.map(String.init) ?? ""]
                XCTAssertEqual(fields.dropFirst(2).first, day, "\(title)'s day at \(time): \(label)")
            }
        }
        try? report.write(to: directory.appending(path: "seed-statuses.txt"), atomically: true, encoding: .utf8)
    }

    /// The label of each row in the Reminders list that starts with one of `titles`, scrolling down
    /// from the top until each has been seen.
    private func rowLabels(of titles: [String]) -> [String: String] {
        var found: [String: String] = [:]
        scrollToTop()
        for _ in 0..<14 {
            for title in titles where found[title] == nil {
                let row = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "\(title), ")).firstMatch
                if row.exists { found[title] = row.label }
            }
            if found.count == titles.count { break }
            scroll(down: true)
        }
        return found
    }

    /// `details-delete` (#276, #286): the details page's Delete Reminder asks with the system's
    /// confirmation dialog, its title showing. Closing it (a tap outside the popover, or Cancel on
    /// an action sheet) keeps the reminder on its page; Delete Reminder deletes it and leaves the page.
    func testDetailsDelete() {
        launch(.app)
        tab("Reminders")
        tapText("Pay rent")
        tapText("Delete Reminder")
        deleteQuestion(titled: "Delete “Pay rent”?", saying: reminderDeleteMessage)
        shot("details-delete")
        closeDeleteQuestion(titled: "Delete “Pay rent”?")
        XCTAssertNotNil(scrollTo("Delete Reminder", scrolls: 0), "Closing the question left the details page")
        tapText("Delete Reminder")
        confirmDelete("Delete Reminder", titled: "Delete “Pay rent”?")
        XCTAssertNil(scrollTo("Pay rent", scrolls: 0), "Pay rent is still in the list")
        shot("details-after-delete")
    }

    /// The Delete Reminder question's message, the same wherever it's asked. A copy of the app's
    /// string, which this target can't import: change both together.
    private let reminderDeleteMessage = "This deletes its history too, and cancels any nudges and alarms."

    /// The delete question titled `title` (#286), the system's confirmation dialog. XCUITest lists
    /// it among `sheets`, as a popover and as an action sheet alike.
    private func deleteQuestionElement(titled title: String, line: UInt = #line) -> XCUIElement {
        let question = app.sheets[title]
        XCTAssert(question.waitForExistence(timeout: 3), "No question \(title):\n\(app.debugDescription)", line: line)
        return question
    }

    /// Any delete question at all: none of the delete questions' titles starts "Delete".
    private var deleteQuestions: XCUIElementQuery {
        app.sheets.matching(NSPredicate(format: "label BEGINSWITH %@", "Delete "))
    }

    /// Waits for the delete question titled `title` and checks its message contains `message`. The
    /// form iOS chose is recorded in the test's activity log ("Delete question …: popover"), since a
    /// swipe tile or VoiceOver action has no button for a popover to point at.
    @discardableResult
    private func deleteQuestion(titled title: String, saying message: String, line: UInt = #line) -> XCUIElement {
        let question = deleteQuestionElement(titled: title, line: line)
        let shown = question.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", message)).firstMatch
        XCTAssert(shown.exists, "The question \(title) doesn't say \(message):\n\(app.debugDescription)", line: line)
        let form = app.popovers.firstMatch.exists ? "popover" : "action sheet"
        XCTContext.runActivity(named: "Delete question \(title): \(form)") { _ in }
        return question
    }

    /// Closes the delete question titled `title` without deleting: a tap outside the popover, or the
    /// action sheet's Cancel. A popover that is up must have its own dismiss region, so a missing
    /// one fails here instead of falling through to Cancel. Checks it closed.
    private func closeDeleteQuestion(titled title: String, line: UInt = #line) {
        let question = deleteQuestionElement(titled: title, line: line)
        if app.popovers.firstMatch.exists {
            // The window's far corner: at the largest text in portrait the popover fills the screen,
            // and a tap further in lands on its Delete button (#285).
            XCTAssert(tapOutsidePopover(waiting: 1, at: CGVector(dx: 0.97, dy: 0.97)), "The popover has no dismiss region:\n\(app.debugDescription)", line: line)
        } else {
            let cancel = question.buttons["Cancel"]
            XCTAssert(cancel.exists, "No way out of \(title):\n\(app.debugDescription)", line: line)
            cancel.tap()
        }
        XCTAssert(question.waitForNonExistence(timeout: 3), "The question \(title) stayed up:\n\(app.debugDescription)", line: line)
        pause(0.8)
    }

    /// Chooses the delete question's destructive `button` and checks the question closed.
    private func confirmDelete(_ button: String, titled title: String, line: UInt = #line) {
        let question = deleteQuestionElement(titled: title, line: line)
        question.buttons[button].tap()
        XCTAssert(question.waitForNonExistence(timeout: 3), "The question \(title) stayed up", line: line)
        pause(1)
    }

    /// Adds a reminder through the New Reminder form.
    private func addReminder(titled title: String) {
        openSheet("New Reminder", title: "New Reminder")
        dismissKeyboardTip()
        let field = app.textFields.firstMatch
        XCTAssert(field.waitForExistence(timeout: 3), "No title field")
        field.tap()
        field.typeText(title)
        hideKeyboard()
        let add = app.buttons["Add"].firstMatch
        XCTAssert(add.waitForExistence(timeout: 3), "No Add button")
        add.tap()
        pause(1)
    }

    /// `reminders-after-last-delete` (#249): with a search typed, the last reminder is deleted and
    /// the empty state shows. A reminder added afterwards shows, though it doesn't match the old
    /// search.
    func testRemindersAfterTheLastDelete() {
        launch(.noReminders)
        addReminder(titled: "Zebra")
        tab("Reminders")
        let field = app.searchFields.firstMatch
        XCTAssert(field.waitForExistence(timeout: 3), "No search field")
        field.tap()
        field.typeText("Zebra")
        hideKeyboard()
        swipe("Zebra")
        app.buttons["Delete"].firstMatch.tap()
        confirmDelete("Delete Reminder", titled: "Delete “Zebra”?")
        XCTAssert(app.staticTexts["No Reminders"].waitForExistence(timeout: 3), "No empty state after the last delete")
        shot("reminders-after-last-delete")
        addReminder(titled: "Apple")
        tab("Reminders")
        XCTAssertNotNil(scrollTo("Apple", scrolls: 2), "The old search hid the new reminder")
        shot("reminders-after-last-delete-added")
    }

    /// Opens a row's trailing swipe, scrolling to the row first. On Now and My Day, which have no
    /// Delete to look for, it swipes all three times; a swipe on an open row leaves it open. On
    /// Sent, `person` is who it went to, since a row's label there leads with them.
    private func swipe(_ title: String, sentTo person: String? = nil) {
        scrollToTop()
        guard let found = scrollTo(title) else {
            XCTFail("No \(title):\n\(app.debugDescription)")
            return
        }
        // With a tall row's middle hidden the query finds its title, too small a target to swipe (#285).
        let lead = [person, title].compactMap { $0 }.joined(separator: ", ")
        let rowButton = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "\(lead), ")).firstMatch
        var row = found.elementType != .button && rowButton.exists ? rowButton : found
        // At the largest text four scrolls up can leave the first row under the bar.
        var tries = 0
        while row.frame.minY < app.navigationBars.firstMatch.frame.maxY, tries < 8 {
            scroll(down: false)
            tries += 1
        }
        // A swipe that starts behind the tab bar moves the tab bar's selection instead.
        let tabBar = app.tabBars.firstMatch
        tries = 0
        while tabBar.exists, row.frame.midY > tabBar.frame.minY, tries < 4 {
            scroll(down: true)
            tries += 1
        }
        // In landscape a row's middle can sit under a pinned control, which takes the swipe.
        if dragClearOfPinnedControls(row), row === found {
            guard let again = scrollTo(title, scrolls: 0) else {
                XCTFail("No \(title) after the drag:\n\(app.debugDescription)")
                return
            }
            row = again
        }
        // With another row's actions still open, the first swipe only closes them.
        func opened() -> Bool {
            let delete = app.buttons["Delete"].firstMatch
            return delete.exists && row.frame.minY...row.frame.maxY ~= delete.frame.midY
        }
        for _ in 0..<3 where !opened() {
            swipeTrailing(row)
            pause(0.8)
        }
    }

    /// A swipe from the row's trailing edge toward its leading edge, which opens its trailing actions.
    private func swipeTrailing(_ row: XCUIElement) {
        isRightToLeft ? row.swipeRight() : row.swipeLeft()
    }

    /// A swipe toward the row's trailing edge, which would open leading actions.
    private func swipeLeading(_ row: XCUIElement) {
        isRightToLeft ? row.swipeLeft() : row.swipeRight()
    }

    /// The mockup's `reminders-sort-menu`, `reminders-newest` and `reminders-due-date` (#115): the
    /// bar's Sort menu open at Created, Oldest First, then Newest First chosen, then Due
    /// Date, Latest First chosen, with the menu open again to show it checked.
    func testRemindersSort() {
        launch(.app)
        tab("Reminders")
        let sort = app.buttons["Sort"].firstMatch
        sort.tap()
        shot("reminders-sort-menu")
        app.buttons["Newest First"].firstMatch.tap()
        shot("reminders-newest")
        sort.tap()
        pause(0.5)
        app.buttons["Latest First"].firstMatch.tap()
        pause(0.5)
        shot("reminders-due-date", pages: 2)
        scrollToTop()
        sort.tap()
        shot("reminders-sort-menu-due-date")
    }

    /// The mockup's `reminders-swipe-nudging`, `reminders-swipe-other`, `reminders-delete` and
    /// `reminders-after-done` (#110): the trailing swipe on a Nudging and a Coming up row, the
    /// Delete question (cancelled), then Done from the swipe, which leaves the row in place.
    func testRemindersSwipe() {
        launch(.app)
        tab("Reminders")
        swipe("Take the bins out")
        shot("reminders-swipe-nudging")
        swipe("Water the plants")
        shot("reminders-swipe-other")
        // A new launch rather than scrolling back: at the largest text four drags don't reach the top.
        launch(.app)
        tab("Reminders")
        swipe("Pay rent")
        app.buttons["Delete"].firstMatch.tap()
        deleteQuestion(titled: "Delete “Pay rent”?", saying: reminderDeleteMessage)
        shot("reminders-delete")
        closeDeleteQuestion(titled: "Delete “Pay rent”?")
        XCTAssert(rowExists("Pay rent"), "Closing the question deleted the reminder:\n\(app.debugDescription)")
        swipe("Take the bins out")
        app.buttons["Done"].firstMatch.tap()
        shot("reminders-after-done")
    }

    /// The swipe tile is one 50 pt circle on every screen, on a tall row and a short one, with
    /// Done alone and beside Delete (#126). The system sets its shape, so no unit test can see it.
    func testSwipeTileShape() {
        launch(.app)
        swipe("Take the bins out")
        assertRoundTile("Done", on: "Now")
        tab("My Day")
        swipe("Take the bins out")
        assertRoundTile("Done", on: "My Day")
        tab("Reminders")
        swipe("Take the bins out")
        assertRoundTile("Done", on: "Reminders, tags")
        assertRoundTile("Delete", on: "Reminders, tags")
        shot("reminders-tile-tags")
        // Two lines of title, so a tall row.
        swipe("Reply to Alex about the lease")
        assertRoundTile("Done", on: "Reminders, tall row")
        assertRoundTile("Delete", on: "Reminders, tall row")
        // A new launch rather than scrolling back: at the largest text four drags don't reach the top.
        launch(.app)
        tab("Reminders")
        swipe("Send the weekly status update")
        assertRoundTile("Delete", on: "Reminders, two-line title")
        // No tags: the list's shortest row.
        launch(.app)
        tab("Reminders")
        swipe("Call Grandma")
        assertRoundTile("Delete", on: "Reminders, no tags")
        shot("reminders-tile-no-tags")
    }

    /// The header row reads every tag, on the screen and above the rows, and `first` is above `second`.
    private func assertTagHeaderAndTopRows(_ first: String, _ second: String, line: UInt = #line) {
        let count = app.staticTexts["7 tags out of 7"].firstMatch
        XCTAssert(count.waitForExistence(timeout: 3), "No header row:\n\(app.debugDescription)", line: line)
        func row(_ label: String) -> XCUIElement {
            app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "\(label), ")).firstMatch
        }
        let (top, next) = (row(first), row(second))
        XCTAssert(top.exists && next.exists, "No \(first) or \(second):\n\(app.debugDescription)", line: line)
        XCTAssertLessThanOrEqual(count.frame.maxX, app.windows.firstMatch.frame.maxX, "The header row runs off the right edge", line: line)
        XCTAssertGreaterThanOrEqual(count.frame.minX, app.windows.firstMatch.frame.minX, "The header row runs off the left edge", line: line)
        XCTAssertLessThanOrEqual(count.frame.maxY, top.frame.minY, "The header row overlaps \(first)", line: line)
        XCTAssertLessThan(top.frame.minY, next.frame.minY, "\(first) isn't above \(second)", line: line)
    }

    /// Checks the open tile named `label` is a 50 pt circle. It is the button with that name nearest
    /// the trailing edge, since Now and My Day have a Done button too. `place` names the row for the failure.
    private func assertRoundTile(_ label: String, on place: String, line: UInt = #line) {
        let tiles = app.buttons.matching(NSPredicate(format: "label == %@", label)).allElementsBoundByIndex
        // Larger is nearer the trailing edge.
        let towardTrailing = { (tile: XCUIElement) in self.isRightToLeft ? -tile.frame.minX : tile.frame.maxX }
        guard let tile = tiles.filter({ $0.isHittable }).max(by: { towardTrailing($0) < towardTrailing($1) }) else {
            XCTFail("No \(label) tile on \(place)", line: line)
            return
        }
        XCTAssertEqual(tile.frame.width, 50, accuracy: 0.5, "\(label) on \(place): \(tile.frame)", line: line)
        XCTAssertEqual(tile.frame.height, 50, accuracy: 0.5, "\(label) on \(place): \(tile.frame)", line: line)
    }

    /// The Filter button of Reminders and Tags, and with a filter on its menu, which also has an
    /// item named Filter: the button is the topmost.
    private var filterButtons: XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "label == %@", "Filter"))
    }

    /// Opens the Reminders filter sheet: with filters on, through the menu's Filter.
    private func openRemindersFilter() {
        openFilter(titled: "Filter Reminders")
    }

    /// Opens the tab's filter sheet: with a filter on, through the menu's Filter.
    private func openFilter(titled title: String) {
        barTap {
            filterButtons.firstMatch.tap()
            if app.buttons["Clear All Filters"].waitForExistence(timeout: 2) {
                filterButtons.allElementsBoundByIndex.max { $0.frame.minY < $1.frame.minY }?.tap()
            }
            XCTAssert(app.navigationBars[title].waitForExistence(timeout: 3), "No \(title) sheet")
        }
    }

    private func applyRemindersFilter() {
        applyFilter(titled: "Filter Reminders")
    }

    private func applyFilter(titled title: String) {
        barTap { app.navigationBars[title].buttons["Apply"].tap() }
        pause(0.5)
    }

    private func swipeRemindersFilterDown() {
        swipeSheetDown(titled: "Filter Reminders")
    }

    /// A drag from the sheet's bar down most of the screen: `swipeDown()` on the bar is too short to
    /// close it.
    private func swipeSheetDown(titled title: String) {
        let bar = app.navigationBars[title]
        let from = bar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: 600)), withVelocity: .fast, thenHoldForDuration: 0)
    }

    /// Closes the discard question without discarding (#278), and checks it closed and left the sheet
    /// open. From the ✕ iOS draws it as a popover with Discard Changes alone, closed by a tap outside
    /// it: the popover's own dismiss region, which is there even when the popover fills the screen at
    /// the largest text. Where iOS draws an action sheet instead, its Cancel is the way out.
    private func keepEditing(titled title: String, line: UInt = #line) {
        // A corner: at the largest text the popover covers the window's middle, and in landscape
        // with the keyboard up the middle is the keyboard's edge (#285). The top corner no longer
        // closes it on the iOS 27.2 simulator, where the bottom one does (#488), so each corner is
        // tried in turn until the question closes.
        let corners = [CGVector(dx: 0.97, dy: 0.03), CGVector(dx: 0.97, dy: 0.97), CGVector(dx: 0.03, dy: 0.97)]
        if app.otherElements["PopoverDismissRegion"].waitForExistence(timeout: 1) {
            for corner in corners {
                _ = tapOutsidePopover(at: corner)
                if app.buttons["Discard Changes"].waitForNonExistence(timeout: 3) { break }
            }
        } else {
            let cancel = app.sheets.buttons["Cancel"].firstMatch
            XCTAssert(cancel.exists, "No way out of the discard question:\n\(app.debugDescription)", line: line)
            cancel.tap()
        }
        XCTAssert(app.buttons["Discard Changes"].waitForNonExistence(timeout: 3), "The discard question stayed up", line: line)
        XCTAssert(app.navigationBars[title].exists, "Leaving the discard question closed the sheet", line: line)
    }

    /// Taps an open popover's own dismiss region, a tap outside it, if one shows within `waiting`
    /// seconds; returns whether it did. The tap goes to the region's middle unless `offset` says
    /// otherwise: on the iOS 27.0 simulator in landscape the middle didn't close the details page's
    /// delete popover (#286), where a corner did.
    private func tapOutsidePopover(waiting: TimeInterval = 0, at offset: CGVector = CGVector(dx: 0.5, dy: 0.5)) -> Bool {
        let outside = app.otherElements["PopoverDismissRegion"].firstMatch
        guard waiting > 0 ? outside.waitForExistence(timeout: waiting) : outside.exists else { return false }
        outside.coordinate(withNormalizedOffset: offset).tap()
        return true
    }

    /// Taps Discard Changes in the discard question (#278) and checks the sheet closed.
    private func discardChanges(titled title: String, line: UInt = #line) {
        app.buttons["Discard Changes"].firstMatch.tap()
        XCTAssert(app.navigationBars[title].waitForNonExistence(timeout: 3), "Discard Changes left the sheet open", line: line)
    }

    /// Taps the Cancel of a sheet with changes and checks it asked first, with its title showing.
    private func askToDiscard(titled title: String, line: UInt = #line) {
        tapCancel(titled: title)
        XCTAssert(app.buttons["Discard Changes"].waitForExistence(timeout: 3), "Cancel didn't ask first:\n\(app.debugDescription)", line: line)
        XCTAssert(app.staticTexts["Are you sure you want to discard these changes?"].exists, "The discard question's title isn't showing", line: line)
    }

    /// Taps the Cancel of a sheet with no changes, and checks it closed without asking.
    private func closeUnchangedSheet(titled title: String, line: UInt = #line) {
        tapCancel(titled: title)
        pause(0.8)
        XCTAssertFalse(app.buttons["Discard Changes"].exists, "Cancel asked with no changes", line: line)
        XCTAssertFalse(app.navigationBars[title].exists, "Cancel didn't close the unchanged sheet", line: line)
    }

    /// A sheet's Cancel, the `xmark`, first in its bar.
    private func tapCancel(titled title: String) {
        barTap { app.navigationBars[title].buttons.element(boundBy: 0).tap() }
    }

    /// A date picker's calendar is a popover: a tap outside closes it. At the largest text it can
    /// fill the screen, so the tap goes to the popover's own dismiss region. Without one (portrait
    /// and landscape), the tap goes to the middle of the sheet's bar, between Cancel and Apply,
    /// which the calendar never covers: a tap low in the window landed on Reset in landscape and
    /// cleared the draft, and in portrait the calendar covers the Due Date header.
    private func closeDatePicker(titled title: String) {
        if !tapOutsidePopover() {
            app.navigationBars[title].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
        pause(0.8)
    }

    /// Chooses a row of the open sheet, which scrolls to it.
    private func chooseInSheet(_ label: String) {
        tapText(label, inSheet: true)
    }

    /// A tap at a switch's center doesn't flip it (#114), so this one goes near its end.
    private func tapSwitchEnd(_ row: XCUIElement) {
        row.coordinate(withNormalizedOffset: CGVector(dx: isRightToLeft ? 0.15 : 0.85, dy: 0.5)).tap()
    }

    /// Flips the switch labelled `label`. A tap near its end doesn't flip it in landscape (iOS 27.0
    /// simulator), so the phone is turned to portrait for it and back, which moves the list, so this
    /// scrolls to the row again.
    private func flipSwitch(_ label: String) {
        barTap {
            XCTAssertNotNil(scrollTo(label), "No \(label):\n\(app.debugDescription)")
            // By type: the row's title shares the label, and comes first on iOS 26.5.
            let row = app.switches[label].firstMatch
            let before = row.value as? String
            tapSwitchEnd(row)
            pause(0.8)
            XCTAssertNotEqual(row.value as? String, before, "\(label) didn't flip")
        }
        XCTAssertNotNil(scrollTo(label), "No \(label):\n\(app.debugDescription)")
    }

    /// Opens a Due Date picker's calendar. By type, since its switch and title share its label (#114).
    private func openDatePicker(_ label: String) {
        guard let picker = app.datePickers.matching(identifier: label).allElementsBoundByIndex.first(where: { $0.isHittable }) else {
            XCTFail("No \(label) picker:\n\(app.debugDescription)")
            return
        }
        picker.tap()
        pause(0.8)
    }

    /// The filter sheet's Due Date section (#114): with no end, one end and both, a picker's calendar
    /// bounded by the other end, then Apply's badge and Clear All Filters taking it off.
    func testRemindersDueDate() {
        launch(.app)
        tab("Reminders")
        openRemindersFilter()
        XCTAssertNotNil(scrollTo("To"), "No Due Date section:\n\(app.debugDescription)")
        shot("reminders-due-date-none")

        flipSwitch("From")
        shot("reminders-due-date-one-end")
        flipSwitch("To")
        shot("reminders-due-date-both")
        // In the pass, the shot's audit can scroll the sheet: down to the From picker again. Not
        // scrollBackAfterAudit, whose drags down would pull at the sheet.
        if isAuditing { _ = scrollTo("From") }
        openDatePicker("From")
        shot("reminders-due-date-picker")
        closeDatePicker(titled: "Filter Reminders")

        applyRemindersFilter()
        shot("reminders-due-date-badge")
        // Not `barTap`: turning the phone back closes the menu. Bar buttons took taps in landscape on
        // iOS 27.0; iOS 26.5, which runs landscape again (#300), hasn't been checked for this.
        filterButtons.firstMatch.tap()
        XCTAssert(app.buttons["Clear All Filters"].waitForExistence(timeout: 3), "No Filter menu")
        app.buttons["Clear All Filters"].firstMatch.tap()
        pause(0.5)
        shot("reminders-due-date-cleared")
    }

    /// The mockup's `reminders-filter`, `reminders-filter-badge`, `reminders-filter-menu`,
    /// `reminders-status-nudging` and `reminders-no-match-filters` (#113): the sheet, a swipe down
    /// closing a clean draft and holding a changed one, the prompt from Cancel, Apply, the badge and
    /// menu, Reset, every Nudging row marked Done under the Status, and Clear Filters.
    func testRemindersFilter() {
        launch(.app)
        tab("Reminders")
        shot("reminders-bar")
        openRemindersFilter()
        shot("reminders-filter", pages: 3, stopsAtEnd: true)

        // A clean draft just closes, and a swipe that closes it leaves the button working.
        swipeRemindersFilterDown()
        pause(1)
        XCTAssertFalse(app.navigationBars["Filter Reminders"].exists, "A swipe down on a clean draft didn't close the sheet")
        openRemindersFilter()

        chooseInSheet("Nudging")
        chooseInSheet("Firm")
        shot("reminders-filter-chosen")
        askToDiscard(titled: "Filter Reminders")
        shot("reminders-filter-discard")
        keepEditing(titled: "Filter Reminders")

        // A changed draft holds the sheet: the swipe springs back, as the reminder form's does.
        swipeRemindersFilterDown()
        pause(1)
        XCTAssert(app.navigationBars["Filter Reminders"].exists, "A swipe down lost a changed draft")

        // Discard Changes drops the draft: the sheet opens again unchanged, so Cancel closes it
        // without asking.
        askToDiscard(titled: "Filter Reminders")
        discardChanges(titled: "Filter Reminders")
        openRemindersFilter()
        closeUnchangedSheet(titled: "Filter Reminders")
        openRemindersFilter()
        chooseInSheet("Nudging")
        applyRemindersFilter()
        shot("reminders-status-nudging")
        // Not `barTap`: turning the phone back closes the menu. Bar buttons took taps in landscape on
        // iOS 27.0; iOS 26.5, which runs landscape again (#300), hasn't been checked for this.
        filterButtons.firstMatch.tap()
        XCTAssert(app.buttons["Clear All Filters"].waitForExistence(timeout: 3), "No Filter menu")
        shot("reminders-filter-menu")
        app.buttons["Clear All Filters"].firstMatch.tap()
        pause(0.5)
        shot("reminders-filter-cleared")

        // Reset clears the draft. Applying the empty draft changes nothing.
        openRemindersFilter()
        chooseInSheet("Firm")
        scrollTo("Reset")?.tap()
        shot("reminders-filter-reset")
        applyRemindersFilter()

        // A chosen tag is bold on its rows.
        openRemindersFilter()
        chooseInSheet("#home")
        applyRemindersFilter()
        shot("reminders-filter-tag")
        // Not `barTap`: turning the phone back closes the menu. Bar buttons took taps in landscape on
        // iOS 27.0; iOS 26.5, which runs landscape again (#300), hasn't been checked for this.
        filterButtons.firstMatch.tap()
        XCTAssert(app.buttons["Clear All Filters"].waitForExistence(timeout: 3), "No Filter menu")
        app.buttons["Clear All Filters"].firstMatch.tap()
        pause(0.5)

        openRemindersFilter()
        chooseInSheet("Nudging")
        applyRemindersFilter()
        // Which rows are Nudging depends on the time of day the walk runs.
        let nudging = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", ", Nudging,"))
        var marked = 0
        while let label = nudging.allElementsBoundByIndex.first?.label, marked < 6 {
            swipe(label.components(separatedBy: ", Nudging,")[0])
            app.buttons["Done"].firstMatch.tap()
            pause(0.8)
            marked += 1
        }
        shot("reminders-no-match-filters")
        // At the largest text, under the search field, the button starts below the screen.
        guard let clear = scrollTo("Clear Filters") else {
            XCTFail("No Clear Filters:\n\(app.debugDescription)")
            return
        }
        clear.tap()
        pause(0.8)
        scrollBackAfterAudit() // as after Clear Search: the walk checks Clear Filters' own return
        shot("reminders-filters-cleared")
        assertListAtTop(below: app.searchFields.firstMatch, after: "Clear Filters")
    }

    /// The mockup's `reminders-search` (#112): the field empty under the title, with text, then a
    /// search that finds nothing, alone and under a filter, each cleared from the empty state's
    /// button. The bar stays during a search, so Filter and Sort can still be reached (#113).
    func testRemindersSearch() {
        launch(.app)
        tab("Reminders")
        shot("reminders-search-empty")
        let field = app.searchFields.firstMatch
        XCTAssert(field.waitForExistence(timeout: 5), "No search field:\n\(app.debugDescription)")
        field.tap()
        field.typeText("pill")
        pause(0.5)
        XCTAssert(filterButtons.firstMatch.isHittable, "The bar's Filter button left during a search:\n\(app.debugDescription)")
        XCTAssert(app.buttons["Sort"].firstMatch.isHittable, "The bar's Sort button left during a search:\n\(app.debugDescription)")
        shot("reminders-search-text")
        field.typeText("zzz")
        pause(0.5)
        shot("reminders-no-match-search")
        let clearSearch = app.buttons["Clear Search"].firstMatch
        XCTAssert(clearSearch.exists, "No Clear Search:\n\(app.debugDescription)")
        clearSearch.tap()
        pause(0.8)
        // The audit of the no-match screen scrolled the list under it. So in the pass the check
        // below sees the scroll back, not Clear Search's own return to the top: the walk checks that.
        scrollBackAfterAudit()
        shot("reminders-search-cleared")
        assertListAtTop(below: field, after: "Clear Search")
        openRemindersFilter()
        chooseInSheet("Nudging")
        applyRemindersFilter()
        field.tap()
        field.typeText("zzz")
        pause(0.5)
        shot("reminders-no-match-search-status")
        let clearBoth = app.buttons["Clear Search and Filters"].firstMatch
        XCTAssert(clearBoth.exists, "No Clear Search and Filters:\n\(app.debugDescription)")
        clearBoth.tap()
        pause(0.8)
        scrollBackAfterAudit()
        shot("reminders-search-status-cleared")
        assertListAtTop(below: field, after: "Clear Search and Filters")
        // Cancel ends the search in one tap on both iOS versions: the Search button's X took three
        // on iOS 27.0, which is why that design went (#113).
        field.tap()
        field.typeText("pill")
        pause(0.5)
        let cancel = app.buttons.matching(NSPredicate(format: "label ==[c] %@ OR label ==[c] %@", "cancel", "close")).firstMatch
        XCTAssert(cancel.exists, "No Cancel:\n\(app.debugDescription)")
        cancel.tap()
        pause(1)
        shot("reminders-search-closed")
        XCTAssertFalse(app.keyboards.firstMatch.exists, "One tap on Cancel left the keyboard up")
        XCTAssertFalse(cancel.exists, "One tap on Cancel left the search open")
        XCTAssert(filterButtons.firstMatch.isHittable, "Cancel left the bar without its Filter button:\n\(app.debugDescription)")
    }

    /// Clearing returns the list to its top, so the count is on screen and not behind the field. It
    /// compares positions because a tap on the count would still land behind the field (#112).
    private func assertListAtTop(below field: XCUIElement, after button: String, line: UInt = #line) {
        let count = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "out of")).firstMatch
        XCTAssert(count.exists, "No count after \(button):\n\(app.debugDescription)", line: line)
        XCTAssertGreaterThanOrEqual(count.frame.minY, field.frame.maxY, "After \(button), the count is behind the search field", line: line)
        // The bar ends 10 to 15 pt below the field, so this catches a list that stopped short with
        // the count just clear of the field, as it did at the largest text (#135).
        let bar = app.navigationBars.firstMatch
        XCTAssertGreaterThanOrEqual(count.frame.minY, bar.frame.maxY, "After \(button), the list stopped short of its top", line: line)
    }

    /// The Quiet Hours page (#498, the Add Button mockup): the empty state with its plus, Quiet Now
    /// on and off, the Add Schedule sheet, and the list with Quiet Now on. Writes what the Quiet Now
    /// switch exposes to VoiceOver to `quiet-hours-accessibility.txt`. The empty state is shot in
    /// dark too, for measuring its hint's contrast (#610).
    func testQuietHours() {
        launch(.app, dark: true)
        tab("Settings")
        tapText("Quiet Hours")
        shot("quiet-hours-empty-dark")
        launch(.app)
        tab("Settings")
        tapText("Quiet Hours")
        shot("quiet-hours-empty")
        let quietNow = app.switches["Quiet Now"]
        XCTAssert(quietNow.waitForExistence(timeout: 3), "No Quiet Now switch:\n\(app.debugDescription)")
        try? quietNow.debugDescription.write(to: directory.appending(path: "quiet-hours-accessibility.txt"), atomically: true, encoding: .utf8)
        // The switch itself, at the row's right end: the middle is the label, which doesn't toggle.
        func flipQuietNow() {
            app.switches["Quiet Now"].coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
            pause(0.5)
        }
        flipQuietNow()
        shot("quiet-hours-empty-now-on")
        flipQuietNow()
        openSheet("Add Schedule", title: "Add Schedule")
        shot("quiet-hours-add-sheet")
        barTap { app.buttons["Add"].tap() }
        pause(0.8)
        shot("quiet-hours-list")
        flipQuietNow()
        shot("quiet-hours-list-now-on")
        // The holding banner (#499) on each tab that has it, while Quiet Now is on.
        for (title, name) in [("Now", "now"), ("My Day", "myday"), ("Reminders", "reminders")] {
            tab(title)
            let banner = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "Quiet hours are holding nudges")).firstMatch
            XCTAssert(banner.waitForExistence(timeout: 3), "No holding banner on \(title):\n\(app.debugDescription)")
            shot("\(name)-quiet-now-banner")
        }
        // How Quiet Hours Work (#468), from its Settings row.
        launch(.app)
        tab("Settings")
        tapText("How Quiet Hours Work")
        tutorialShots("tutorial-how-quiet-hours-work", pages: 4)
    }

    func testSettings() {
        launch(.app)
        tab("Settings")
        shot("settings", pages: 3)
        tapText("About")
        shot("settings-about", pages: 2)
        back()
        tapText("Default Pace")
        shot("settings-default-pace")
        // A new wait, which the row under the label shows on return.
        // The row's button, "Every, 10 min": a tap on its "Every" text doesn't open the menu.
        tapButton(containing: "Every, ", inSheet: true)
        // Without scrolling to the top first, which would close the menu.
        tapText("30 min", inSheet: true)
        back()
        shot("settings-default-pace-30-min")
        // The How It Nudges sheet at each pace (#470, the tutorial sheets mockup): Consistent · 10 min,
        // then Escalating's strength pages.
        tapText("Default Pace")
        tapButton(containing: "Every, ", inSheet: true)
        tapText("10 min", inSheet: true)
        back()
        tapText("How It Nudges")
        tutorialShots("tutorial-how-it-nudges", pages: 4)
        tapText("Default Pace")
        // At accessibility sizes the pace is a menu rather than segments.
        let segment = app.buttons["Escalating"]
        if !segment.waitForExistence(timeout: 2) || !segment.isHittable {
            tapText("Pace")
        }
        // Without scrolling to the top first, which would close the menu.
        tapText("Escalating", inSheet: true)
        back()
        tapText("How It Nudges")
        tutorialShots("tutorial-how-it-nudges-escalating", pages: 4)
    }

    /// How Sharing Works' Connect page, the only tutorial page with numbered steps, in dark and in
    /// light, for measuring the step numbers' OnAccent on the accent (#611, SC13).
    func testTutorialStepNumbers() {
        for (dark, name) in [(true, "tutorial-step-numbers-dark"), (false, "tutorial-step-numbers")] {
            launch(.app, dark: dark)
            tab("Settings")
            tapText("How Sharing Works")
            let next = app.buttons["Next"].firstMatch
            guard next.waitForExistence(timeout: 3) else {
                XCTFail("No Next on How Sharing Works:\n\(app.debugDescription)")
                return
            }
            next.tap()
            pause(0.8)
            guard app.staticTexts["Invite Someone"].waitForExistence(timeout: 3) else {
                XCTFail("Not on the Connect page:\n\(app.debugDescription)")
                return
            }
            shot(name)
        }
    }

    /// Saves each page of the open tutorial sheet as `<name>-p1` to `-p<pages>`, the first page in
    /// one shot and the others in as many as their schedules need (as the mockup's shots are),
    /// tapping Next between them, then closes it with the last page's Done.
    private func tutorialShots(_ name: String, pages: Int) {
        for page in 1...pages {
            if page == 1 {
                shot("\(name)-p1")
            } else {
                shot("\(name)-p\(page)", pages: 20, stopsAtEnd: true)
            }
            let button = app.buttons[page < pages ? "Next" : "Done"].firstMatch
            guard button.waitForExistence(timeout: 2) else {
                XCTFail("No \(page < pages ? "Next" : "Done") on page \(page):\n\(app.debugDescription)")
                return
            }
            button.tap()
            pause(0.8)
        }
    }

    func testForm() {
        launch(.app)
        openSheet("New Reminder", title: "New Reminder")
        hideKeyboard()
        // Eight pages: Consistent's Every row pushes How It Nudges further down at the largest text.
        shot("form-new", pages: 8)
    }

    /// Its own test: `form-new` ends scrolled down, and scrolling up in a sheet could close it.
    func testFormRelentless() {
        launch(.app)
        openSheet("New Reminder", title: "New Reminder")
        hideKeyboard()
        // At accessibility sizes the strength is a menu rather than segments.
        let segment = app.buttons["Relentless"]
        if !segment.waitForExistence(timeout: 2) || !segment.isHittable {
            tapText("Strength", inSheet: true)
        }
        tapText("Relentless", inSheet: true)
        // Eight pages: at the largest text, four end at the first How It Nudges row.
        shot("form-new-relentless", pages: 8)
    }

    /// The New form opens at the Default Pace, Consistent · 10 min, so this chooses Escalating.
    func testFormEscalating() {
        launch(.app)
        openSheet("New Reminder", title: "New Reminder")
        hideKeyboard()
        // At accessibility sizes the pace is a menu rather than segments.
        let segment = app.buttons["Escalating"]
        if !segment.waitForExistence(timeout: 2) || !segment.isHittable {
            tapText("Pace", inSheet: true)
        }
        tapText("Escalating", inSheet: true)
        shot("form-new-escalating", pages: 8)
    }

    /// The form's Cancel (#278): with no changes it closes without asking; with a title typed it
    /// asks, a tap outside the question keeps the title, and Discard Changes closes the form and adds nothing.
    func testFormDiscard() {
        launch(.app)
        openSheet("New Reminder", title: "New Reminder")
        dismissKeyboardTip()
        hideKeyboard()
        closeUnchangedSheet(titled: "New Reminder")

        openSheet("New Reminder", title: "New Reminder")
        let field = app.textFields.firstMatch
        XCTAssert(field.waitForExistence(timeout: 3), "No title field")
        field.tap()
        field.typeText("Water the ferns")
        hideKeyboard()
        askToDiscard(titled: "New Reminder")
        shot("form-discard")
        keepEditing(titled: "New Reminder")
        XCTAssertEqual(app.textFields.firstMatch.value as? String, "Water the ferns", "Leaving the discard question lost the title")

        askToDiscard(titled: "New Reminder")
        discardChanges(titled: "New Reminder")
        tab("Reminders")
        XCTAssertNil(scrollTo("Water the ferns", scrolls: 0), "Discard Changes added the reminder")
    }

    /// Its own test: going back from the Tags page closed the sheet on the iOS 27.0 simulator.
    func testFormTags() {
        launch(.app)
        openSheet("New Reminder", title: "New Reminder")
        hideKeyboard()
        tapText("Tags", inSheet: true)
        shot("form-tags")
    }

    /// The Repeat menu, then its Custom row and sheet (#283, #284): choosing a preset or Custom is
    /// the form's repeat at once, and the Custom row opens the Custom sheet, whose changes are the
    /// form's as they're made, whether Apply or a swipe down closes it.
    func testFormPages() {
        launch(.app)
        openSheet("New Reminder", title: "New Reminder")
        hideKeyboard()
        openRepeatMenu(showing: "Never")
        shot("form-repeat-menu")
        tapMenuItem("Every Week")
        shot("form-repeat-preset")
        openRepeatMenu(showing: "Every Week")
        tapMenuItem("Custom")
        shot("form-repeat-custom", pages: 2)
        openCustomRow()
        reportFormPageAccessibility("custom-sheet")
        let bar = app.navigationBars["Custom"]
        XCTAssertEqual(bar.buttons.count, 1, "The Custom sheet has more than Apply:\n\(bar.debugDescription)")
        XCTAssert(bar.buttons["Apply"].exists, "The Custom sheet has no Apply")
        // Before the shots, which scroll the stepper away: scrolling back up at the top of the
        // sheet would close it.
        stepEvery()
        shot("form-custom", pages: 3)
        // Apply closes the sheet, and the change is on the form's Custom row.
        barTap { bar.buttons["Apply"].tap() }
        XCTAssert(app.navigationBars["New Reminder"].waitForExistence(timeout: 3), "Apply didn't close the Custom sheet")
        XCTAssert(customRow(containing: "Every 2 weeks").waitForExistence(timeout: 3), "Apply lost the change:\n\(app.debugDescription)")
        shot("form-custom-chosen")
        reportFormPageAccessibility("repeat-chosen")
        // A swipe down closes it too, and keeps the change, with no question.
        openCustomRow()
        stepEvery()
        swipeSheetDown(titled: "Custom")
        XCTAssert(bar.waitForNonExistence(timeout: 3), "A swipe down didn't close the Custom sheet")
        XCTAssertFalse(app.buttons["Discard Changes"].exists, "The Custom sheet asked a question")
        XCTAssert(customRow(containing: "Every 3 weeks").waitForExistence(timeout: 3), "A swipe down lost the change:\n\(app.debugDescription)")
        shot("form-custom-swiped")
        // The form's Cancel still asks.
        askToDiscard(titled: "New Reminder")
        keepEditing(titled: "New Reminder")
        openRepeatMenu(showing: "Custom")
        tapMenuItem("Every Day")
        XCTAssertFalse(app.buttons["Custom"].firstMatch.exists, "A preset left the Custom row")
    }

    /// End Repeat under Repeat (#287): its menu, then After with its stepper and On Date with its
    /// End Date row, for a preset and under the Custom row.
    func testEndRepeat() {
        launch(.app)
        openSheet("New Reminder", title: "New Reminder")
        hideKeyboard()
        XCTAssertFalse(app.staticTexts["End Repeat"].exists, "End Repeat shows with Never")
        openRepeatMenu(showing: "Never")
        tapMenuItem("Every Week")
        openEndRepeatMenu(showing: "Never")
        shot("form-end-menu")
        tapMenuItem("After")
        shot("form-end-after", pages: 2)
        reportFormPageAccessibility("end-after")
        openEndRepeatMenu(showing: "After")
        tapMenuItem("On Date")
        shot("form-end-date", pages: 2)
        reportFormPageAccessibility("end-date")
        openRepeatMenu(showing: "Every Week")
        tapMenuItem("Custom")
        shot("form-end-custom", pages: 2)
        openCustomRow()
        shot("form-end-custom-page", pages: 3)
    }

    /// Taps End Repeat's menu button, which shows `current`, and waits for the menu.
    private func openEndRepeatMenu(showing current: String, line: UInt = #line) {
        let label = app.staticTexts["End Repeat"].firstMatch
        reveal(label)
        XCTAssert(label.waitForExistence(timeout: 3), "No End Repeat row:\n\(app.debugDescription)", line: line)
        let menu = app.buttons.matching(NSPredicate(format: "label == %@", current)).allElementsBoundByIndex
            .first { abs($0.frame.midY - label.frame.midY) < 30 } ?? app.buttons[current].firstMatch
        menu.tap()
        XCTAssert(app.buttons["On Date"].firstMatch.waitForExistence(timeout: 3), "The End Repeat menu didn't open", line: line)
        pause(0.8)
    }

    /// Scrolls the form until `element` is on screen and clear of the bar, down first, then up from
    /// where that left it. Not past the top: swiping down there closes the sheet.
    private func reveal(_ element: XCUIElement) {
        let window = app.windows.firstMatch.frame
        // The bar is shorter in landscape.
        let top: CGFloat = window.width > window.height ? 90 : 150
        func clear() -> Bool { element.exists && element.isHittable && element.frame.minY >= top && element.frame.maxY <= window.height - 40 }
        for _ in 0..<8 where !clear() { scroll(down: true) }
        for _ in 0..<10 where !clear() { scroll(down: false) }
    }

    /// Taps the Repeat row's menu button, which shows `current`, the repeat's choice, and waits for
    /// the menu.
    private func openRepeatMenu(showing current: String, line: UInt = #line) {
        let menu = app.buttons[current].firstMatch
        // Under the bar, `reveal`'s hittability check fails the test rather than returning false.
        dragClearOfSheetBarAfterAudit(menu)
        reveal(menu)
        XCTAssert(menu.waitForExistence(timeout: 3), "No Repeat menu showing \(current):\n\(app.debugDescription)", line: line)
        menu.tap()
        XCTAssert(app.buttons["Every Day"].firstMatch.waitForExistence(timeout: 3), "The Repeat menu didn't open", line: line)
        pause(0.8)
    }

    /// Taps an item of the open Repeat menu, scrolling the menu first: at the largest text it doesn't fit.
    private func tapMenuItem(_ title: String, line: UInt = #line) {
        let item = app.buttons[title].firstMatch
        for _ in 0..<8 where !item.isHittable { app.swipeUp() }
        XCTAssert(item.isHittable, "No \(title) in the Repeat menu:\n\(app.debugDescription)", line: line)
        item.tap()
        pause(0.8)
    }

    /// Taps the Custom row below Repeat, which writes the repeat out ("Every Saturday at 4:00 PM").
    private func openCustomRow() {
        let row = customRow(containing: " at ")
        // At the largest text the row is taller than `reveal` can fit clear of the screen's edges,
        // so scrolling for it lost it. A row already hittable is tapped where it is.
        if !(row.exists && row.isHittable) { reveal(row) }
        dragClearOfSheetBarAfterAudit(row)
        XCTAssert(row.waitForExistence(timeout: 3), "No Custom row:\n\(app.debugDescription)")
        row.tap()
        XCTAssert(app.navigationBars["Custom"].waitForExistence(timeout: 3), "The Custom row didn't open the Custom sheet")
        pause(0.8)
    }

    /// The Custom row, which starts "Every", by a part of the repeat it writes out.
    private func customRow(containing text: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@ AND label CONTAINS %@", "Every", text)).firstMatch
    }

    /// Steps the Custom sheet's Every up by one.
    private func stepEvery(line: UInt = #line) {
        let increment = app.buttons["Increment"].firstMatch
        XCTAssert(increment.waitForExistence(timeout: 3), "No Every stepper:\n\(app.debugDescription)", line: line)
        increment.tap()
        pause(0.5)
    }

    /// The Custom page of a reminder that starts nudging while it's open (ticket 16), light and
    /// dark, before and after the lock, and what VoiceOver gets for its controls once locked, in the
    /// test log (`ACCESSIBILITY` lines), then the locked form. Each launch waits up to 210
    /// seconds for the lock. It only scrolls down: at the top of the sheet a drag down would close it.
    func testCustomLocking() {
        for dark in [false, true] {
            let name = dark ? "form-custom-locking-dark" : "form-custom-locking"
            launch(.customLocking, dark: dark)
            tapText("Plan the week")
            openSheet("Edit", title: "Edit Reminder")
            hideKeyboard()
            shot("\(name)-repeat-unlocked")
            openCustomRow()
            shot("\(name)-unlocked")
            if !dark { reportFormPageAccessibility("custom-unlocked") }
            let note = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Nudging now.")).firstMatch
            XCTAssert(note.waitForExistence(timeout: 210), "The Custom sheet didn't lock")
            // Apply stays enabled, so the sheet can always close (#284).
            XCTAssert(app.navigationBars["Custom"].buttons["Apply"].isEnabled, "Apply is disabled while locked")
            for page in 1...5 {
                shot("\(name)-locked-\(page)")
                if !dark { reportFormPageAccessibility("custom-locked-\(page)") }
                scroll(down: true)
            }
            // Apply goes back to the form, whose Repeat and Custom rows are locked too.
            barTap { app.navigationBars["Custom"].buttons["Apply"].tap() }
            XCTAssert(app.navigationBars["Edit Reminder"].waitForExistence(timeout: 3), "Apply didn't go to the form")
            shot("\(name)-repeat-locked", pages: 2)
            if !dark { reportFormPageAccessibility("repeat-locked") }
            app.terminate()
        }
    }

    /// The lines of the accessibility tree on screen that name the form's repeat rows, the Custom page's
    /// headings, choices, steppers and checkmarks: each one's type, label, value and whether it's
    /// disabled, under `screen`, such as "custom-locked-2". XCUITest doesn't expose the hint, so
    /// that stays a device check.
    private func reportFormPageAccessibility(_ screen: String) {
        let names = ["Frequency", "Daily", "Weekly", "Monthly", "Yearly", "Every", "'On", "End Repeat", "Never", "After", "On Date", "End Date", "ncrement", "ecrement", "Apply"]
        for line in app.debugDescription.split(separator: "\n") where names.contains(where: { line.contains($0) }) {
            print("ACCESSIBILITY \(screen): \(line.trimmingCharacters(in: .whitespaces))")
        }
    }

    /// Welcome turns to landscape and back five times and still answers. At the largest text size
    /// the readable column's measured margin once hung it on the first turn (#555). Ends in the
    /// variant's own orientation, so the shot matches `testOnboarding`'s.
    func testOnboardingRotates() {
        launch(.onboarding)
        for turn in 1...5 {
            for orientation in [UIDeviceOrientation.landscapeLeft, .portrait] {
                XCUIDevice.shared.orientation = orientation
                // A hung app fails every later query slowly, so stop at the first.
                guard app.buttons["Continue"].waitForExistence(timeout: 10) else {
                    XCTFail("Welcome stopped answering on turn \(turn), to \(orientation.isLandscape ? "landscape" : "portrait")")
                    return
                }
            }
        }
        XCUIDevice.shared.orientation = variantOrientation
        shot("onboarding-rotated")
    }

    func testOnboarding() {
        launch(.onboarding)
        shot("onboarding")
    }

    /// Several pages of each long banner: at the largest text the first shows only its start.
    func testNotificationsOff() {
        launch(.notificationsOff)
        shot("banner-notifications-off", pages: 4)
        tab("Settings")
        shot("settings-notifications-off", pages: 2)
    }

    func testAlarmsOff() {
        launch(.alarmsOff)
        shot("banner-alarms-off", pages: 3)
        tab("Settings")
        shot("settings-alarms-off")
    }

    func testTimeSensitiveOff() {
        launch(.timeSensitiveOff)
        shot("banner-time-sensitive-off", pages: 3)
    }

    /// The mockup's screens of the same names (`docs/mockups/1.2.0/`).
    func testBadges() {
        launch(.badgesOff)
        tab("Settings")
        // Pages, as for `settings`: at the largest text the row is below the first.
        shot("settings-badges-off", pages: 3)
        launch(.badgesNotSet)
        tab("Settings")
        shot("settings-badges-not-set", pages: 3)
    }
    // MARK: Website screenshots (#442)

    /// The app page's carousel slides, saved as `site-<n>-<name>.png`, from one person's day: the
    /// mockup's reminders and tags, with Riley Park connected and two reminders sent to and two
    /// from Riley (`ShotsApp.Scenario.sharing`), and Pro owned, since sending needs it (#540). Run
    /// alone: `SHOTS_TESTS="testSiteShots"`, with the status bar overridden and the images resized
    /// by `scripts/site-shots.sh`.
    func testSiteShots() {
        launch(.onboarding)
        shot("site-1-welcome")
        launch(.sharing, standIn: "sent", pro: .owned)
        shotsOfTheDay(now: "site-2-now", myDay: "site-3-my-day", sent: "site-4-sent", tags: "site-7-tags")
        launch(.sharing, standIn: "sent", pro: .owned)
        shotsOfTheForm(filled: "site-5-new-reminder", sendTo: "site-6-send-to")
        // Every tutorial in Settings' Tutorials section, one shot a page (release.md, Website
        // tutorials), which scripts/site-shots.sh copies as tutorial-<slug>-<page>.png.
        launch(.sharing, standIn: "sent", pro: .owned)
        tab("Settings")
        for (title, slug, pages) in [("How It Nudges", "how-it-nudges", 4), ("How Sharing Works", "how-sharing-works", 4), ("How Alarm Sounds Work", "how-alarm-sounds-work", 3), ("How Quiet Hours Work", "how-quiet-hours-work", 4)] {
            tapText(title)
            siteTutorialShots("site-tutorial-\(slug)", pages: pages)
        }
        shotOfQuietHours("site-8-quiet-hours")
    }

    /// The App Store product page's screenshots (#534), saved as `app-store-<n>-<name>.png`, from
    /// the same day as the website's (`testSiteShots`): the mockup's reminders and tags, with Riley
    /// Park connected. Pro is owned, so sending shows as a Pro buyer sees it, except on the Pro
    /// screen, which shows its price. Run alone: `SHOTS_TESTS="testAppStoreShots"`, with the status
    /// bar overridden by `scripts/app-store-shots.sh`. The numbers are the product page's order;
    /// the shots are taken out of it, a launch for each group of screens one path reaches.
    func testAppStoreShots() {
        launch(.sharing, standIn: "sent", pro: .owned)
        shotsOfTheDay(now: "app-store-1-now", myDay: "app-store-3-my-day", sent: "app-store-4-sent", tags: "app-store-6-tags")
        launch(.sharing, standIn: "sent", pro: .owned)
        shotsOfTheForm(filled: "app-store-2-new-reminder", sendTo: "app-store-5-send-to")
        launch(.sharing, standIn: "sent", pro: .owned)
        tab("Settings")
        shotOfQuietHours("app-store-7-quiet-hours")
        // The Pro screen as a person without Pro finds it, with the price on Buy.
        launch(.sharing, standIn: "sent", pro: .free)
        tab("Settings")
        tapText("Purchase Pro")
        guard scrollToBuy() else {
            XCTFail("No priced Buy on the Pro screen:\n\(app.debugDescription)")
            return
        }
        shot("app-store-8-pro")
    }

    /// On the Pro screen, waits for the priced Buy and scrolls down to it when it isn't on screen.
    /// Buy is in the list's last section, which isn't built until it scrolls near: at the largest
    /// text, and in landscape, it starts below the screen (#630). Where it shows at once, as in
    /// portrait, nothing scrolls, so that shot stays as it was. Returns whether Buy is on screen.
    private func scrollToBuy() -> Bool {
        let label = "Purchase Pro for \(ShotPro.price)"
        let buy = app.buttons[label]
        // The price comes from the App Store stand-in after the screen opens; until then Buy is
        // "Purchase Pro". The wait is as before, so a slow price doesn't start a scroll in portrait;
        // off screen Buy isn't built, so it costs those seconds once, at this one shot.
        if buy.waitForExistence(timeout: 5), buy.isHittable { return true }
        let mostScrolls = 6 // a bound, not a measure: the screen is about three pages at the largest text
        // What scrollTo returns is bound to its place among any element with the label, which a
        // drag can change, so Buy is read through its own button query.
        guard scrollTo(label, scrolls: mostScrolls) != nil else { return false }
        // A scroll stops once Buy is hittable, which at the largest text left half of it under the
        // tab bar: a short drag up shows it whole, as a person scrolling to it would see it.
        let bar = app.tabBars.firstMatch
        let clearance: CGFloat = 16
        if bar.exists, buy.frame.maxY > bar.frame.minY - clearance {
            let from = app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
            let shortestDrag: CGFloat = 40 // shorter is taken for a tap
            let distance = max(buy.frame.maxY - bar.frame.minY + clearance, shortestDrag)
            from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: -distance)), withVelocity: .slow, thenHoldForDuration: 0.2)
            pause(0.5)
        }
        return buy.isHittable
    }

    /// From a fresh launch: Now, My Day, Reminders' Sent view and Tags, one shot each.
    private func shotsOfTheDay(now: String, myDay: String, sent: String, tags: String) {
        shot(now)
        tab("My Day")
        shot(myDay)
        tab("Reminders")
        // The Mine | Sent control, under the search field.
        app.buttons["Sent"].firstMatch.tap()
        pause(1)
        shot(sent)
        tab("Tags")
        shot(tags)
    }

    /// From a fresh launch: the New Reminder form, filled in as far as typing goes, then its Send To
    /// page with Riley chosen, so the page shows what choosing looks like.
    private func shotsOfTheForm(filled: String, sendTo: String) {
        openSheet("New Reminder", title: "New Reminder")
        app.typeText("Pick up the kids from practice")
        hideKeyboard()
        let segment = app.buttons["Relentless"]
        if !segment.waitForExistence(timeout: 2) || !segment.isHittable {
            tapText("Strength", inSheet: true)
        }
        tapText("Relentless", inSheet: true)
        shot(filled)
        // Above Strength in the form, so scrolled away at the largest text.
        scrollUpInSheet(to: "Send To")
        tapText("Send To", inSheet: true)
        tapText("Riley Park", inSheet: true)
        shot(sendTo)
    }

    /// From Settings: the Quiet Hours page (1.6.0) with one schedule, and Quiet Now off as it starts.
    private func shotOfQuietHours(_ name: String) {
        tapText("Quiet Hours")
        openSheet("Add Schedule", title: "Add Schedule")
        barTap { app.buttons["Add"].tap() }
        pause(0.8)
        shot(name)
    }

    /// Saves each page of the open tutorial sheet once, as `<name>-<page>`, as it opens to it,
    /// tapping Next between them, then closes it with the last page's Done.
    private func siteTutorialShots(_ name: String, pages: Int) {
        for page in 1...pages {
            shot("\(name)-\(page)")
            let button = app.buttons[page < pages ? "Next" : "Done"].firstMatch
            guard button.waitForExistence(timeout: 2) else {
                XCTFail("No \(page < pages ? "Next" : "Done") on \(name) page \(page):\n\(app.debugDescription)")
                return
            }
            button.tap()
            pause(0.8)
        }
    }
    // MARK: Shared reminders (the 1.4.0 release's drift check)

    /// The screens the mockup draws for shared reminders (`scripts/mockup-shots.py`'s `connections`,
    /// `connection`, `sent`, ...), named as it names them, with Riley Park connected, two invites, and
    /// two reminders sent to and from Riley (`ShotsApp.Scenario.sharing`).
    func testSharing() {
        launch(.sharing, standIn: "sent")
        tab("Settings")
        shot("settings-sharing", pages: 3)
        tapText("Connections")
        shot("connections")
        tapText("Riley Park")
        shot("connection", pages: 2)
        tapText("Disconnect")
        shot("disconnect")
        // The sheet's ✕ is the Cancel (or Close) of its bar.
        let dismiss = app.buttons.matching(NSPredicate(format: "label IN %@", ["Cancel", "Close"])).firstMatch
        if dismiss.waitForExistence(timeout: 2) { dismiss.tap() } else { XCTFail("No Cancel or Close:\n\(app.debugDescription)") }
        pause(0.8)
        back()
        tapText("Jordan Lee")
        shot("connection-invited")
        back()
        tapButton(containing: "Invite Someone")
        shot("invite-sheet")
    }

    /// Settings' Share Activity page.
    func testShareActivity() {
        launch(.sharing, standIn: "sent")
        tab("Settings")
        tapText("Share Activity")
        shot("share-activity", pages: 3)
        launch(.sharing, standIn: "empty")
        tab("Settings")
        tapText("Share Activity")
        shot("share-activity-empty")
    }

    /// The Reminders tab's Sent view, and what it opens.
    func testSent() {
        launch(.sharing, standIn: "sent")
        tab("Reminders")
        app.buttons["Sent"].firstMatch.tap()
        pause(1)
        shot("sent", pages: 2)
        tapText("Take the pills")
        shot("sent-details", pages: 3)
        back()
        openSheet("Filter", title: "Filter Sent")
        shot("sent-filter", pages: 2)
        launch(.sharing, standIn: "seeded")
        tab("Reminders")
        app.buttons["Sent"].firstMatch.tap()
        pause(1)
        shot("sent-nothing-sent")
        launch(.sharing, standIn: "empty")
        tab("Reminders")
        app.buttons["Sent"].firstMatch.tap()
        pause(1)
        shot("sent-no-connections")
    }

    /// A reminder from Riley, and the filters that know about it.
    func testReceived() {
        launch(.sharing, standIn: "sent")
        tapText("Pick up the prescription")
        shot("received-nudging", pages: 3)
        launch(.sharing, standIn: "sent")
        tapText("Pick up the prescription")
        tapButton(containing: "Edit")
        shot("form-received", pages: 2)
        launch(.sharing, standIn: "sent")
        tab("Reminders")
        openSheet("Filter", title: "Filter Reminders")
        shot("reminders-filter-from-others", pages: 2)
        launch(.sharing, standIn: "sent")
        tab("My Day")
        openMyDayFilter()
        shot("myday-filter-from-others", pages: 2)
    }
    /// A Sent row's swipe: Edit and Delete tiles, then the delete question.
    func testSentSwipe() {
        launch(.sharing, standIn: "sent")
        tab("Reminders")
        app.buttons["Sent"].firstMatch.tap()
        pause(1)
        swipe("Take the pills", sentTo: "Riley Park")
        shot("sent-swipe")
        app.buttons["Delete"].firstMatch.tap()
        deleteQuestion(titled: "Delete “Take the pills”?", saying: "with a note saying so")
        pause(1)
        shot("sent-delete")
    }

    /// Chooses from the Stand-in menu: `path` is the item, after its submenu if it has one. At the
    /// largest text in landscape a menu doesn't fit, and its lower items aren't there until it
    /// scrolls (#524); a tap then brings one into view.
    private func chooseStandIn(_ path: String..., line: UInt = #line) {
        app.buttons["Stand-in"].firstMatch.tap()
        for title in path {
            let item = app.buttons[title].firstMatch
            for _ in 0..<8 where !item.waitForExistence(timeout: 1) {
                dragMenuUp()
            }
            XCTAssert(item.exists, "No \(title) in the Stand-in menu:\n\(app.debugDescription)", line: line)
            item.tap()
        }
    }

    /// Scrolls the open menu, or the submenu over it, down by less than it shows. A slow drag: a
    /// swipe flings it past rows, which are gone once off it (#524).
    private func dragMenuUp() {
        // Narrower than the window, as the page's list isn't.
        let width = app.windows.firstMatch.frame.width
        guard let menu = app.collectionViews.allElementsBoundByIndex.last(where: { $0.frame.width < width }) else { return }
        // In points from its top: its frame runs on past the part that shows, and a drag from under
        // that closes it. At its shortest, in landscape at the largest text, it shows about 320.
        let topCenter = menu.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0))
        let from = topCenter.withOffset(CGVector(dx: 0, dy: 270))
        let to = topCenter.withOffset(CGVector(dx: 0, dy: 55))
        from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.2)
    }

    /// Fails unless a text starting `start` is there, on screen or scrolled off it: a step that
    /// missed its screen still takes a picture.
    private func assertText(startingWith start: String, line: UInt = #line) {
        let text = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch
        XCTAssert(text.waitForExistence(timeout: 3), "No text starting \(start):\n\(app.debugDescription)", line: line)
    }

    /// Fails unless the screen or sheet titled `title` is there.
    private func assertBar(_ title: String, line: UInt = #line) {
        XCTAssert(app.navigationBars[title].waitForExistence(timeout: 3), "No \(title) bar:\n\(app.debugDescription)", line: line)
    }

    /// The Stand-in menu's states: iCloud unavailable, offline, and another Apple Account signing in.
    func testSharingStates() {
        launch(.sharing, standIn: "sent")
        tab("Settings")
        tapText("Connections")
        chooseStandIn("iCloud", "No iCloud Account")
        pause(1)
        assertText(startingWith: "Sharing is paused.")
        shot("sharing-paused")
        chooseStandIn("iCloud", "Available")
        chooseStandIn("Network", "Offline")
        pause(1)
        tab("Reminders")
        app.buttons["Sent"].firstMatch.tap()
        pause(1)
        // Connections says it's offline too, so the text alone doesn't prove this is Sent.
        assertBar("Reminders")
        XCTAssert(mineOrSent.buttons["Sent"].isSelected, "Sent isn't selected:\n\(app.debugDescription)")
        assertText(startingWith: "You're offline.")
        shot("sharing-offline")
        launch(.sharing, standIn: "sent")
        tab("Settings")
        tapText("Connections")
        chooseStandIn("Another Apple Account Signs In")
        assertBar("Apple Account Changed")
        pause(1.5)
        shot("account-changed", pages: 2)
    }

    /// With Sharing off, and the sheet that turning it off from on asks.
    func testSharingOff() {
        launch(.sharingOff, standIn: "empty")
        tab("Settings")
        shot("settings-sharing-off")
        // Off the first screen at the largest text, so it's checked after the picture.
        let sharingSwitch = app.switches["Sharing"].firstMatch
        reveal(sharingSwitch)
        XCTAssertEqual(sharingSwitch.value as? String, "0", "Sharing isn't off:\n\(app.debugDescription)")
        tab("Now")
        assertBar("Now")
        shot("now-sharing-off")
        tab("Reminders")
        assertBar("Reminders")
        XCTAssertFalse(mineOrSent.exists, "Mine | Sent shows with Sharing off")
        shot("reminders-sharing-off")
        launch(.sharing, standIn: "sent")
        tab("Settings")
        // Turned to portrait, as for `flipSwitch`; the switch stays on, since turning it off asks.
        barTap {
            // At the largest text the list builds the switch only once it scrolls near it (#524).
            let sharingSwitch = app.switches["Sharing"].firstMatch
            reveal(sharingSwitch)
            tapSwitchEnd(sharingSwitch)
            assertBar("Turn Off Sharing")
        }
        pause(1.5)
        shot("sharing-off-confirm", pages: 2)
    }

    // MARK: Alarm sounds (the 1.5.0 release's drift check)

    /// The screens the mockup draws for alarm sounds and the Tutorials section
    /// (`scripts/mockup-shots.py`'s `settings-default-sound`, `details-sound`, ...), named as it
    /// names them. Dentist appointment rings with Chime; every other reminder has Default Alarm.
    func testAlarmSounds() {
        launch(.app)
        tab("Settings")
        tapText("Default Alarm Sound")
        shot("settings-default-sound", pages: 3, stopsAtEnd: true)
        tapText("Use for All Reminders", inSheet: true)
        shot("settings-use-for-all-confirm")
        launch(.app)
        tab("Settings")
        _ = scrollTo("Tutorials")
        shot("settings-tutorials")
        tapText("How Alarm Sounds Work")
        tutorialShots("tutorial-how-alarm-sounds-work", pages: 3)
        tab("Reminders")
        tapText("Dentist appointment")
        shot("details-sound", pages: 3, stopsAtEnd: true)
        back()
        tapText("Walk the dog")
        shot("details-sound-off", pages: 3, stopsAtEnd: true)
    }

    /// The form's Sound row and its page, on a new Relentless reminder.
    func testFormSound() {
        launch(.app)
        openSheet("New Reminder", title: "New Reminder")
        hideKeyboard()
        let segment = app.buttons["Relentless"]
        if !segment.waitForExistence(timeout: 2) || !segment.isHittable {
            tapText("Strength", inSheet: true)
        }
        tapText("Relentless", inSheet: true)
        tapText("Sound", inSheet: true)
        shot("form-sound-picker", pages: 2, stopsAtEnd: true)
    }

    /// The Reminders and My Day lists with From others chosen in their filter.
    func testFromOthersFiltered() {
        launch(.sharing, standIn: "sent")
        tab("Reminders")
        openSheet("Filter", title: "Filter Reminders")
        tapText("From others", inSheet: true)
        barTap { app.buttons["Apply"].firstMatch.tap() }
        pause(1)
        shot("reminders-filter-from-others-applied")
        launch(.sharing, standIn: "sent")
        tab("My Day")
        openMyDayFilter()
        tapText("From others", inSheet: true)
        barTap { app.buttons["Apply"].firstMatch.tap() }
        pause(1)
        shot("myday-filter-from-others-applied")
    }
}
