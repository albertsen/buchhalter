import SwiftUI
import UniformTypeIdentifiers

extension UTType {
    /// Declared in Info.plist (`UTExportedTypeDeclarations`), so a stray text
    /// drop is never mistaken for a book.
    nonisolated static let buchhalterBook = UTType(exportedAs: "local.buchhalter.book", conformingTo: .data)
}

/// What a dragged book or collection carries: its id. One type for both, so a
/// sidebar row needs only one drop destination.
nonisolated struct LibraryDragItem: Codable, Transferable {
    enum Kind: String, Codable { case book, collection }

    var kind: Kind
    var id: UUID

    nonisolated static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: .buchhalterBook)
    }
}

/// An image dropped from Finder, Preview or a browser.
nonisolated struct DroppedImage: Transferable {
    let data: Data

    nonisolated static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(importedContentType: .image) { DroppedImage(data: $0) }
        FileRepresentation(importedContentType: .image) { received in
            DroppedImage(data: try Data(contentsOf: received.file))
        }
    }
}
