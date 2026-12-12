import Testing
@testable import NudgeEngine

/// What one edit to the New Tag and Rename Tag sheet's name means. The field wraps, and a wrapping
/// field takes Return as a new line; a tag is one word, so Return saves and no line stays.
struct TagNameEditTests {
    @Test(arguments: [
        // At the end of the name.
        ("garden", "garden\n"),
        // With the caret inside the name.
        ("gardenchores", "garden\nchores"),
        // Over selected text ("chores"), which Return would otherwise have replaced.
        ("gardenchores", "garden\n"),
    ])
    func returnSavesAndKeepsTheNameAsItWas(old: String, new: String) {
        let edit = TagNameEdit(from: old, to: new)

        #expect(edit.text == old)
        #expect(edit.isReturn)
    }

    @Test func aPastedLineBreakBecomesASpaceAndDoesNotSave() {
        let edit = TagNameEdit(from: "", to: "garden\nchores")

        #expect(edit.text == "garden chores")
        #expect(!edit.isReturn)
    }

    @Test func typingKeepsTheTextAndDoesNotSave() {
        let edit = TagNameEdit(from: "garde", to: "garden")

        #expect(edit.text == "garden")
        #expect(!edit.isReturn)
    }
}
