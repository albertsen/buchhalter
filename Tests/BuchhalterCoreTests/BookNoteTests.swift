import Foundation
import SwiftData
import Testing
@testable import BuchhalterCore

struct NoteTextTests {
    @Test func webAddressesBecomeLinks() throws {
        let text = "Review: https://www.zeit.de/kultur/a and www.dlf.de/lesart, mail me at anna@example.org"
        let links = NoteText.links(in: text)
        #expect(links.map(\.url.absoluteString) == ["https://www.zeit.de/kultur/a", "https://www.dlf.de/lesart"])
        let attributed = NoteText.attributed(text)
        #expect(String(attributed.characters) == text)
        let linked = attributed.runs.compactMap { run in run.link.map { _ in String(attributed[run.range].characters) } }
        #expect(linked == ["https://www.zeit.de/kultur/a", "www.dlf.de/lesart"])
    }

    @Test func aNoteWithoutLinksIsPlain() {
        let attributed = NoteText.attributed("Anna recommended it.")
        #expect(attributed.runs.count == 1)
        #expect(attributed.runs.first?.link == nil)
    }
}

@MainActor
struct BookNoteTests {
    @Test func theNoteRoundTripsTrimmedAndEmptyIsNone() throws {
        let t = try TestLibrary()
        let book = try t.add("Buddenbrooks")
        var draft = BookDraft(book: book)
        draft.note = "  Anna recommended it.\nhttps://example.org  \n"
        try t.library.updateBook(book, with: draft)
        #expect(book.note == "Anna recommended it.\nhttps://example.org")
        #expect(BookDraft(book: book).note == book.note)
        draft = BookDraft(book: book)
        draft.note = "   "
        try t.library.updateBook(book, with: draft)
        #expect(book.note == nil)
    }

    @Test func removingAndEditingTheNoteUndo() throws {
        let t = try TestLibrary(undo: true)
        let book = try t.add("Buddenbrooks")
        let undo = try #require(t.library.undoManager)
        try t.library.updateDetails(of: book) { $0.note = "First" }
        #expect(undo.undoActionName == "Edit Book")
        try t.library.setNote(nil, for: book)
        #expect(book.note == nil && undo.undoActionName == "Remove Note")
        undo.undo()
        t.context.processPendingChanges()
        #expect(book.note == "First")
        undo.redo()
        t.context.processPendingChanges()
        #expect(book.note == nil)
    }

    @Test func completeLeavesTheNoteAlone() async throws {
        let t = try TestLibrary()
        let book = try t.add("Der Zauberberg", by: ["Thomas Mann"], isbn: "9783596294312")
        try t.library.setNote("Mine", for: book)
        let record = LookupRecord(
            id: "dnb:1", source: .dnb, title: "Der Zauberberg", authors: [LookupAuthor(name: "Thomas Mann")],
            year: 1924, publisher: "S. Fischer", isbn13s: ["9783596294312"], isbnDisplay: "9783596294312"
        )
        let lookup = BookLookup(services: [FakeLookupService(.dnb, records: [record])])
        _ = try await CompletionStep.complete(
            bookID: book.id, options: CompletionOptions(covers: false, synopses: false, replace: true),
            lookup: lookup, library: t.library
        )
        #expect(book.publisher == "S. Fischer" && book.note == "Mine")
    }

    @Test func aV3StoreOpensAsV4() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: LibraryLocation.storeFileName)
        do {
            let schema = Schema(versionedSchema: SchemaV3.self)
            let container = try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, url: url)])
            let book = SchemaV3.Book()
            book.title = "Buddenbrooks"
            book.synopsis = "Lübeck, 1835."
            container.mainContext.insert(book)
            try container.mainContext.save()
        }
        let container = try LibraryContainer.make(at: url)
        let book = try #require(Library(context: container.mainContext).fetchBooks().first)
        #expect(book.title == "Buddenbrooks" && book.synopsis == "Lübeck, 1835.")
        #expect(book.note == nil)
    }
}
