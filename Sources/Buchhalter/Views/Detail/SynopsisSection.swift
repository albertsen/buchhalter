import SwiftUI
#if os(iOS)
import UIKit
#endif
import BuchhalterCore

/// The book's synopsis in the detail, in the serif face, with the source it
/// came from. A book without a synopsis shows no section; Find Synopsis or
/// Edit Book's Synopsis tab adds one.
struct SynopsisSection: View {
    @Environment(\.library) private var library
    @Environment(\.locale) private var locale
    var model: WindowModel
    var book: Book

    var body: some View {
        ExpandableTextSection(
            title: "Synopsis", text: book.synopsis, bookID: book.id, serif: true,
            save: save,
            footer: {
                if let source = book.synopsisSource {
                    Text(verbatim: LookupMessages(locale: locale).synopsisFrom(source))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            },
            phoneMenu: {
                #if os(iOS)
                Button("Copy", systemImage: "doc.on.doc") { UIPasteboard.general.string = book.synopsis }
                Button("Edit…", systemImage: "pencil") { model.sheet = .editSynopsis(book.id) }
                Button("Remove Synopsis", systemImage: "trash", role: .destructive) {
                    model.attempt { try library?.setSynopsis(nil, source: nil, for: book) }
                }
                #endif
            }
        )
    }

    /// An unchanged text keeps its source; an edited one is the user's.
    private func save(_ bookID: UUID, _ text: String) {
        guard let library, let target = library.book(withID: bookID), text != (target.synopsis ?? "") else { return }
        model.attempt {
            try library.updateDetails(of: target) { draft in
                draft.synopsis = text
                draft.synopsisSource = nil
            }
        }
    }
}
