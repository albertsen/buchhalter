import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// The notes of a reading: a bordered text area whose first text baseline is
/// the baseline of its first line. A `TextEditor` has no text baseline of its
/// own, so a `.firstTextBaseline` grid row would put the label at the area's
/// top edge.
struct NotesEditor: View {
    @Binding var text: String
    var height: CGFloat = 70
    /// Takes the height it is offered, at least `height` (the Mac's Reading tab).
    var fills = false

    var body: some View {
        let baseline = Self.firstBaseline
        return TextEditor(text: $text)
            .font(.body)
            .frame(minHeight: height, maxHeight: fills ? .infinity : height)
            .overlay { RoundedRectangle(cornerRadius: 5).strokeBorder(Color.secondary.opacity(0.3)) }
            .alignmentGuide(.firstTextBaseline) { _ in baseline }
            .accessibilityLabel("Notes")
    }

    /// The text view's top inset plus the body font's ascender: macOS's text
    /// view has no top inset, `UITextView` has 8 pt.
    private static var firstBaseline: CGFloat {
        #if os(macOS)
        NSFont.preferredFont(forTextStyle: .body).ascender
        #else
        8 + UIFont.preferredFont(forTextStyle: .body).ascender
        #endif
    }
}
