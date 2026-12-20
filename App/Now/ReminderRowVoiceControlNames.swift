import SwiftUI

/// What Voice Control calls a reminder row: its title, and for one longer than three words also its
/// first three words and its first word. A row's combined VoiceOver label starts with the time, or a Sent row's person,
/// so the title is given as the name (#647). The iPhone didn't hear a long title in full, nor its first
/// three words when they held an apostrophe, but did its first word (as a switch's title, #646).
enum ReminderRowVoiceControlNames {
    static let startWordCount = 3

    static func names(forTitle title: String) -> [String] {
        let words = title.split(whereSeparator: \.isWhitespace)
        guard words.count > startWordCount else { return [title] }
        return [title, words.prefix(startWordCount).joined(separator: " "), String(words[0])]
    }
}

extension View {
    /// Names a combined reminder row by its title for Voice Control (`ReminderRowVoiceControlNames`).
    /// The titles are the person's own words, so they are never translated.
    func voiceControlNames(forTitle title: String) -> some View {
        accessibilityInputLabels(ReminderRowVoiceControlNames.names(forTitle: title).map { Text(verbatim: $0) })
    }
}
