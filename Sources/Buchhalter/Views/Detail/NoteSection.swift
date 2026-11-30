import SwiftUI
#if os(iOS)
import UIKit
#endif
import BuchhalterCore

/// The book's own note in the detail, above the synopsis: the reader's text
/// before the publisher's. Its web addresses are links. A book without a note
/// shows no section; Add Note… or Edit Book's Note tab adds one.
struct NoteSection: View {
    @Environment(\.library) private var library
    var model: WindowModel
    var book: Book

    var body: some View {
        ExpandableTextSection(
            title: "Note", text: book.note, bookID: book.id, serif: false, showsLinks: true,
            save: save,
            footer: { EmptyView() },
            phoneMenu: {
                #if os(iOS)
                Button("Copy", systemImage: "doc.on.doc") { UIPasteboard.general.string = book.note }
                Button("Edit…", systemImage: "pencil") { model.sheet = .editNote(book.id) }
                Button("Remove Note", systemImage: "trash", role: .destructive) {
                    model.attempt { try library?.setNote(nil, for: book) }
                }
                #endif
            }
        )
    }

    private func save(_ bookID: UUID, _ text: String) {
        guard let library, let target = library.book(withID: bookID), text != (target.note ?? "") else { return }
        model.attempt { try library.updateDetails(of: target) { $0.note = text } }
    }
}
