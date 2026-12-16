import CoreGraphics
import Foundation
import ImageIO
import SwiftData
import Testing
import UniformTypeIdentifiers
@testable import BuchhalterCore

@MainActor
struct AgentToolsTests {
    let t: TestLibrary
    let tools: AgentTools

    init() throws {
        t = try TestLibrary(undo: true)
        tools = AgentTools(context: t.context, lookup: { BookLookup(services: []) }, http: FakeHTTPClient(data: Data(), status: 404))
    }

    private func tools(with services: [any BookLookupService], http: any HTTPClient = FakeHTTPClient(data: Data(), status: 404)) -> AgentTools {
        AgentTools(context: t.context, lookup: { BookLookup(services: services) }, http: http)
    }

    /// Calls a tool and gives the JSON in its text, or the error text.
    @discardableResult
    private func call(_ name: String, _ arguments: [(String, JSONValue?)] = [], on runner: AgentTools? = nil) async -> (value: JSONValue?, error: String?, change: AgentChange?) {
        let result = await (runner ?? tools).call(.fields([("name", .string(name)), ("arguments", .fields(arguments))]))
        let text = result.json["content"]?.array?.first?["text"]?.string ?? ""
        if result.json["isError"]?.bool == true { return (nil, text, result.change) }
        return ((try? JSONValue.decode(Data(text.utf8))) ?? .string(text), nil, result.change)
    }

    private func id(_ book: Book) -> JSONValue { .string(book.id.uuidString) }

    @Test func shopsAreReadSetAndRestored() async throws {
        let book = try t.add("Buddenbrooks", by: ["Thomas Mann"])
        let shop = JSONValue.fields([("name", .string("S")), ("address", .string("https://a.de/?q={search}"))])
        let unusable = JSONValue.fields([("name", .string("T")), ("address", .string("https://a.de/"))])
        let set = await call("set_shops", [("shops", .array([shop, unusable]))])
        #expect(set.value?["shops"]?.array?.count == 2)
        #expect(set.change != nil)

        let links = await call("get_book", [("book_id", id(book))]).value?["shop_links"]?.array
        #expect(links?.count == 1)
        #expect(links?.first?["url"]?.string == "https://a.de/?q=Buddenbrooks%20Thomas%20Mann")

        #expect(await call("set_shops").error != nil)
        #expect(t.library.shops().count == 2)
        _ = await call("set_shops", [("restore_defaults", .bool(true))])
        #expect(await call("list_shops").value?["shops"]?.array?.count == 4)
        #expect(t.library.shops() == Shop.defaults)
    }

    @Test func theNoteIsReadAndSet() async throws {
        let book = try t.add("Buddenbrooks")
        _ = await call("update_book", [("book_id", id(book)), ("note", .string("Anna recommended it."))])
        #expect(book.note == "Anna recommended it.")
        let read = await call("get_book", [("book_id", id(book))]).value
        #expect(read?["note"]?.string == "Anna recommended it.")
        _ = await call("update_book", [("book_id", id(book)), ("note", .string(""))])
        #expect(book.note == nil)
    }

    // MARK: Complete Books

    @Test func anAgentStartsReadsAndStopsARun() async throws {
        let collection = try t.library.createCollection(named: "Read in 2026")
        try t.add("Notizbuch", collections: [collection.id])
        let service = FakeLookupService(.dnb, records: [])
        let runner = CompletionRunner(
            context: t.context, lookup: { BookLookup(services: [service]) }, store: MemoryCompletionStore(),
            sleep: { _ in await Task.yield() }
        )
        let agent = AgentTools(context: t.context, lookup: { BookLookup(services: [service]) }, completion: runner)
        let started = await call("complete_books", [("list", .string(collection.id.uuidString)), ("parts", .array([.string("cover")]))], on: agent)
        #expect(started.value?["list"]?.string == "Read in 2026")
        #expect(started.change?.action == "Complete Books")
        let again = await call("complete_books", [("list", .string("all"))], on: agent)
        #expect(again.error == "Books are already being completed.")
        for _ in 0..<200 where runner.run?.isFinished != true { try await Task.sleep(for: .milliseconds(5)) }
        let read = await call("get_completion", on: agent).value
        #expect(read?["state"]?.string == "finished")
        #expect(read?["not_found"]?.array?.first?["title"]?.string == "Notizbuch")
        _ = await call("control_completion", [("action", .string("done"))], on: agent)
        #expect(runner.run == nil)
    }

    // MARK: Reading

    @Test func listsAndBooksFollowTheWindow() async throws {
        try t.add("Stoner", by: ["John Williams"], status: .reading, started: date(2026, 10, 28))
        try t.add("Buddenbrooks", by: ["Thomas Mann"], status: .reading, year: 1901, started: date(2026, 10, 3))
        try t.library.createCollection(named: "Owned")
        let lists = await call("list_lists").value
        #expect(lists?["library"]?.array?.first?["id"]?.string == "reading")
        #expect(lists?["library"]?.array?.first?["count"]?.int == 2)
        #expect(lists?["collections"]?.array?.first?["name"]?.string == "Owned")
        let reading = await call("list_books", [("list", .string("reading"))]).value
        // The default sort: Author, then Year.
        #expect(reading?["books"]?.array?.map { $0["title"]?.string } == ["Buddenbrooks", "Stoner"])
        let found = await call("list_books", [("query", .string("stoner"))]).value
        #expect(found?["count"]?.int == 1)
        #expect(await call("list_books", [("list", .string("nope"))]).error == AgentMessages().unknownList("nope"))
    }

    @Test func getBookHasEveryField() async throws {
        let book = try t.add("Der Zauberberg", by: ["Thomas Mann"], status: .read, year: 1924,
                             started: date(2025, 1, 2), finished: date(2025, 3, 4), rating: 4.5, notes: "Long")
        let value = try #require(await call("get_book", [("book_id", id(book))]).value)
        #expect(value["title"]?.string == "Der Zauberberg")
        #expect(value["authors"]?.array?.first?["sort_name"]?.string == "Mann, Thomas")
        #expect(value["status"]?.string == "finished")
        let reading = try #require(value["readings"]?.array?.first)
        #expect(reading["started"]?.string == "2025-01-02")
        #expect(reading["ended"]?.string == "2025-03-04")
        #expect(reading["stars"]?.number == 4.5)
        #expect(await call("get_book", [("book_id", .string("x"))]).error == AgentMessages().unknownBook("x"))
    }

    @Test func authorsAndTheirBooksOldestFirst() async throws {
        try t.add("Doktor Faustus", by: ["Thomas Mann"], year: 1947)
        try t.add("Buddenbrooks", by: ["Thomas Mann"], year: 1901)
        let authors = try #require(await call("list_authors", [("query", .string("mann"))]).value)
        let mann = try #require(authors["authors"]?.array?.first)
        #expect(mann["books"]?.int == 2)
        let authorID = try #require(mann["id"])
        let books = await call("list_author_books", [("author_id", authorID)]).value
        #expect(books?["books"]?.array?.map { $0["title"]?.string } == ["Buddenbrooks", "Doktor Faustus"])
    }

    // MARK: Books

    @Test func addBookIsAnAgentsAndNotOnTheUndoStack() async throws {
        let result = await call("add_book", [
            ("title", .string("Stoner")), ("authors", .array([.string("John Williams")])),
            ("year", .number(1965)), ("status", .string("finished")), ("finished", .string("2026-11-01")), ("stars", .number(5)),
        ])
        let value = try #require(result.value)
        #expect(result.change == AgentChange(action: "Add Book", subject: "Stoner"))
        let bookID = try #require(UUID(uuidString: value["id"]?.string ?? ""))
        let book = try #require(t.library.book(withID: bookID))
        #expect(book.origin == .assistant)
        #expect(book.status == .finished)
        #expect(book.currentReading?.stars == 5)
        #expect(t.undo?.canUndo == false)
    }

    @Test func aDuplicateISBNAddsNothingUntilAskedAgain() async throws {
        let existing = try t.add("Buddenbrooks", isbn: "978-3-596-29431-2")
        let first = await call("add_book", [("title", .string("Buddenbrooks")), ("isbn", .string("9783596294312"))])
        #expect(first.error == AgentMessages().duplicateISBN(label: "Buddenbrooks", id: existing.id))
        #expect(t.library.fetchBooks().count == 1)
        let second = await call("add_book", [
            ("title", .string("Buddenbrooks")), ("isbn", .string("9783596294312")), ("add_even_if_duplicate", .bool(true)),
        ])
        #expect(second.error == nil)
        #expect(t.library.fetchBooks().count == 2)
    }

    @Test func updateBookChangesOnlyTheGivenFields() async throws {
        let owned = try t.library.createCollection(named: "Owned")
        let book = try t.add("Stoner", by: ["John Williams"], status: .read, year: 1965, collections: [owned.id],
                             finished: date(2026, 1, 1), rating: 4)
        t.undo?.removeAllActions()
        let result = await call("update_book", [("book_id", id(book)), ("year", .number(1966)), ("subtitle", .string("A Novel"))])
        #expect(result.error == nil)
        #expect(book.year == 1966)
        #expect(book.subtitle == "A Novel")
        #expect(book.currentReading?.stars == 4)
        #expect(book.collections?.count == 1)
        _ = await call("update_book", [("book_id", id(book)), ("subtitle", .string(""))])
        #expect(book.subtitle == nil)
        #expect(await call("update_book", [("book_id", id(book)), ("title", .string(""))]).error == LibraryError.emptyTitle.errorDescription)
        #expect(await call("update_book", [("book_id", id(book)), ("year", .number(0))]).error == LibraryError.invalidYear.errorDescription)
        #expect(t.undo?.canUndo == false)
    }

    @Test func deleteBook() async throws {
        let book = try t.add("Stoner")
        let result = await call("delete_book", [("book_id", id(book))])
        #expect(result.value?["title"]?.string == "Stoner")
        #expect(t.library.fetchBooks().isEmpty)
    }

    // MARK: Readings

    @Test func readingsFollowTheButtons() async throws {
        let book = try t.add("Stoner")
        _ = await call("start_reading", [("book_id", id(book))])
        #expect(book.status == .reading)
        let finished = await call("finish_reading", [("book_id", id(book)), ("stars", .number(4.5))])
        #expect(finished.error == nil)
        #expect(book.status == .finished)
        #expect(book.currentReading?.stars == 4.5)
        #expect(await call("finish_reading", [("book_id", id(book))]).error == LibraryError.noOpenReading.errorDescription)
        _ = await call("read_again", [("book_id", id(book))])
        #expect(book.readings?.count == 2)
        let bad = await call("abandon_reading", [("book_id", id(book)), ("date", .string("20.11.2026"))])
        #expect(bad.error == AgentMessages().invalidDate("date"))
    }

    @Test func setStatusAndEditAReading() async throws {
        let book = try t.add("Stoner", status: nil)
        _ = await call("set_status", [("book_id", id(book)), ("status", .string("reading")), ("started", .string("2026-11-01"))])
        #expect(book.status == .reading)
        let reading = try #require(book.currentReading)
        _ = await call("update_reading", [("reading_id", .string(reading.id.uuidString)), ("notes", .string("Good"))])
        #expect(reading.notes == "Good")
        #expect(reading.startedAt == Calendar.current.startOfDay(for: date(2026, 11, 1)))
        _ = await call("set_status", [("book_id", id(book)), ("status", .string("none"))])
        #expect(book.status == nil)
    }

    // MARK: Collections, authors, lists

    @Test func collections() async throws {
        let book = try t.add("Stoner")
        let created = try #require(await call("create_collection", [("name", .string("Owned")), ("book_ids", .array([id(book)]))]).value)
        let collectionID = try #require(created["id"])
        #expect(created["count"]?.int == 1)
        #expect(await call("create_collection", [("name", .string("owned"))]).error == LibraryError.duplicateCollectionName.errorDescription)
        _ = await call("create_collection", [("name", .string("Lent out"))])
        _ = await call("move_collection", [("collection_id", collectionID), ("position", .number(1))])
        #expect(t.library.fetchCollections().map(\.name) == ["Lent out", "Owned"])
        _ = await call("remove_from_collection", [("collection_id", collectionID), ("book_ids", .array([id(book)]))])
        #expect(book.collections?.isEmpty == true)
        _ = await call("delete_collection", [("collection_id", collectionID)])
        #expect(t.library.fetchCollections().map(\.name) == ["Lent out"])
    }

    @Test func nestedCollections() async throws {
        let book = try t.add("Dead Souls")
        let top = try #require(await call("create_collection", [("name", .string("Classics"))]).value?["id"])
        let inner = try #require(await call("create_collection", [
            ("name", .string("Russian")), ("parent_id", top), ("book_ids", .array([id(book)])),
        ]).value)
        #expect(inner["path"]?.string == "Classics \u{203A} Russian")
        let innerID = try #require(inner["id"])
        let lists = await call("list_lists").value
        let rows = try #require(lists?["collections"]?.array)
        #expect(rows.map { $0["count"]?.int } == [1, 1])
        #expect(rows.last?["parent_id"] == top)
        let refused = await call("remove_from_collection", [("collection_id", top), ("book_ids", .array([id(book)]))])
        #expect(refused.error == AgentMessages().notInCollectionItself("Dead Souls", "Classics"))
        #expect(book.collections?.count == 1)
        #expect(await call("move_collection", [("collection_id", top), ("parent_id", innerID)]).error
            == LibraryError.collectionInsideItself.errorDescription)
        #expect(await call("move_collection", [("collection_id", innerID)]).error != nil)
        _ = await call("move_collection", [("collection_id", innerID), ("parent_id", .string(""))])
        #expect(t.library.collectionTree().roots.map(\.name) == ["Classics", "Russian"])
        _ = await call("move_collection", [("collection_id", innerID), ("parent_id", top)])
        let deleted = await call("delete_collection", [("collection_id", top)]).value
        #expect(deleted?["deleted_inside"]?.int == 1)
        #expect(t.library.fetchCollections().isEmpty)
        #expect(t.library.fetchBooks().count == 1)
        let again = try #require(await call("create_collection", [("name", .string("Gone")), ("book_ids", .array([id(book)]))]).value?["id"])
        #expect(await call("delete_collection", [("collection_id", again), ("books", .string("some"))]).error != nil)
        let taken = await call("delete_collection", [("collection_id", again), ("books", .string("only_here"))]).value
        #expect(taken?["deleted_books"]?.int == 1)
        #expect(t.library.fetchBooks().isEmpty)
    }

    @Test func sortNameSortAndOrder() async throws {
        let book = try t.add("Hundert Jahre Einsamkeit", by: ["Gabriel García Márquez"])
        let author = try #require(book.orderedAuthors.first)
        _ = await call("set_sort_name", [("author_id", .string(author.id.uuidString)), ("sort_name", .string("García Márquez, Gabriel"))])
        #expect(author.sortName == "García Márquez, Gabriel")
        let sorted = await call("set_sort", [("list", .string("all")), ("levels", .array([.fields([("field", .string("title")), ("direction", .string("desc"))])]))])
        #expect(sorted.error == nil)
        #expect(t.library.preferences(for: .all).sortLevels.raw == "title:desc")
        _ = await call("set_view_mode", [("list", .string("all")), ("mode", .string("grid"))])
        #expect(t.library.preferences(for: .all).viewMode == .grid)
        _ = await call("set_library_order", [("order", .array([.string("all"), .string("reading")]))])
        #expect(t.library.libraryListOrder().lists.prefix(2) == [.all, .reading])
        #expect(await call("set_sort", [("list", .string("authors")), ("levels", .array([]))]).error != nil)
    }

    // MARK: Lookup and covers

    @Test func lookupThenFillOnlyEmptyFields() async throws {
        let record = makeRecord("Buddenbrooks", year: 1901, isbn: ["9783596294312"], id: "dnb:1")
        let runner = tools(with: [FakeLookupService(.dnb, records: [record], covers: [.large: try makePNG()])])
        let book = try t.add("Buddenbrooks", by: ["Thomas Mann"], year: 1900)
        let found = try #require(await call("look_up_book", [("isbn", .string("978-3-596-29431-2"))], on: runner).value)
        #expect(found["editions"]?.array?.first?["record_id"]?.string == "dnb:1")
        let filled = try #require(await call("fill_from_lookup", [("record_id", .string("dnb:1")), ("book_id", id(book))], on: runner).value)
        #expect(book.year == 1900)
        #expect(filled["different"]?["year"]?.string == "1901")
        #expect(filled["filled"]?.array?.contains(.string("isbn")) == true)
        #expect(book.isbn13 == "9783596294312")
        #expect(book.coverImage != nil)
    }

    @Test func fillWithoutABookAddsOne() async throws {
        let record = makeRecord("Stoner", by: ["John Williams"], year: 1965, isbn: ["9780940322479"], id: "dnb:2")
        let runner = tools(with: [FakeLookupService(.dnb, records: [record])])
        _ = await call("look_up_book", [("title", .string("Stoner")), ("authors", .array([.string("John Williams")]))], on: runner)
        let added = await call("fill_from_lookup", [("record_id", .string("dnb:2"))], on: runner)
        #expect(added.error == nil)
        let book = try #require(t.library.fetchBooks().first)
        #expect(book.origin == .assistant)
        #expect(book.originNote == "dnb:2")
        #expect(book.status == .wantToRead)
        #expect(await call("fill_from_lookup", [("record_id", .string("dnb:9"))], on: runner).error == AgentMessages().unknownRecord("dnb:9"))
    }

    @Test func noSourceOnSaysSo() async throws {
        #expect(await call("look_up_book", [("isbn", .string("9783596294312"))]).error == AgentMessages().noSourceOn)
    }

    @Test func aWordSearchGivesEditionsToFillFrom() async throws {
        let service = FakeLookupService(.dnb, records: [
            LookupRecord(id: "dnb:7", source: .dnb, title: "Stoner", year: 2013),
        ])
        let runner = tools(with: [service])
        let found = try #require(await call("look_up_book", [("query", .string("stoner williams"))], on: runner).value)
        #expect(found["editions"]?.array?.first?["record_id"]?.string == "dnb:7")
        let added = await call("fill_from_lookup", [("record_id", .string("dnb:7"))], on: runner)
        #expect(added.error == nil)
        #expect(t.library.fetchBooks().first?.title == "Stoner")
    }

    @Test func coversFromDataAndFromTheWeb() async throws {
        let book = try t.add("Stoner")
        let png = try makePNG()
        let result = await call("set_cover", [("book_id", id(book)), ("image_base64", .string(png.base64EncodedString()))])
        #expect(result.error == nil)
        #expect(book.coverImage != nil)
        let image = await tools.call(.fields([("name", .string("get_cover")), ("arguments", .fields([("book_id", id(book))]))]))
        #expect(image.json["content"]?.array?.first?["mimeType"]?.string == "image/jpeg")
        _ = await call("remove_cover", [("book_id", id(book))])
        #expect(book.coverImage == nil)
        let web = tools(with: [], http: FakeHTTPClient(data: png))
        #expect(await call("set_cover", [("book_id", id(book)), ("url", .string("https://example.org/c.png"))], on: web).error == nil)
        #expect(book.coverImage != nil)
        #expect(await call("set_cover", [("book_id", id(book)), ("image_base64", .string("AAAA"))]).error == AgentMessages().notAnImage)
    }

    @Test func unknownToolsAreErrors() async {
        #expect(await call("format_disk").error == AgentMessages().unknownTool("format_disk"))
    }

    @Test func everyCatalogToolIsHandled() async {
        for name in AgentToolCatalog().names {
            let error = await call(name).error
            #expect(error != AgentMessages().unknownTool(name), "\(name)")
        }
    }

    private func makePNG() throws -> Data {
        let context = try #require(CGContext(
            data: nil, width: 40, height: 60, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.setFillColor(CGColor(red: 0.2, green: 0.4, blue: 0.6, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 40, height: 60))
        let image = try #require(context.makeImage())
        let data = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        #expect(CGImageDestinationFinalize(destination))
        return data as Data
    }
}
