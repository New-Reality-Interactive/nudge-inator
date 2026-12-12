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

/// Where the app draws its own highlight, its button style turns off the form's colors, so it
/// draws the ones the row had: the tint, the app's red for a destructive row, the secondary label once
/// switched off (#622).
struct RowPressHighlightLabelTests {
    @Test(arguments: [
        (ButtonRole?.none, true, RowPressHighlight.LabelColor.tint),
        (.cancel, true, .tint),
        (.destructive, true, .destructive),
        (.none, false, .switchedOff),
        (.destructive, false, .switchedOff),
    ])
    func theRowKeepsTheFormsColor(_ role: ButtonRole?, _ isEnabled: Bool, _ color: RowPressHighlight.LabelColor) {
        #expect(RowPressHighlight.labelColor(role: role, isEnabled: isEnabled) == color)
    }
}
