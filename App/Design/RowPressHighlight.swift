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

    /// The color a row's label takes where the app draws its own highlight. Its button style turns
    /// off the form's own colors there, so it draws the ones the row had (#622): the tint, the
    /// app's red (Negative) for a destructive row, and the secondary label once switched off, as
    /// the app's other switched-off rows are. A color set in the row's label still wins.
    enum LabelColor: Equatable {
        case tint, destructive, switchedOff

        var style: AnyShapeStyle {
            switch self {
            case .tint: AnyShapeStyle(.tint)
            case .destructive: AnyShapeStyle(Color.negative)
            case .switchedOff: AnyShapeStyle(Color(uiColor: .secondaryLabel))
            }
        }
    }

    static func labelColor(role: ButtonRole?, isEnabled: Bool) -> LabelColor {
        guard isEnabled else { return .switchedOff }
        return role == .destructive ? .destructive : .tint
    }
}

extension View {
    /// For a destructive row's label, in every appearance: the app's red (Negative), not the role's
    /// system red, which is under 4.5:1 on a sheet's cell (#622), and the secondary label once
    /// switched off, as iOS dimmed the role's red. Set on the label, the color reaches its glyph too.
    func destructiveRowLabel() -> some View {
        modifier(DestructiveRowLabel())
    }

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

private struct DestructiveRowLabel: ViewModifier {
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        content.foregroundStyle(RowPressHighlight.labelColor(role: .destructive, isEnabled: isEnabled).style)
    }
}

/// Draws the label in the row's color and reports the press, so the row can draw the highlight
/// behind it. A custom style makes only the label tappable, so the label fills the row's width, and
/// its tap area reaches over the row's top and bottom padding without changing the row's height.
private struct PressReportingButtonStyle: ButtonStyle {
    @Binding var isPressed: Bool
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(RowPressHighlight.labelColor(role: configuration.role, isEnabled: isEnabled).style)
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
