import Foundation
import Testing
import UIKit
@testable import NudgeInator

/// Every row of DESIGN.md's contrast table, computed from the color sets and the system colors with
/// WCAG's formula, in light, dark and both with Increased Contrast. A pair below its target fails, so
/// a changed color set (the accent's, say) can't quietly make its text unreadable (#611). The
/// targets are Apple's routes, as `docs/accessibility.md` measures (SC1 to SC3).
struct ContrastTests {
    /// A color set by name, or a system color the app uses by name.
    enum Source: Sendable {
        case set(String)
        case label
        case secondaryLabel
        /// The press highlight a form's button row draws where iOS draws none (#619).
        case rowPressHighlight

        @MainActor var color: UIColor? {
            switch self {
            case .set(let name): UIColor(named: name, in: Bundle(for: AppDelegate.self), compatibleWith: nil)
            case .label: .label
            case .secondaryLabel: .secondaryLabel
            case .rowPressHighlight: RowPressHighlight.uiColor
            }
        }
    }

    /// DESIGN.md's targets. Text in a color set of the app's own: 4.5:1 in every mode. Text in a
    /// system color: 4.5:1 with Increased Contrast, Apple's second route, as the system's labels are
    /// under it by default (SC3). An icon's glyph: 3:1 in every mode.
    enum Target: Sendable {
        case text, systemText, icon

        /// Nil where the target sets no minimum.
        func minimum(_ contrast: UIAccessibilityContrast) -> Double? {
            switch self {
            case .text: 4.5
            case .systemText: contrast == .high ? 4.5 : nil
            case .icon: 3
            }
        }
    }

    struct Pair: CustomTestStringConvertible, Sendable {
        /// The row's name in DESIGN.md's table.
        let row: String
        let text: Source
        /// The fill under the text, or nil for text on the screen: the grouped background and a cell.
        let fill: Source?
        let target: Target
        /// The one appearance the fill is drawn in, or nil for every appearance.
        var onlyIn: (style: UIUserInterfaceStyle, contrast: UIAccessibilityContrast)? = nil
        var testDescription: String { row }
    }

    static let pairs = [
        Pair(row: "Accent", text: .set("AccentColor"), fill: nil, target: .text),
        Pair(row: "Negative", text: .set("Negative"), fill: nil, target: .text),
        Pair(row: "Warning", text: .set("Warning"), fill: nil, target: .text),
        Pair(row: "Positive", text: .set("Positive"), fill: nil, target: .text),
        Pair(row: "Secondary label (system)", text: .secondaryLabel, fill: nil, target: .systemText),
        Pair(row: "On-accent on accent fill", text: .set("OnAccent"), fill: .set("AccentColor"), target: .text),
        Pair(row: "On-accent on negative fill", text: .set("OnAccent"), fill: .set("Negative"), target: .text),
        Pair(row: "Label on row press highlight (system)", text: .label, fill: .rowPressHighlight, target: .systemText, onlyIn: (.dark, .high)),
        Pair(row: "Secondary label on row press highlight (system)", text: .secondaryLabel, fill: .rowPressHighlight, target: .systemText, onlyIn: (.dark, .high)),
        Pair(row: "Accent on row press highlight (icon)", text: .set("AccentColor"), fill: .rowPressHighlight, target: .icon, onlyIn: (.dark, .high)),
        Pair(row: "Accent on row press highlight", text: .set("AccentColor"), fill: .rowPressHighlight, target: .text, onlyIn: (.dark, .high)),
        Pair(row: "Negative on row press highlight", text: .set("Negative"), fill: .rowPressHighlight, target: .text, onlyIn: (.dark, .high)),
        Pair(row: "On-tile on tile-red (icon)", text: .set("OnTile"), fill: .set("TileRed"), target: .icon),
        Pair(row: "On-tile on tile-orange (icon)", text: .set("OnTile"), fill: .set("TileOrange"), target: .icon),
        Pair(row: "On-tile on tile-gray (icon)", text: .set("OnTile"), fill: .set("TileGray"), target: .icon),
        Pair(row: "On-tile on tile-blue (icon)", text: .set("OnTile"), fill: .set("TileBlue"), target: .icon),
        Pair(row: "On-tile on tile-green (icon)", text: .set("OnTile"), fill: .set("TileGreen"), target: .icon),
        Pair(row: "On-tile on tile-teal (icon)", text: .set("OnTile"), fill: .set("TileTeal"), target: .icon),
    ]

    /// Text on the screen sits on the grouped background or on a cell, and a sheet raises both.
    static let screenBackgrounds: [(name: String, color: UIColor, level: UIUserInterfaceLevel)] = [
        ("grouped background", .systemGroupedBackground, .base),
        ("cell", .secondarySystemGroupedBackground, .base),
        ("elevated grouped background", .systemGroupedBackground, .elevated),
        ("elevated cell", .secondarySystemGroupedBackground, .elevated),
    ]

    /// Main actor: `UIMutableTraits`' setters are isolated to it. Text on the screen is checked on
    /// each of its backgrounds; text on a fill, on its fill, in a screen and raised in a sheet.
    @Test(arguments: pairs, ColorSetTests.appearances) @MainActor
    func thePairMeetsItsTarget(_ pair: Pair, in appearance: (UIUserInterfaceStyle, UIAccessibilityContrast)) throws {
        let (style, contrast) = appearance
        if let only = pair.onlyIn, (only.style, only.contrast) != (style, contrast) { return }
        guard let minimum = pair.target.minimum(contrast) else { return }
        let text = try #require(pair.text.color)
        let fill = try pair.fill.map { try #require($0.color) }
        let backgrounds = fill.map { [("fill", $0, UIUserInterfaceLevel.base), ("elevated fill", $0, .elevated)] }
            ?? Self.screenBackgrounds

        for (name, background, level) in backgrounds {
            let traits = UITraitCollection {
                $0.userInterfaceStyle = style
                $0.accessibilityContrast = contrast
                $0.userInterfaceLevel = level
            }
            let ratio = try Self.ratio(text.resolvedColor(with: traits), on: background.resolvedColor(with: traits))
            // The test case's label shows the appearance as bare types, so the message names it.
            let look = (style == .dark ? "dark" : "light") + (contrast == .high ? " with Increased Contrast" : "")
            #expect(ratio >= minimum, "\(pair.row) on the \(name), \(look): \(String(format: "%.2f", ratio)):1")
        }
    }

    /// WCAG's contrast ratio. A translucent text color (the system's labels) is laid over the
    /// background first, as it's drawn.
    static func ratio(_ text: UIColor, on background: UIColor) throws -> Double {
        let back = try components(background)
        let front = try components(text)
        let laid = (0..<3).map { front.rgb[$0] * front.alpha + back.rgb[$0] * (1 - front.alpha) }
        let lighter = max(luminance(laid), luminance(back.rgb))
        let darker = min(luminance(laid), luminance(back.rgb))
        return (lighter + 0.05) / (darker + 0.05)
    }

    /// Fails rather than reading a color it can't convert to RGB as black.
    static func components(_ color: UIColor) throws -> (rgb: [Double], alpha: Double) {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        try #require(color.getRed(&red, green: &green, blue: &blue, alpha: &alpha))
        return ([red, green, blue].map { min(max(Double($0), 0), 1) }, Double(alpha))
    }

    static func luminance(_ rgb: [Double]) -> Double {
        let linear = rgb.map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
    }
}
