import SwiftUI
import Testing
@testable import NudgeInator

/// When a form's button row draws the app's own press highlight: only where iOS draws none, dark
/// mode with Increase Contrast (#619's phone recordings). Everywhere else the system's stays.
struct RowPressHighlightTests {
    @Test(arguments: [
        (ColorScheme.light, ColorSchemeContrast.standard, false),
        (.light, .increased, false),
        (.dark, .standard, false),
        (.dark, .increased, true),
    ])
    func theAppDrawsItsOwnOnlyInDarkWithIncreasedContrast(
        _ scheme: ColorScheme, _ contrast: ColorSchemeContrast, _ drawsOwn: Bool
    ) {
        #expect(RowPressHighlight.drawsOwn(in: scheme, contrast: contrast) == drawsOwn)
    }
}
