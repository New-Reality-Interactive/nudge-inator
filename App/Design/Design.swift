import CoreGraphics

/// DESIGN.md's radii, spacing and sizes (frontmatter `rounded`, `spacing` and `components`), in
/// points. Views use these instead of repeating literals. Colors are in `DesignColors.swift`.
enum Design {
    /// The 4 / 8 / 12 / 16 / 24 scale, and the named gaps on it.
    enum Spacing {
        static let s1: CGFloat = 4
        static let s2: CGFloat = 8
        static let s3: CGFloat = 12
        static let s4: CGFloat = 16
        static let s5: CGFloat = 24
        /// The side margin of inset grouped sections.
        static let margin: CGFloat = 16
        /// Between any two controls with a visible shape (Done and Edit buttons, tokens).
        static let controlGap: CGFloat = 12
        /// The least height of a row, and of every button.
        static let rowMin: CGFloat = 44
        /// Landscape content is centered at this width (ticket 23).
        static let readableWidth: CGFloat = 672
        /// A nudge card at least this wide puts its actions in a side column.
        static let wideCard: CGFloat = 540
        /// Between lines of one block of text, such as a row's title and its detail (the mockup's
        /// 2 px margins).
        static let line: CGFloat = 2
        /// A nudge card's padding above and below its content (the mockup's `.nudgecard`).
        static let cardVertical: CGFloat = 14
        /// A 7-day history cell's padding above and below (the mockup's `.hday`).
        static let historyCellVertical: CGFloat = 3
        /// Between a wide nudge card's text and its side column (the mockup's `.nc` gap).
        static let sideColumnGap: CGFloat = 20
    }

    enum Radius {
        /// Buttons, inset lists.
        static let control: CGFloat = 10
        /// Nudge cards and permission banners.
        static let card: CGFloat = 12
        /// Tag tokens, drawn by the system.
        static let token: CGFloat = 7
        /// The Pro screen's star tile (the mockup's `.pro-top .ico`).
        static let proTile: CGFloat = 14
        /// A 7-day history cell's today fill (the mockup's `.hday`).
        static let historyCell: CGFloat = 7
        /// Sheet tops, set by the system.
        static let sheet: CGFloat = 38
        /// A count cell, set inside the Counts container's own radius (the mockup's `.count`).
        static let countCell: CGFloat = 8
        /// Capsules: bar buttons, filter tokens, the strength badge, the nudge meter.
        static let full: CGFloat = 9999
    }

    /// The fixed sizes components name.
    enum Size {
        /// The nudge card's leading urgency stripe.
        static let stripeWidth: CGFloat = 5
        /// The nudge meter's track.
        static let meterHeight: CGFloat = 6
        /// The chosen count's inset accent ring on My Day.
        static let ringWidth: CGFloat = 2
        /// The line in My Day's "Now" marker, and how opaque it is (the mockup's `.marker::after`).
        static let nowMarkerLine: CGFloat = 1
        static let nowMarkerLineOpacity: Double = 0.6
        /// The permission banner's border.
        static let bannerBorder: CGFloat = 2
        /// The least height of a swiped list row's content. With the list's row padding that makes
        /// a row of 78 pt, the shortest the system draws a swipe tile round on (#126); not
        /// documented, measured on iOS 26.5 and 27.0.
        static let swipeRowContentHeight: CGFloat = 48
        /// A wide nudge card's side column, at the default text size (the mockup's 13rem).
        static let sideColumn: CGFloat = 208
        /// A Now row's time column, at the default text size: wide enough for "12:30 PM".
        static let timeColumn: CGFloat = 72
        /// The strength badge's padding inside its outline (the mockup's `.cap`).
        static let badgeVerticalPadding: CGFloat = 1
        static let badgeLeadingPadding: CGFloat = 6
        /// The round gray tag tile in a Tags row (the mockup's `.ico`, 1.8125 rem), and the large
        /// one at the top of the New Tag and Rename Tag sheet.
        static let tagTile: CGFloat = 29
        static let tagTileLarge: CGFloat = 84
        /// The rounded icon tile in a Settings row (the mockup's `.ico`), at the default text size.
        static let settingsTile: CGFloat = 29
        /// The Pro screen's star tile (the mockup's `.pro-top .ico`, 3.75rem), at the default text size.
        static let proTile: CGFloat = 60
        /// How Sharing Works: a numbered step's circle and a page dot (the mockup's `.tut-steps` and
        /// `.tut-dots`), at the default text size.
        static let stepNumber: CGFloat = 26
        static let pageDot: CGFloat = 8
    }
}
