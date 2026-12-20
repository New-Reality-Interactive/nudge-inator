import Testing
@testable import NudgeInator

/// What Voice Control calls a reminder row (#647): its title, and for a long one also its first
/// three words and its first word, since the iPhone didn't hear a long title in full but did its first word.
struct ReminderRowVoiceControlNamesTests {
    @Test("A short title is its own only name")
    func shortTitle() {
        #expect(ReminderRowVoiceControlNames.names(forTitle: "Take the pills") == ["Take the pills"])
        #expect(ReminderRowVoiceControlNames.names(forTitle: "Bins") == ["Bins"])
    }

    @Test("A long title is named in full first, then by its first three words and its first word")
    func longTitle() {
        #expect(
            ReminderRowVoiceControlNames.names(forTitle: "Book the car's annual service and ask about the squeaky brakes")
                == ["Book the car's annual service and ask about the squeaky brakes", "Book the car's", "Book"]
        )
        #expect(ReminderRowVoiceControlNames.names(forTitle: "Reply to Alex about the lease") == ["Reply to Alex about the lease", "Reply to Alex", "Reply"])
    }

    @Test("Extra spaces and line breaks don't change the start")
    func spacing() {
        #expect(ReminderRowVoiceControlNames.names(forTitle: "  Call   the\ndentist about the bill ") == ["  Call   the\ndentist about the bill ", "Call the dentist", "Call"])
    }

    @Test("An empty title has the empty name only")
    func emptyTitle() {
        #expect(ReminderRowVoiceControlNames.names(forTitle: "") == [""])
    }

    @Test("A one-word tag is its own only name; a longer one adds its first word (#648)")
    func tagName() {
        #expect(ReminderRowVoiceControlNames.names(forTagName: "health") == ["health"])
        #expect(ReminderRowVoiceControlNames.names(forTagName: "work trip") == ["work trip", "work"])
        #expect(ReminderRowVoiceControlNames.names(forTagName: "dad's  birthday\nplans") == ["dad's  birthday\nplans", "dad's"])
        #expect(ReminderRowVoiceControlNames.names(forTagName: "") == [""])
    }
}
