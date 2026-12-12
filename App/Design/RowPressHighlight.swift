import SwiftUI

/// A form's button row shows that it's pressed. In dark mode with Increase Contrast, iOS draws no
/// press highlight on a plain button row (#619: the phone's recordings of Invite Someone's
/// suggestions and Send With rows), and Apple's docs offer no way to set the system's. There, and
/// only there, the row draws its own; everywhere else the system's highlight stays as it is.
enum RowPressHighlight {
    /// Whether the row draws the app's own highlight in this appearance.
    static func drawsOwn(in scheme: ColorScheme, contrast: ColorSchemeContrast) -> Bool {
        scheme == .dark && contrast == .increased
    }

    /// Stands out from a sheet's cell about as much as the system's highlight does in dark mode
    /// without Increase Contrast. `systemGray5` is the same color as that cell here, so it would
    /// vanish, and `systemGray3` leaves the secondary label below 4.5:1. Its pairs are in DESIGN.md's
    /// contrast table and `ContrastTests`.
    static let uiColor = UIColor.systemGray4
    static let color = Color(uiColor: uiColor)
}

extension View {
    /// For a plain `Button` that is a form's row: shows the press where iOS doesn't.
    func rowPressHighlight() -> some View {
        modifier(RowPressHighlightModifier())
    }
}

private struct RowPressHighlightModifier: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var isPressed = false

    func body(content: Content) -> some View {
        if RowPressHighlight.drawsOwn(in: scheme, contrast: contrast) {
            content
                .buttonStyle(PressReportingButtonStyle(isPressed: $isPressed))
                // Nil keeps the system's cell background while the row isn't pressed.
                .listRowBackground(isPressed ? RowPressHighlight.color : nil)
        } else {
            content
        }
    }
}

/// Draws the label as it is and reports the press, so the row can draw the highlight behind it.
/// A custom style makes only the label tappable, so the label fills the row's width, and its tap
/// area reaches over the row's top and bottom padding without changing the row's height.
private struct PressReportingButtonStyle: ButtonStyle {
    @Binding var isPressed: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, Design.Spacing.s3)
            .contentShape(.rect)
            .padding(.vertical, -Design.Spacing.s3)
            .onChange(of: configuration.isPressed) { _, pressed in
                isPressed = pressed
            }
    }
}

#if DEBUG
// The contrast can't be set in code (`colorSchemeContrast` is read-only), so turn on Increase
// Contrast for the preview to see the app's highlight; without it, the system's shows.
#Preview("Row press highlight, dark") {
    Form {
        Button {} label: {
            Text(verbatim: "Maya Torres")
        }
        .rowPressHighlight()
    }
    .preferredColorScheme(.dark)
}
#endif
