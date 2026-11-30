import SwiftUI
#if os(iOS)
import UIKit
#endif
import BuchhalterCore

/// A titled text in the book detail, shared by the note and the synopsis:
/// cut after four lines with More and Less (measured against a hidden full
/// copy), and on the Mac a click on the text edits it in place, like the
/// header's fields: Return or clicking elsewhere saves, ⌥Return or ⇧Return
/// starts a new line, Escape cancels. The field is as tall as its text. No
/// section without a text. With `showsLinks` the text's web addresses are
/// links; a click on one opens it and does not start editing.
struct ExpandableTextSection<Footer: View, PhoneMenu: View>: View {
    var title: LocalizedStringKey
    var text: String?
    /// The book shown: a change collapses the text and saves an open edit to
    /// the book it began on.
    var bookID: UUID
    var serif: Bool
    var showsLinks = false
    /// Saves an edited text (trimmed; empty removes it) to the book it began
    /// on, when it differs from that book's text.
    var save: (UUID, String) -> Void
    @ViewBuilder var footer: () -> Footer
    /// iOS: the long-press menu on the text.
    @ViewBuilder var phoneMenu: () -> PhoneMenu

    @State private var isExpanded = false
    @State private var isEditing = false
    @State private var editText = ""
    @State private var editingBookID: UUID?
    @State private var isHovered = false
    @State private var fullHeight: CGFloat = 0
    @State private var shownHeight: CGFloat = 0
    /// When a link in the text was last clicked, so the same click does not edit.
    @State private var linkClickedAt = Date.distantPast
    @FocusState private var editorFocused: Bool

    private static var collapsedLines: Int { 4 }

    var body: some View {
        if text != nil || isEditing {
            VStack(alignment: .leading, spacing: 8) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.secondary)
                if isEditing {
                    editor
                } else if let text {
                    shown(text)
                    if canExpand {
                        Button(isExpanded ? "Less" : "More") { isExpanded.toggle() }
                            .linkButtonStyle()
                            .font(.system(size: 12))
                    }
                    footer()
                }
            }
            .frame(maxWidth: 620, alignment: .leading)
            .onChange(of: bookID) {
                finish()
                isExpanded = false
            }
        }
    }

    // MARK: Text

    private var textFont: Font {
        #if os(iOS)
        serif ? Theme.serif(16, weight: .regular) : .system(size: 16)
        #else
        serif ? Theme.serif(14, weight: .regular) : .system(size: 13)
        #endif
    }

    private func content(_ text: String) -> Text {
        showsLinks ? Text(NoteText.attributed(text)) : Text(verbatim: text)
    }

    private func shown(_ text: String) -> some View {
        content(text)
            .font(textFont)
            .lineSpacing(3)
            .tint(Theme.accent)
            .lineLimit(isExpanded ? nil : Self.collapsedLines)
            .frame(maxWidth: .infinity, alignment: .leading)
            .environment(\.openURL, OpenURLAction { _ in
                linkClickedAt = .now
                return .systemAction
            })
            #if os(macOS)
            .padding(.horizontal, 3)
            .background { RoundedRectangle(cornerRadius: 4).fill(Color.primary.opacity(isHovered ? 0.06 : 0)) }
            .padding(.horizontal, -3)
            .contentShape(Rectangle())
            .onHover { isHovered = $0 }
            // Simultaneous, so a click on a link still opens it; the link's
            // action marks the click, and only a click beside links edits.
            .simultaneousGesture(TapGesture().onEnded {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                    if Date.now.timeIntervalSince(linkClickedAt) > 0.4 { begin() }
                }
            })
            .accessibilityAction(named: Text("Edit")) { begin() }
            #else
            .textSelection(.enabled)
            .contextMenu { phoneMenu() }
            #endif
            // A hidden copy without the limit tells whether the limit cuts anything.
            .background(alignment: .topLeading) {
                content(text)
                    .font(textFont)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .hidden()
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { fullHeight = $0 }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { shownHeight = $0 }
    }

    /// The collapsed text is shorter than the whole by more than rounding.
    private var canExpand: Bool { isExpanded || fullHeight > shownHeight + 1 }

    // MARK: Editing (Mac)

    /// A `TextEditor` scrolls inside a fixed frame; the hidden copy of the
    /// text underneath gives it the height of the whole text, plus one line
    /// so a new line never scrolls.
    private var editor: some View {
        ZStack(alignment: .topLeading) {
            Text(verbatim: editText + "\n ")
                .font(textFont)
                .lineSpacing(3)
                .padding(.horizontal, 5)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .hidden()
            TextEditor(text: $editText)
                .font(textFont)
                .lineSpacing(3)
                .scrollContentBackground(.hidden)
                .scrollDisabled(true)
                .focused($editorFocused)
        }
        .padding(4)
        .background(RoundedRectangle(cornerRadius: 4).fill(Color.primary.opacity(0.06)))
        .overlay { RoundedRectangle(cornerRadius: 4).strokeBorder(Theme.accent, lineWidth: 1.5) }
        .onKeyPress(.escape) {
            isEditing = false
            editingBookID = nil
            return .handled
        }
        // Return saves, like the header's fields; with ⌥ or ⇧ it is a new line.
        .onKeyPress(.return, phases: .down) { press in
            guard press.modifiers.isDisjoint(with: [.option, .shift]) else { return .ignored }
            finish()
            return .handled
        }
        .onChange(of: editorFocused) { _, now in
            if !now { finish() }
        }
        .onAppear { editorFocused = true }
        .accessibilityLabel(Text(title))
    }

    private func begin() {
        #if os(macOS)
        guard !isEditing else { return }
        editText = text ?? ""
        editingBookID = bookID
        isEditing = true
        #endif
    }

    private func finish() {
        guard isEditing, let target = editingBookID else { return }
        isEditing = false
        editingBookID = nil
        // The owner compares with the book's text, which may be another book's
        // by now, and saves only a change.
        save(target, editText.trimmingCharacters(in: .whitespacesAndNewlines))
    }
}
