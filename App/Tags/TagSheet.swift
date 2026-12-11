import NudgeEngine
import SwiftUI

/// Which sheet is open: a new tag, or a rename.
enum TagSheetKind: Identifiable {
    case new
    case rename(Tag)

    /// What the name field starts with.
    var initialName: String {
        switch self {
        case .new: ""
        case .rename(let tag): tag.name
        }
    }

    /// Whether closing the sheet would lose the field's `text`: anything other than what it opened
    /// with, leaving out spaces at either end, as the reminder form does with its title.
    func hasChanges(text: String) -> Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines) != initialName
    }

    /// The tag being renamed, or `nil` for a new one.
    var renamedTagID: Tag.ID? {
        if case .rename(let tag) = self { tag.id } else { nil }
    }

    var title: Text {
        switch self {
        case .new: Text("New Tag", comment: "Title of the sheet that adds a tag.")
        case .rename: Text("Rename Tag", comment: "Title of the sheet that renames a tag.")
        }
    }

    var hint: Text {
        switch self {
        case .new:
            Text("One word. Spaces become hyphens. Add it to a reminder when you create or edit one.", comment: "New Tag sheet: under the name field.")
        case .rename:
            Text("One word. Spaces become hyphens. Every reminder with this tag gets the new name.", comment: "Rename Tag sheet: under the name field.")
        }
    }

    var id: String {
        switch self {
        case .new: "new"
        case .rename(let tag): tag.id.uuidString
        }
    }
}

/// The sheet that adds a tag or renames one, as the mockup's `tagSheet`: a tile, the name, and
/// under it why the name can't be used. Done stays off until the name can be.
struct TagSheet: View {
    let kind: TagSheetKind
    let engine: Engine

    @Environment(AppModel.self) private var model: AppModel?
    @Environment(\.dismiss) private var dismiss
    @State private var text: String
    /// What the engine refused on Done, when the sheet's copy of the tags had gone stale, and the
    /// name it refused: shown while the field holds that name, so removing Return's line break
    /// doesn't wipe it, and any other name hides it.
    @State private var refused: (problem: TagNameDraft.Problem, name: String)?
    @FocusState private var isFocused: Bool
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @ScaledMetric(relativeTo: .largeTitle) private var scaledTileSize: CGFloat = Design.Size.tagTileLarge

    /// Not scaled at accessibility sizes: the tile only decorates, and grown with the text it
    /// pushed the field and its error message down behind the keyboard.
    private var tileSize: CGFloat {
        dynamicTypeSize.isAccessibilitySize ? Design.Size.tagTileLarge : scaledTileSize
    }

    init(kind: TagSheetKind, engine: Engine) {
        self.kind = kind
        self.engine = engine
        _text = State(initialValue: kind.initialName)
    }

    private var draft: TagNameDraft {
        TagNameDraft(text: text, renaming: kind.renamedTagID, in: engine)
    }

    private var hasChanges: Bool { kind.hasChanges(text: text) }

    private var isCompactHeight: Bool { verticalSizeClass == .compact }

    private var shownProblem: TagNameDraft.Problem? {
        draft.shownProblem ?? refused.flatMap { $0.name == text ? $0.problem : nil }
    }

    var body: some View {
        NavigationStack {
            Form {
                // Left out in landscape: with the keyboard up there is no room for a decoration.
                if !isCompactHeight {
                    Section {
                        RoundTile(symbol: "tag", size: tileSize)
                            .frame(maxWidth: .infinity)
                            .listRowBackground(Color.clear)
                    }
                }
                Section {
                    // Vertical, so a long name wraps and reads whole as it's typed at any size (#602).
                    TextField(text: $text, axis: .vertical) {
                        Text("Tag Name", comment: "The New Tag and Rename Tag sheet's field for the tag's name.")
                    }
                    .multilineTextAlignment(.center)
                    .font(.body.weight(.semibold))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .focused($isFocused)
                    // Return arrives as a line break, not a submit: see TagNameEdit.
                    .onChange(of: text) { old, new in
                        let edit = TagNameEdit(from: old, to: new)
                        if edit.text != new { text = edit.text }
                        if edit.isReturn { save(edit.text) }
                    }
                } header: {
                    // In landscape the keyboard covers whatever sits below the field (even at the
                    // largest text size the field alone ends at its edge), so the error goes above it.
                    if isCompactHeight, let problem = shownProblem {
                        problemText(problem)
                    }
                } footer: {
                    VStack(alignment: .leading, spacing: Design.Spacing.s1) {
                        if !isCompactHeight, let problem = shownProblem {
                            problemText(problem)
                        }
                        kind.hint
                    }
                }
            }
            .navigationTitle(kind.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    DiscardingCancelButton(hasChanges: hasChanges)
                }
                ToolbarItem(placement: .confirmationAction) {
                    let name = Text("Done", comment: "The tag sheet's confirm button (a checkmark).")
                    Button(role: .confirm) { save(text) } label: {
                        Label {
                            name
                        } icon: {
                            Image(systemName: "checkmark")
                        }
                    }
                    .disabled(model == nil || draft.problem != nil)
                    .dimmedBecause(draft.problem?.message, label: name)
                }
            }
            .speaksAsItChanges(shownProblem, sentence: \.message)
        }
        .onAppear { isFocused = true }
        // A swipe down mustn't lose a typed name; Cancel asks first instead.
        .interactiveDismissDisabled(hasChanges)
    }

    private func problemText(_ problem: TagNameDraft.Problem) -> some View {
        Text(problem.message)
        .font(.footnote)
        .textCase(nil)
        .foregroundStyle(Color.negative)
        // A header's content is read as a heading; the error is a message, in either place.
        .accessibilityRemoveTraits(.isHeader)
    }

    /// Saves `name`, passed in because Return saves in the same change that sets the field.
    private func save(_ name: String) {
        guard let model, TagNameDraft(text: name, renaming: kind.renamedTagID, in: engine).problem == nil else { return }
        do throws(TagNameError) {
            if let renamedTagID = kind.renamedTagID {
                try model.renameTag(renamedTagID, to: name)
            } else {
                try model.createTag(named: name)
            }
            dismiss()
        } catch {
            // The draft checked the same rules, so this is only a tag that changed under the sheet.
            refused = (TagNameDraft.Problem(error), name)
        }
    }
}

#if DEBUG
#Preview("New") {
    TagSheet(kind: .new, engine: .myDayPreview())
}

#Preview("Rename, taken") {
    let engine = Engine.myDayPreview()
    if let work = engine.tags.first(where: { $0.name == "work" }) {
        TagSheet(kind: .rename(work), engine: engine)
    }
}
#endif
