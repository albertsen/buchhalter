import SwiftUI
import BuchhalterCore

/// The four parts of Add and Edit Book, shown as tabs under the header.
enum EditorTab: Hashable {
    case book, note, reading, synopsis
}

/// The synopsis of the draft: a plain text area, where it came from, Remove
/// Synopsis, and the lookup's offer when a source has a different text: the
/// editor's Synopsis tab.
struct SynopsisEditor: View {
    @Environment(\.locale) private var locale
    @Binding var draft: BookDraft
    var lookup: LookupModel

    @State private var showsOffered = false

    private var messages: LookupMessages { LookupMessages(locale: locale) }

    /// Typing clears the source: an edited text is the user's.
    private var text: Binding<String> {
        Binding(
            get: { draft.synopsis },
            set: { newValue in
                guard newValue != draft.synopsis else { return }
                draft.synopsis = newValue
                draft.synopsisSource = nil
            }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            offer
            TextEditor(text: text)
                .font(editorFont)
                .lineSpacing(3)
                .scrollContentBackground(.hidden)
                .padding(6)
                .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 6))
                .overlay {
                    RoundedRectangle(cornerRadius: 6).strokeBorder(Color.secondary.opacity(0.3))
                    if lookup.result?.isHighlighted(.synopsis, in: draft) == true {
                        RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.filledBorder, lineWidth: 1)
                    }
                }
                .accessibilityLabel("Synopsis")
            HStack(spacing: 12) {
                if let source = draft.synopsisSource, !draft.synopsis.isEmpty {
                    Text(verbatim: messages.synopsisFrom(source))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Remove Synopsis") { remove() }
                    .controlSize(.small)
                    .disabled(draft.synopsis.isEmpty)
            }
        }
    }

    private var editorFont: Font {
        #if os(iOS)
        Theme.serif(17, weight: .regular)
        #else
        Theme.serif(14, weight: .regular)
        #endif
    }

    private func remove() {
        draft.synopsis = ""
        draft.synopsisSource = nil
    }

    /// "Google Books has a different synopsis · Show · Use", and the source's
    /// text under it while Show is on.
    @ViewBuilder
    private var offer: some View {
        if let result = lookup.result, result.showsOffer(.synopsis, in: draft),
           let source = result.offeredSynopsisSource {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 4) {
                    Text(verbatim: messages.differentSynopsis(source))
                    Text(verbatim: "·")
                    Button(showsOffered ? "Hide" : "Show") { showsOffered.toggle() }
                        .linkButtonStyle()
                    Text(verbatim: "·")
                    Button("Use") {
                        lookup.use(.synopsis, draft: &draft)
                        showsOffered = false
                    }
                    .linkButtonStyle()
                    .accessibilityLabel("Use Found Synopsis")
                }
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                if showsOffered {
                    ScrollView {
                        Text(verbatim: result.offerValue(.synopsis, formatting: BookFormatting(locale: locale)))
                            .font(editorFont)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(8)
                    }
                    .frame(maxHeight: 140)
                    .background(Theme.filledFill, in: RoundedRectangle(cornerRadius: 6))
                }
            }
        }
    }
}

/// The editor's Book, Note, Reading and Synopsis tabs, drawn like `StatusSegments` so
/// a tab can carry a dot: green on Synopsis after Complete filled or offered
/// it, red on Reading while its dates are wrong.
struct EditorTabs: View {
    @Binding var tab: EditorTab
    var marksSynopsis: Bool
    var marksReadingError: Bool

    var body: some View {
        HStack(spacing: 0) {
            segment(.book) { Text("Book") }
            segment(.note) { Text("Note") }
            segment(.reading) {
                Text("editorTab.reading")
                    .overlay(alignment: .trailing) {
                        if marksReadingError {
                            dot(Theme.error).accessibilityLabel("The finish date can't be before the start date.")
                        }
                    }
            }
            segment(.synopsis) {
                Text("Synopsis")
                    .overlay(alignment: .trailing) {
                        if marksSynopsis {
                            dot(Theme.accent).accessibilityLabel("Filled by Complete")
                        }
                    }
            }
        }
        .padding(2)
        .background(Color.secondary.opacity(0.15), in: RoundedRectangle(cornerRadius: 7))
        #if os(macOS)
        .fixedSize()
        #endif
        .accessibilityElement(children: .contain)
    }

    /// Drawn in the segment's padding, beside the label, so a dot appearing
    /// moves neither the label nor the tabs.
    private func dot(_ color: Color) -> some View {
        Circle().fill(color).frame(width: 6, height: 6).offset(x: 11)
    }

    private func segment<Label: View>(_ value: EditorTab, @ViewBuilder label: () -> Label) -> some View {
        let isSelected = tab == value
        return Button {
            tab = value
        } label: {
            label()
                #if os(iOS)
                // Full width and a finger's height, like the status segments.
                .font(.system(size: 14, weight: isSelected ? .semibold : .regular))
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity)
                .frame(height: 32)
                #else
                .font(.system(size: 12, weight: isSelected ? .semibold : .regular))
                .padding(.horizontal, 16)
                .frame(height: 22)
                #endif
                .background {
                    if isSelected {
                        RoundedRectangle(cornerRadius: 5).fill(.background)
                            .shadow(color: .black.opacity(0.15), radius: 1, y: 0.5)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : .isButton)
    }
}
