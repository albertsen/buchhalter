import SwiftUI
import BuchhalterCore

/// The reading of the draft: the status, then the dates, rating and notes the
/// status takes; the editor's Reading tab. The sheet keeps the rule that
/// Reading starts today, because a scan round sets the status without
/// showing this view.
struct ReadingEditor: View {
    @Binding var draft: BookDraft

    var body: some View {
        Grid(alignment: .topLeading, horizontalSpacing: 12, verticalSpacing: 10) {
            row("Status") {
                StatusSegments(status: $draft.status)
            }
            switch draft.status {
            case .reading:
                row("Started") {
                    DateField(label: "Started", date: startedBinding)
                }
                notesRow
            case .read:
                row("Started") { OptionalDatePicker(date: $draft.startedAt, label: "Started") }
                row("Finished on") { OptionalDatePicker(date: $draft.finishedAt, label: "Finished on") }
                if draft.issues.contains(.finishBeforeStart) {
                    GridRow {
                        Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
                        Text("The finish date can't be before the start date.")
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.error)
                    }
                }
                row("Rating") { StarRatingControl(rating: $draft.rating) }
                notesRow
            case .wantToRead, nil:
                GridRow {
                    Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
                    Text("Dates, a rating and notes come with Reading and Read.")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    /// Fills the rest of the Mac's tab; a fixed height in the scrolling iOS tab.
    private var notesRow: some View {
        row("Notes") {
            #if os(iOS)
            NotesEditor(text: $draft.notes, height: 220)
            #else
            NotesEditor(text: $draft.notes, fills: true)
            #endif
        }
    }

    private var startedBinding: Binding<Date> {
        Binding(
            get: { draft.startedAt ?? Calendar.current.startOfDay(for: .now) },
            set: { draft.startedAt = $0 }
        )
    }

    private func row<Content: View>(_ label: LocalizedStringKey, @ViewBuilder content: () -> Content) -> some View {
        GridRow(alignment: .firstTextBaseline) {
            Text(label)
                .foregroundStyle(.secondary)
                .fixedSize()
                .frame(minWidth: 70, alignment: .trailing)
                .gridColumnAlignment(.trailing)
            content()
        }
    }
}
