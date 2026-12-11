import NudgeEngine
import SwiftUI

/// The Tags list: a row per tag, which opens the tag's details page. A trailing swipe offers Reminders,
/// Edit and Delete. When nothing matches, the count stays above the no-match state, and the footer goes.
struct TagsList: View {
    let screen: TagsScreen
    let filter: TagListFilter
    /// Each new value puts VoiceOver on the count, which reads the result itself.
    let countFocusRequests: Int
    /// The no-match state's button: clears the search and the filter.
    let clearAll: () -> Void
    let rename: (Tag) -> Void
    /// Opens the tag's reminders page.
    let showReminders: (Tag) -> Void
    /// Called once the person confirms.
    let delete: (TagSummary) -> Void

    @AccessibilityFocusState private var countFocused: Bool

    var body: some View {
        SearchResultsContainer(countFocus: $countFocused) { didClear in
            List {
                Section {
                    ForEach(screen.rows, id: \.tag.id) { summary in
                        TagRow(
                            summary: summary,
                            rename: { rename(summary.tag) },
                            showReminders: { showReminders(summary.tag) },
                            delete: { delete(summary) }
                        )
                    }
                    if screen.emptyState == .noMatch {
                        TagsNoMatchView(filter: filter) {
                            clearAll()
                            didClear()
                        }
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                    }
                } header: {
                    CountHeaderRow(count: screen.countText, countFocus: $countFocused)
                        .textCase(nil)
                } footer: {
                    if screen.emptyState == nil {
                        Text("Tags are labels you add to reminders. Choose one to see every reminder that has it.", comment: "Tags: under the list.")
                    }
                }
            }
        }
        .onChange(of: countFocusRequests) { countFocused = true }
        // A row a delete or the minute's read takes out animates, and a Sort choice slides the rows
        // to their new places (Brian, on the iPhone, #140). With Reduce Motion on, the list
        // cross-dissolves instead, with no row moving (#605).
        .animatesOrDissolves(value: screen.rows.map(\.tag.id))
    }
}

/// Says nothing matches, never that there are no tags, and names what's narrowing the list.
private struct TagsNoMatchView: View {
    let filter: TagListFilter
    let clear: () -> Void

    var body: some View {
        ContentUnavailableView {
            EmptyStateLabel(systemImage: filter.noMatchSystemImage) {
                Text(filter.noMatchTitle)
            }
        } description: {
            Text(filter.noMatchText)
        } actions: {
            Button(action: clear) {
                Text(filter.noMatchClearTitle)
            }
            .buttonStyle(.bordered)
        }
    }
}

/// A tag's row. It opens the tag's details. A right-to-left swipe shows Delete, Edit and Reminders,
/// left to right, so Reminders is at the edge; Delete asks first. Nothing is on the leading edge and
/// there's no full swipe, so a stray swipe neither renames, deletes nor opens anything. VoiceOver
/// gets the same actions as the row's own (DESIGN.md, Swipe actions).
private struct TagRow: View {
    let summary: TagSummary
    let rename: () -> Void
    let showReminders: () -> Void
    let delete: () -> Void

    @State private var isConfirmingDelete = false

    var body: some View {
        NavigationLink(value: OpenedTag(id: summary.tag.id)) {
            TagRowContent(summary: summary)
                .frame(minHeight: Design.Size.swipeRowContentHeight)
        }
        .rowActions([
            RowAction(kind: .reminders, label: listLabel, action: showReminders, voiceOverLabel: remindersLabel),
            RowAction(kind: .edit, label: editLabel, action: rename),
            RowAction(kind: .delete, label: deleteLabel, action: { isConfirmingDelete = true }),
        ])
        .deleteTagConfirmation(summary, isPresented: $isConfirmingDelete, delete: delete)
    }

    private var editLabel: Text {
        Text("Edit", comment: "Tags: a row's swipe action and VoiceOver action that opens the sheet that renames the tag.")
    }

    /// Short, so the three tiles stay circles: "Reminders" widened them into ovals (#378).
    private var listLabel: Text {
        Text("List", comment: "Tags: the word under a row's swipe tile that opens the tag's reminders. Short, so the tile stays a circle.")
    }

    private var remindersLabel: Text {
        Text("Reminders", comment: "Tags: a row's VoiceOver action that opens the tag's reminders.")
    }

    private var deleteLabel: Text {
        Text("Delete", comment: "Tags: a row's swipe action and VoiceOver action that asks before deleting the tag.")
    }
}

/// The tile, name and counts of a tag's row.
private struct TagRowContent: View {
    let summary: TagSummary

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .body) private var tileSize: CGFloat = Design.Size.tagTile

    /// Not past the least tap height: stacked above the text, a tile scaled with it only costs room.
    private var tile: CGFloat {
        dynamicTypeSize.isAccessibilitySize ? min(tileSize, Design.Spacing.rowMin) : tileSize
    }

    var body: some View {
        // Stacked at accessibility sizes: beside a tile that large, a long name like
        // "#appointments" had a few letters of width and broke mid-word.
        SizeAdaptiveStack(rowSpacing: Design.Spacing.s3, stackedSpacing: Design.Spacing.s2) {
            RoundTile(symbol: "tag", size: tile)
            VStack(alignment: .leading, spacing: Design.Spacing.line) {
                Text(verbatim: summary.tag.label)
                    .font(.body)
                Text(summary.styledCounts)
                    .font(.subheadline)
                    .foregroundStyle(Color(uiColor: .secondaryLabel))
            }
        }
        .accessibilityElement(children: .combine)
    }
}

#if DEBUG
#Preview("No match") {
    List {
        TagsNoMatchView(filter: TagListFilter(search: "zebra")) {}
            .listRowBackground(Color.clear)
    }
}

#Preview("No match, filter") {
    List {
        TagsNoMatchView(filter: TagListFilter(hasNoReminders: true)) {}
            .listRowBackground(Color.clear)
    }
}

#Preview("No match, search and filter") {
    List {
        TagsNoMatchView(filter: TagListFilter(search: "zebra", hasNoReminders: true)) {}
            .listRowBackground(Color.clear)
    }
}
#endif
