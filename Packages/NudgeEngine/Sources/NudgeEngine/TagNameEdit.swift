/// What one edit to the New Tag and Rename Tag sheet's name means. The field wraps (a vertical text
/// field) so a long name reads whole at any text size, and such a field takes Return as a new line
/// rather than a submit. A tag is one word, so the line never stays: Return saves, as Done does.
public struct TagNameEdit: Equatable, Sendable {
    /// The name to keep.
    public let text: String
    /// Whether the edit was Return, which saves as Done does.
    public let isReturn: Bool

    public init(from old: String, to new: String) {
        if Self.isReturn(from: old, to: new) {
            // Return over a selection would have replaced it; the name stays as it was.
            text = old
            isReturn = true
        } else {
            // A pasted line break is a space, which the engine makes a hyphen on save.
            text = String(new.map { $0.isNewline ? " " : $0 })
            isReturn = false
        }
    }

    /// Return puts one line break at the caret, replacing any selected text, and nothing else: what
    /// comes before and after the break is the old name's start and end.
    private static func isReturn(from old: String, to new: String) -> Bool {
        guard let lineBreak = new.firstIndex(where: \.isNewline),
              new.filter(\.isNewline).count == 1 else { return false }
        let before = new[..<lineBreak]
        let after = new[new.index(after: lineBreak)...]
        return before.count + after.count <= old.count
            && old.hasPrefix(before) && old.hasSuffix(after)
    }
}
