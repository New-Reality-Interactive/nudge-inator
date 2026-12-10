import Testing
@testable import NudgeInator

/// Where My Day's day label goes (#598): a bar subtitle doesn't grow with the text, so in landscape
/// at the accessibility sizes the label leaves the bar for the top of the list.
struct MyDayDayLabelPlaceTests {
    @Test func inPortraitTheLabelSitsBetweenPreviousDayAndNextDayAtEverySize() {
        #expect(MyDayDayLabelPlace(compactHeight: false, accessibilitySize: false) == .besideDayButtons)
        #expect(MyDayDayLabelPlace(compactHeight: false, accessibilitySize: true) == .besideDayButtons)
    }

    @Test func inLandscapeAtTheStandardSizesTheLabelIsTheBarsSubtitle() {
        #expect(MyDayDayLabelPlace(compactHeight: true, accessibilitySize: false) == .barSubtitle)
    }

    @Test func inLandscapeAtTheAccessibilitySizesTheLabelLeadsTheList() {
        #expect(MyDayDayLabelPlace(compactHeight: true, accessibilitySize: true) == .listTop)
    }
}
