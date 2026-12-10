import Testing
@testable import NudgeInator

/// Where My Day's day label goes (#598), and what that puts where on the screen.
struct MyDayDayLabelPlaceTests {
    @Test(arguments: [false, true])
    func inPortraitTheLabelSitsBetweenPreviousDayAndNextDayAtEverySize(accessibilitySize: Bool) {
        let place = MyDayDayLabelPlace(compactHeight: false, accessibilitySize: accessibilitySize)
        #expect(place == .besideDayButtons)
        #expect(!place.putsDayButtonsInBar)
        #expect(!place.isBarSubtitle)
        #expect(!place.leadsList)
    }

    @Test func inLandscapeAtTheStandardSizesTheLabelIsTheBarsSubtitle() {
        let place = MyDayDayLabelPlace(compactHeight: true, accessibilitySize: false)
        #expect(place == .barSubtitle)
        #expect(place.putsDayButtonsInBar)
        #expect(place.isBarSubtitle)
        #expect(!place.leadsList)
    }

    @Test func inLandscapeAtTheAccessibilitySizesTheLabelLeadsTheList() {
        let place = MyDayDayLabelPlace(compactHeight: true, accessibilitySize: true)
        #expect(place == .listTop)
        #expect(place.putsDayButtonsInBar)
        #expect(!place.isBarSubtitle)
        #expect(place.leadsList)
    }
}
