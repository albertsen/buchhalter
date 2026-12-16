import Foundation
import SwiftData

/// What an agent's call changed, for "Last change" in Settings → MCP Server.
public struct AgentChange: Sendable, Equatable {
    /// The tool's title, as the window names the action ("Add Book").
    public var action: String
    /// The book's title or the collection's or author's name.
    public var subject: String?
}

/// A `tools/call` result and what it changed.
public struct AgentCallResult: Sendable {
    public var json: JSONValue
    public var change: AgentChange?
}

/// Runs the tools of `AgentToolCatalog` on the library, with the window's
/// rules and messages. One instance per agent connection: it keeps the
/// editions the agent's last lookups found, so `fill_from_lookup` can use them.
///
/// It works through `Library` without an undo manager, so an agent's change
/// is saved at once and never lands on the window's undo stack. Book lookups
/// await off the main actor; a book is fetched again by id afterwards, because
/// the user or another agent may have deleted it meanwhile.
@MainActor
public final class AgentTools {
    private let library: Library
    private let lookup: @MainActor () -> BookLookup
    /// The app's Complete Books runner; nil where there is none (tests, the helper).
    private let completion: CompletionRunner?
    private let suggestsGoogleBooks: @MainActor () -> Bool
    private let http: any HTTPClient
    private let locale: Locale
    private let messages: AgentMessages
    private let lookupMessages: LookupMessages
    private let encoding: AgentEncoding
    private let catalog: AgentToolCatalog

    /// Editions found by `look_up_book`, newest last, at most `maximumRecords`.
    private var records: [String: LookupRecord] = [:]
    private var recordOrder: [String] = []
    static let maximumRecords = 200

    public init(
        context: ModelContext,
        lookup: @escaping @MainActor () -> BookLookup,
        suggestsGoogleBooks: @escaping @MainActor () -> Bool = { false },
        completion: CompletionRunner? = nil,
        http: any HTTPClient = URLSessionHTTPClient(),
        locale: Locale = .current
    ) {
        library = Library(context: context, undoManager: nil)
        self.lookup = lookup
        self.completion = completion
        self.suggestsGoogleBooks = suggestsGoogleBooks
        self.http = http
        self.locale = locale
        messages = AgentMessages(locale: locale)
        lookupMessages = LookupMessages(locale: locale)
        encoding = AgentEncoding(locale: locale)
        catalog = AgentToolCatalog(locale: locale)
    }

    /// `params` is the `tools/call` request's: `name` and `arguments`.
    public func call(_ params: JSONValue?) async -> AgentCallResult {
        let name = params?["name"]?.string ?? ""
        let arguments = Arguments(params?["arguments"] ?? .object([:]), encoding: encoding, messages: messages)
        guard let tool = catalog.tools.first(where: { $0.name == name }) else {
            return AgentCallResult(json: MCPSession.errorResult(messages.unknownTool(name)), change: nil)
        }
        do {
            let outcome = try await run(name, arguments)
            let change = outcome.changed ? AgentChange(action: tool.title, subject: outcome.subject) : nil
            return AgentCallResult(json: outcome.json, change: change)
        } catch let failure as Failure {
            return AgentCallResult(json: MCPSession.errorResult(failure.message), change: nil)
        } catch let error as LibraryError {
            return AgentCallResult(json: MCPSession.errorResult(error.errorDescription ?? ""), change: nil)
        } catch let error as LookupError {
            return AgentCallResult(json: MCPSession.errorResult(lookupText(error)), change: nil)
        } catch {
            return AgentCallResult(json: MCPSession.errorResult(error.localizedDescription), change: nil)
        }
    }

    // MARK: Dispatch

    struct Failure: Error {
        var message: String
    }

    /// A tool's answer: the JSON for the agent, and whether it changed the library.
    struct Outcome {
        var json: JSONValue
        var changed: Bool
        var subject: String? = nil

        static func read(_ value: JSONValue) -> Outcome {
            Outcome(json: textResult(value), changed: false, subject: nil)
        }

        static func changed(_ value: JSONValue, subject: String?) -> Outcome {
            Outcome(json: textResult(value), changed: true, subject: subject)
        }

        /// An answer that is not an error but changed nothing, such as "No cover found".
        static func message(_ text: String) -> Outcome {
            Outcome(json: .fields([("content", .array([.fields([("type", .string("text")), ("text", .string(text))])]))]), changed: false)
        }

        static func textResult(_ value: JSONValue) -> JSONValue {
            .fields([("content", .array([.fields([("type", .string("text")), ("text", .string(value.encodedString()))])]))])
        }
    }

    private func run(_ name: String, _ arguments: Arguments) async throws -> Outcome {
        switch name {
        case "list_lists": return listLists()
        case "list_books": return try listBooks(arguments)
        case "get_book": return .read(encoding.full(try book(arguments), links: library.links()))
        case "get_cover": return try cover(arguments)
        case "list_authors": return listAuthors(arguments)
        case "list_author_books": return try listAuthorBooks(arguments)
        case "add_book": return try addBook(arguments)
        case "update_book": return try updateBook(arguments)
        case "delete_book": return try deleteBook(arguments)
        case "start_reading": return try startReading(arguments)
        case "finish_reading": return try finishReading(arguments)
        case "abandon_reading": return try abandonReading(arguments)
        case "read_again": return try readAgain(arguments)
        case "set_status": return try setStatus(arguments)
        case "update_reading": return try updateReading(arguments)
        case "delete_reading": return try deleteReading(arguments)
        case "create_collection": return try createCollection(arguments)
        case "rename_collection": return try renameCollection(arguments)
        case "delete_collection": return try deleteCollection(arguments)
        case "move_collection": return try moveCollection(arguments)
        case "add_to_collection": return try changeMembership(arguments, adding: true)
        case "remove_from_collection": return try changeMembership(arguments, adding: false)
        case "set_sort_name": return try setSortName(arguments)
        case "set_sort": return try setSort(arguments)
        case "reset_sort": return try resetSort(arguments)
        case "set_view_mode": return try setViewMode(arguments)
        case "set_library_order": return try setLibraryOrder(arguments)
        case "list_links": return .read(encoding.links(library.links()))
        case "set_links": return try setLinks(arguments)
        case "look_up_book": return try await lookUpBook(arguments)
        case "fill_from_lookup": return try await fillFromLookup(arguments)
        case "find_cover": return try await findCover(arguments)
        case "find_synopsis": return try await findSynopsis(arguments)
        case "set_cover": return try await setCover(arguments)
        case "remove_cover": return try removeCover(arguments)
        case "complete_books": return try completeBooks(arguments)
        case "get_completion": return try getCompletion()
        case "control_completion": return try controlCompletion(arguments)
        default: throw Failure(message: messages.unknownTool(name))
        }
    }

    // MARK: Reading the library

    private func listLists() -> Outcome {
        .read(listsJSON())
    }

    private func listsJSON() -> JSONValue {
        let books = library.fetchBooks()
        let collections = library.fetchCollections()
        let counts = LibraryLists.counts(books: books, collections: collections)
        let rows: [JSONValue] = library.libraryListOrder().lists.map { list in
            .fields([
                ("id", .string(list.rawValue)), ("name", .string(listName(list) ?? list.rawValue)),
                ("count", .integer(counts[list] ?? 0)),
            ])
        }
        let tree = CollectionTree(collections)
        let collectionRows: [JSONValue] = tree.flattened.map { collection in
            .fields([
                ("id", .string(collection.id.uuidString)), ("name", .string(collection.name)),
                ("parent_id", .text(tree.parent(of: collection)?.id.uuidString)), ("path", .string(tree.pathName(of: collection))),
                ("note", .text(collection.note)), ("count", .integer(counts[.collection(collection.id)] ?? 0)),
            ])
        }
        return .fields([("library", .array(rows)), ("collections", .array(collectionRows))])
    }

    private func listBooks(_ arguments: Arguments) throws -> Outcome {
        let list = try arguments.string("list").map(bookList) ?? .all
        let inList = LibraryLists.books(in: list, from: library.fetchBooks())
        let query = try arguments.string("query") ?? ""
        let sorted = BookSorter.sorted(BookSearch.filter(inList, query: query), by: library.preferences(for: list).sortLevels)
        return .read(.fields([
            ("list", .string(list.rawValue)), ("count", .integer(sorted.count)),
            ("books", .array(sorted.map { encoding.summary($0) })),
        ]))
    }

    private func cover(_ arguments: Arguments) throws -> Outcome {
        let book = try book(arguments)
        guard let data = book.coverImage else { return .message(messages.noCover) }
        return Outcome(json: .fields([("content", .array([.fields([
            ("type", .string("image")), ("data", .string(data.base64EncodedString())), ("mimeType", .string("image/jpeg")),
        ])]))]), changed: false)
    }

    private func listAuthors(_ arguments: Arguments) -> Outcome {
        let entries = AuthorIndex.filter(AuthorIndex.authors(in: library.fetchBooks()), query: (try? arguments.string("query")) ?? "")
        return .read(.fields([("count", .integer(entries.count)), ("authors", .array(entries.map(encoding.authorEntry)))]))
    }

    private func listAuthorBooks(_ arguments: Arguments) throws -> Outcome {
        let author = try self.author(arguments)
        let books = AuthorIndex.books(by: author.id, in: library.fetchBooks())
        return .read(.fields([
            ("author", encoding.author(author)), ("count", .integer(books.count)),
            ("books", .array(books.map { encoding.summary($0, excludingAuthor: author.id) })),
        ]))
    }

    // MARK: Books

    private func addBook(_ arguments: Arguments) throws -> Outcome {
        var draft = BookDraft()
        try applyBookFields(arguments, to: &draft)
        try applyStatus(arguments, to: &draft, defaultStatus: .wantToRead)
        draft.collectionIDs = try collections(arguments, "collection_ids").map(\.id)
        try checkNumbers(draft)
        try checkDuplicate(draft, arguments)
        let book = try library.addBook(draft, origin: .assistant)
        return .changed(encoding.full(book), subject: book.title)
    }

    private func updateBook(_ arguments: Arguments) throws -> Outcome {
        let book = try book(arguments)
        var draft = BookDraft(book: book)
        try applyBookFields(arguments, to: &draft)
        try checkNumbers(draft)
        let edited = draft
        try library.updateDetails(of: book) { $0 = edited }
        return .changed(encoding.full(book), subject: book.title)
    }

    private func deleteBook(_ arguments: Arguments) throws -> Outcome {
        let book = try book(arguments)
        let title = book.title
        let id = book.id
        try library.deleteBook(book)
        return .changed(.fields([("deleted", .string(id.uuidString)), ("title", .string(title))]), subject: title)
    }

    /// The fields of add_book and update_book that are given. An empty text
    /// or null clears a field; a field left out stays.
    private func applyBookFields(_ arguments: Arguments, to draft: inout BookDraft) throws {
        if let title = try arguments.optionalString("title") { draft.title = title ?? "" }
        if let subtitle = try arguments.optionalString("subtitle") { draft.subtitle = subtitle ?? "" }
        if let names = try arguments.optionalStrings("authors") {
            draft.authors = (names ?? []).map { library.suggestedAuthor(for: $0) }.filter { !$0.name.isEmpty }
        }
        if let year = try arguments.optionalInt("year") { draft.yearText = year.map(String.init) ?? "" }
        if let pages = try arguments.optionalInt("pages") { draft.pagesText = pages.map(String.init) ?? "" }
        if let language = try arguments.optionalString("language") { draft.language = try languageCode(language, "language") }
        if let original = try arguments.optionalString("original_language") {
            draft.originalLanguage = try languageCode(original, "original_language")
        }
        if let publisher = try arguments.optionalString("publisher") { draft.publisher = publisher ?? "" }
        if let isbn = try arguments.optionalString("isbn") { draft.isbnText = ISBN.formatted(isbn ?? "") }
        if let note = try arguments.optionalString("note") { draft.note = note ?? "" }
        if let synopsis = try arguments.optionalString("synopsis") {
            draft.synopsis = synopsis ?? ""
            // A text the agent writes is nobody's source, like a typed one.
            draft.synopsisSource = nil
        }
        if let added = try arguments.optionalDay("added") { draft.addedAt = added ?? .now }
    }

    private func languageCode(_ value: String?, _ name: String) throws -> String? {
        guard let code = value?.trimmingCharacters(in: .whitespaces).lowercased(), !code.isEmpty else { return nil }
        guard LanguageOptions.isOffered(code, locale: locale) else { throw Failure(message: messages.invalid(name)) }
        return code
    }

    private func checkNumbers(_ draft: BookDraft) throws {
        if draft.issues.contains(.invalidYear) { throw LibraryError.invalidYear }
        if draft.issues.contains(.invalidPages) { throw LibraryError.invalidPages }
    }

    /// A book with the ISBN already there is added only on a second, explicit request.
    private func checkDuplicate(_ draft: BookDraft, _ arguments: Arguments) throws {
        guard try arguments.bool("add_even_if_duplicate") != true,
              case .valid(let isbn) = ISBN.parse(draft.isbnText),
              let match = DuplicateIndex(books: library.fetchBooks()).match(isbn13: isbn.isbn13) else { return }
        throw Failure(message: messages.duplicateISBN(label: match.label, id: match.bookID))
    }

    // MARK: Readings

    private func startReading(_ arguments: Arguments) throws -> Outcome {
        let book = try book(arguments)
        try library.startReading(book)
        return .changed(encoding.full(book), subject: book.title)
    }

    private func finishReading(_ arguments: Arguments) throws -> Outcome {
        let book = try book(arguments)
        let day = try arguments.day("finished") ?? Calendar.current.startOfDay(for: .now)
        try library.finishReading(book, on: day, rating: try arguments.number("stars"), notes: try arguments.string("notes"))
        return .changed(encoding.full(book), subject: book.title)
    }

    private func abandonReading(_ arguments: Arguments) throws -> Outcome {
        let book = try book(arguments)
        try library.abandonReading(book, on: try arguments.day("date"), notes: try arguments.string("notes"))
        return .changed(encoding.full(book), subject: book.title)
    }

    private func readAgain(_ arguments: Arguments) throws -> Outcome {
        let book = try book(arguments)
        try library.readAgain(book)
        return .changed(encoding.full(book), subject: book.title)
    }

    /// The editor's status control: the same rules as Edit Book, for the status alone.
    private func setStatus(_ arguments: Arguments) throws -> Outcome {
        let book = try book(arguments)
        guard try arguments.string("status") != nil else { throw Failure(message: messages.missing("status")) }
        var draft = BookDraft(book: book)
        try applyStatus(arguments, to: &draft, defaultStatus: nil)
        try library.updateBook(book, with: draft)
        return .changed(encoding.full(book), subject: book.title)
    }

    /// status, started, finished, stars and notes as the editor's fields.
    private func applyStatus(_ arguments: Arguments, to draft: inout BookDraft, defaultStatus: DraftStatus?) throws {
        if let value = try arguments.string("status") {
            switch value {
            case "want_to_read": draft.status = .wantToRead
            case "reading": draft.status = .reading
            case "finished": draft.status = .read
            case "none": draft.status = nil
            default: throw Failure(message: messages.invalid("status"))
            }
        } else if let defaultStatus {
            draft.status = defaultStatus
        }
        if let started = try arguments.day("started") { draft.startedAt = started }
        if let finished = try arguments.day("finished") { draft.finishedAt = finished }
        if draft.status == .read, draft.finishedAt == nil { draft.finishedAt = Calendar.current.startOfDay(for: .now) }
        if let stars = try arguments.number("stars") { draft.rating = stars }
        if let notes = try arguments.string("notes") { draft.notes = notes }
    }

    private func updateReading(_ arguments: Arguments) throws -> Outcome {
        let reading = try self.reading(arguments)
        let started = try arguments.optionalDay("started") ?? reading.startedAt
        let ended = try arguments.optionalDay("ended") ?? reading.endedAt
        let stars = try arguments.optionalNumber("stars") ?? reading.stars
        let notes = try arguments.optionalString("notes") ?? reading.notes
        try library.updateReading(reading, startedAt: started, endedAt: ended, rating: stars, notes: notes)
        let book = reading.book
        return .changed(book.map { encoding.full($0) } ?? encoding.reading(reading), subject: book?.title)
    }

    private func deleteReading(_ arguments: Arguments) throws -> Outcome {
        let reading = try self.reading(arguments)
        let book = reading.book
        try library.deleteReading(reading)
        return .changed(book.map { encoding.full($0) } ?? .object([:]), subject: book?.title)
    }

    // MARK: Collections

    private func createCollection(_ arguments: Arguments) throws -> Outcome {
        guard let name = try arguments.string("name") else { throw Failure(message: messages.missing("name")) }
        let books = try self.books(arguments, "book_ids")
        let parent = try parentCollection(arguments)
        let collection = try library.createCollection(named: name, in: parent ?? nil)
        for book in books { try library.add(book, to: collection) }
        return .changed(collectionResult(collection), subject: collection.name)
    }

    private func renameCollection(_ arguments: Arguments) throws -> Outcome {
        let collection = try self.collection(arguments)
        guard let name = try arguments.string("name") else { throw Failure(message: messages.missing("name")) }
        try library.renameCollection(collection, to: name)
        return .changed(collectionResult(collection), subject: collection.name)
    }

    private func deleteCollection(_ arguments: Arguments) throws -> Outcome {
        let collection = try self.collection(arguments)
        let name = collection.name
        let id = collection.id
        let inside = library.collectionTree().descendants(of: collection).count
        let value = try arguments.string("books") ?? CollectionBooks.keep.rawValue
        guard let choice = CollectionBooks(rawValue: value) else { throw Failure(message: messages.invalid("books")) }
        let held = library.booksInCollection(collection)
        let deletedBooks = switch choice {
        case .keep: 0
        case .deleteOnlyHere: held.onlyHere.count
        case .deleteAll: held.all.count
        }
        try library.deleteCollection(collection, books: choice)
        return .changed(.fields([
            ("deleted", .string(id.uuidString)), ("name", .string(name)), ("deleted_inside", .integer(inside)), ("deleted_books", .integer(deletedBooks)),
        ]), subject: name)
    }

    private func moveCollection(_ arguments: Arguments) throws -> Outcome {
        let collection = try self.collection(arguments)
        let position = try arguments.int("position")
        let parent = try parentCollection(arguments)
        guard parent != nil || position != nil else { throw Failure(message: messages.missing("parent_id")) }
        let target = parent ?? library.collectionTree().parent(of: collection)
        try library.moveCollection(collection, into: target, at: position)
        return .changed(listsJSON(), subject: collection.name)
    }

    /// Absent: nil. Empty: the top level. Otherwise the collection with the id.
    private func parentCollection(_ arguments: Arguments) throws -> Collection?? {
        guard let value = try arguments.optionalString("parent_id") else { return nil }
        guard let id = value else { return .some(nil) }
        return .some(try collection(id: id))
    }

    private func changeMembership(_ arguments: Arguments, adding: Bool) throws -> Outcome {
        let collection = try self.collection(arguments)
        let books = try self.books(arguments, "book_ids")
        guard !books.isEmpty else { throw Failure(message: messages.missing("book_ids")) }
        // Checked before anything changes, so a refusal takes no book out.
        if !adding {
            for book in books where !(book.collections ?? []).contains(where: { $0 === collection })
                && LibraryLists.contains(book, in: .collection(collection.id)) {
                throw Failure(message: messages.notInCollectionItself(book.title, collection.name))
            }
        }
        for book in books {
            if adding { try library.add(book, to: collection) } else { try library.remove(book, from: collection) }
        }
        return .changed(collectionResult(collection), subject: collection.name)
    }

    private func collectionResult(_ collection: Collection) -> JSONValue {
        let books = LibraryLists.books(in: .collection(collection.id), from: library.fetchBooks())
        let tree = library.collectionTree()
        return .fields([
            ("id", .string(collection.id.uuidString)), ("name", .string(collection.name)),
            ("parent_id", .text(tree.parent(of: collection)?.id.uuidString)), ("path", .string(tree.pathName(of: collection))),
            ("count", .integer(books.count)),
        ])
    }

    // MARK: Authors and lists

    private func setSortName(_ arguments: Arguments) throws -> Outcome {
        let author = try self.author(arguments)
        guard let sortName = try arguments.string("sort_name") else { throw Failure(message: messages.missing("sort_name")) }
        try library.setSortName(sortName, for: author)
        return .changed(encoding.author(author), subject: author.name)
    }

    private func setSort(_ arguments: Arguments) throws -> Outcome {
        let list = try sortableList(arguments)
        guard let items = try arguments.array("levels"), !items.isEmpty else { throw Failure(message: messages.missing("levels")) }
        let levels = try items.map { item -> SortLevel in
            guard let field = item["field"]?.string.flatMap(SortField.init(rawValue:)) else {
                throw Failure(message: messages.invalid("levels"))
            }
            let raw = item["direction"]?.string ?? "asc"
            guard let direction = SortDirection(rawValue: raw) else { throw Failure(message: messages.invalid("levels")) }
            return SortLevel(field: field, direction: direction)
        }
        try library.setSortLevels(SortLevels(levels: levels), for: list)
        return .changed(sortResult(list), subject: listName(list))
    }

    private func resetSort(_ arguments: Arguments) throws -> Outcome {
        let list = try sortableList(arguments)
        try library.resetSort(for: list)
        return .changed(sortResult(list), subject: listName(list))
    }

    private func setViewMode(_ arguments: Arguments) throws -> Outcome {
        let list = try sortableList(arguments)
        guard let mode = try arguments.string("mode").flatMap(ViewMode.init(rawValue:)) else {
            throw Failure(message: messages.invalid("mode"))
        }
        try library.setViewMode(mode, for: list)
        return .changed(sortResult(list), subject: listName(list))
    }

    private func setLibraryOrder(_ arguments: Arguments) throws -> Outcome {
        guard let values = try arguments.strings("order") else { throw Failure(message: messages.missing("order")) }
        let lists = try values.map { value -> LibraryListID in
            guard let list = LibraryListID(rawValue: value), LibraryListOrder.builtIns.contains(list) else {
                throw Failure(message: messages.invalid("order"))
            }
            return list
        }
        try library.setLibraryListOrder(LibraryListOrder(raw: lists.map(\.rawValue).joined(separator: ",")))
        return .changed(listsJSON(), subject: nil)
    }

    private func setLinks(_ arguments: Arguments) throws -> Outcome {
        let items = try arguments.array("links")
        if try arguments.bool("restore_defaults") == true {
            guard items == nil else { throw Failure(message: messages.invalid("restore_defaults")) }
            try library.restoreDefaultLinks()
        } else {
            guard let items else { throw Failure(message: messages.missing("links")) }
            // A link that keeps its name keeps its id, so its row in Settings stays the same.
            var current = library.links()
            let links = try items.map { item -> BookLink in
                guard let name = item["name"]?.string, let address = item["address"]?.string else {
                    throw Failure(message: messages.invalid("links"))
                }
                guard let index = current.firstIndex(where: { $0.name == name }) else { return BookLink(name: name, address: address) }
                return BookLink(id: current.remove(at: index).id, name: name, address: address)
            }
            try library.setLinks(links)
        }
        return .changed(encoding.links(library.links()), subject: nil)
    }

    private func sortResult(_ list: LibraryListID) -> JSONValue {
        let preferences = library.preferences(for: list)
        return .fields([
            ("list", .string(list.rawValue)),
            ("levels", .array(preferences.sortLevels.levels.map {
                .fields([("field", .string($0.field.rawValue)), ("direction", .string($0.direction.rawValue))])
            })),
            ("mode", .string(preferences.viewMode.rawValue)),
        ])
    }

    private func listName(_ list: LibraryListID) -> String? {
        if case .collection(let id) = list { return library.collection(withID: id)?.name }
        guard var name = list.builtInName else { return nil }
        name.locale = locale
        return String(localized: name)
    }

    // MARK: Lookup

    private func lookUpBook(_ arguments: Arguments) async throws -> Outcome {
        let lookup = try activeLookup()
        if let text = try arguments.string("query"), let query = LookupQuery.search(text) {
            return try await searchBooks(query, lookup: lookup)
        }
        var draft = BookDraft()
        draft.isbnText = try arguments.string("isbn") ?? ""
        switch ISBN.parse(draft.isbnText) {
        case .empty, .valid: break
        case .incomplete, .invalid: throw LibraryError.invalidISBN
        }
        draft.title = try arguments.string("title") ?? ""
        draft.authors = (try arguments.strings("authors") ?? []).map { AuthorDraft(name: $0, sortName: AuthorName.guessSortName($0)) }
        guard let query = LookupQuery(draft: draft) else { throw Failure(message: messages.noQuery) }
        let outcome = try await lookup.run(query, preferredLanguage: nil, onEvent: { _ in })
        let found: [LookupRecord]
        let total: Int
        switch outcome {
        case .none: return .message(lookupMessages.noMatch(query))
        case .single(let record): found = [record]; total = 1
        case .several(let list): found = list.records; total = list.totalCount
        }
        for record in found { remember(record) }
        return .read(.fields([
            ("source", .string(found[0].source.displayName)), ("total", .integer(total)),
            ("editions", .array(found.map(encoding.record))),
        ]))
    }

    /// `look_up_book` with `query`: what the window's book search does.
    private func searchBooks(_ query: LookupQuery, lookup: BookLookup) async throws -> Outcome {
        let results = try await lookup.search(query)
        guard !results.records.isEmpty else { return .message(lookupMessages.noMatch(query)) }
        for record in results.records { remember(record) }
        return .read(.fields([
            ("total", .integer(results.records.count)),
            ("unreachable", .array(results.failed.map { .string($0.displayName) })),
            ("editions", .array(results.records.map(encoding.record))),
        ]))
    }

    private func fillFromLookup(_ arguments: Arguments) async throws -> Outcome {
        guard let recordID = try arguments.string("record_id") else { throw Failure(message: messages.missing("record_id")) }
        guard let record = records[recordID] else { throw Failure(message: messages.unknownRecord(recordID)) }
        let lookup = try activeLookup()
        let bookID = try arguments.string("book_id")
        let existing = try bookID.map { try book(id: $0) }
        if existing == nil {
            // Checked before the downloads, so a duplicate costs no network.
            var probe = BookDraft()
            probe.isbnText = record.isbnDisplay ?? record.isbn13s.first ?? ""
            try checkDuplicate(probe, arguments)
        }
        let before = existing.map { BookDraft(book: $0) } ?? BookDraft()
        let preview = LookupResult.merge(record, authors: library.lookupAuthors(record.authors), cover: nil, into: before, locale: locale)
        let queries = LookupQuery.coverQueries(for: preview.draft)
        let language = record.language ?? before.language
        let needsCover = before.coverData == nil
        let needsSynopsis = before.synopsis.isEmpty
        async let coverData: Data? = needsCover ? await lookup.cover(for: record) : nil
        async let synopsis: Synopsis? = needsSynopsis
            ? ((try? await lookup.findSynopsis(queries, first: record, bookLanguage: language)) ?? nil) : nil
        let (cover, text) = await (coverData, synopsis)

        let authors = library.lookupAuthors(record.authors)
        if let bookID {
            let book = try book(id: bookID)
            let merged = LookupResult.merge(record, authors: authors, cover: cover, synopsis: text, into: BookDraft(book: book), locale: locale)
            if !merged.result.filled.isEmpty { try library.updateBook(book, with: merged.draft) }
            let formatting = BookFormatting(locale: locale)
            var different: [String: JSONValue] = [:]
            for field in merged.result.offered where field != .cover {
                different[AgentEncoding.fieldName(field)] = .string(merged.result.offerValue(field, formatting: formatting))
            }
            let filled = LookupField.allCases.filter { merged.result.filled.contains($0) }.map { JSONValue.string(AgentEncoding.fieldName($0)) }
            return Outcome(
                json: Outcome.textResult(.fields([("book", encoding.full(book)), ("filled", .array(filled)), ("different", .object(different))])),
                changed: !filled.isEmpty, subject: book.title
            )
        }
        var draft = BookDraft()
        try applyStatus(arguments, to: &draft, defaultStatus: .wantToRead)
        draft.collectionIDs = try collections(arguments, "collection_ids").map(\.id)
        let merged = LookupResult.merge(record, authors: authors, cover: cover, synopsis: text, into: draft, locale: locale)
        try checkDuplicate(merged.draft, arguments)
        let book = try library.addBook(merged.draft, origin: .assistant, originNote: record.id)
        return .changed(encoding.full(book), subject: book.title)
    }

    private func findCover(_ arguments: Arguments) async throws -> Outcome {
        let book = try book(arguments)
        guard book.coverImage == nil else { throw Failure(message: messages.hasCover) }
        let queries = LookupQuery.coverQueries(for: BookDraft(book: book))
        guard !queries.isEmpty else { throw Failure(message: messages.nothingToSearchBy) }
        let lookup = try activeLookup()
        let id = book.id
        let data = try await lookup.findCover(queries, preferredLanguage: book.language)
        let current = try self.book(id: id.uuidString)
        guard let data else { return .message(lookupMessages.noCoverMessage(suggestingGoogleBooks: suggestsGoogleBooks())) }
        // A cover set meanwhile, by the user or another agent, wins.
        guard current.coverImage == nil else { return .read(encoding.full(current)) }
        try library.setCover(data, for: current)
        return .changed(encoding.full(current), subject: current.title)
    }

    private func findSynopsis(_ arguments: Arguments) async throws -> Outcome {
        let book = try book(arguments)
        guard book.synopsis == nil else { throw Failure(message: messages.hasSynopsis) }
        let queries = LookupQuery.coverQueries(for: BookDraft(book: book))
        guard !queries.isEmpty else { throw Failure(message: messages.nothingToSearchBy) }
        let lookup = try activeLookup()
        let id = book.id
        let found = try await lookup.findSynopsis(queries, bookLanguage: book.language)
        let current = try self.book(id: id.uuidString)
        guard let found else { return .message(lookupMessages.noSynopsisMessage(suggestingGoogleBooks: suggestsGoogleBooks())) }
        guard current.synopsis == nil else { return .read(encoding.full(current)) }
        try library.setSynopsis(found.text, source: found.source, for: current)
        return .changed(encoding.full(current), subject: current.title)
    }

    private func setCover(_ arguments: Arguments) async throws -> Outcome {
        let book = try book(arguments)
        let id = book.id
        let raw: Data
        if let base64 = try arguments.string("image_base64") {
            guard let data = Data(base64Encoded: base64, options: .ignoreUnknownCharacters) else {
                throw Failure(message: messages.invalid("image_base64"))
            }
            raw = data
        } else if let address = try arguments.string("url") {
            guard let url = URL(string: address), ["http", "https"].contains(url.scheme?.lowercased() ?? "") else {
                throw Failure(message: messages.invalid("url"))
            }
            guard let (data, status) = try? await http.get(url, timeout: 30), (200..<300).contains(status) else {
                throw Failure(message: messages.coverDownloadFailed)
            }
            raw = data
        } else if let path = try arguments.string("file") {
            // Only the helper can open a file; it sends the bytes instead.
            throw Failure(message: messages.fileUnreadable(path))
        } else {
            throw Failure(message: messages.noCoverInput)
        }
        let normalized: Data
        do {
            normalized = try await CoverImage.normalize(raw)
        } catch {
            throw Failure(message: messages.notAnImage)
        }
        let current = try self.book(id: id.uuidString)
        try library.setCover(normalized, for: current)
        return .changed(encoding.full(current), subject: current.title)
    }

    private func removeCover(_ arguments: Arguments) throws -> Outcome {
        let book = try book(arguments)
        try library.setCover(nil, for: book)
        return .changed(encoding.full(book), subject: book.title)
    }

    private func activeLookup() throws -> BookLookup {
        let lookup = lookup()
        guard !lookup.isEmpty else { throw Failure(message: messages.noSourceOn) }
        return lookup
    }

    private func remember(_ record: LookupRecord) {
        if records[record.id] == nil { recordOrder.append(record.id) }
        records[record.id] = record
        while recordOrder.count > Self.maximumRecords {
            records[recordOrder.removeFirst()] = nil
        }
    }

    // MARK: Complete Books

    private func runner() throws -> CompletionRunner {
        guard let completion else { throw Failure(message: messages.notOpen) }
        return completion
    }

    private func completeBooks(_ arguments: Arguments) throws -> Outcome {
        let runner = try runner()
        let target: CompletionTarget
        if try arguments.string("author_id") != nil {
            target = .author(try author(arguments).id)
        } else {
            target = .list(try sortableList(arguments))
        }
        let parts = Set(try arguments.strings("parts") ?? ["data", "cover", "synopsis"])
        guard parts.isSubset(of: ["data", "cover", "synopsis"]), !parts.isEmpty else { throw Failure(message: messages.invalid("parts")) }
        let mode = try arguments.string("mode") ?? "keep"
        guard mode == "keep" || mode == "replace" else { throw Failure(message: messages.invalid("mode")) }
        guard !lookup().isEmpty else { throw Failure(message: messages.noSourceOn) }
        let options = CompletionOptions(
            bookData: parts.contains("data"), covers: parts.contains("cover"), synopses: parts.contains("synopsis"),
            replace: mode == "replace"
        )
        do {
            try runner.start(target, options: options)
        } catch CompletionError.alreadyRunning {
            throw Failure(message: CompletionMessages(locale: locale).alreadyRunning)
        } catch CompletionError.nothingToDo {
            throw Failure(message: messages.invalid(target == .list(.all) ? "list" : "author_id"))
        }
        return .changed(try completionJSON(runner), subject: runner.run?.name)
    }

    private func getCompletion() throws -> Outcome {
        .read(try completionJSON(try runner()))
    }

    private func controlCompletion(_ arguments: Arguments) throws -> Outcome {
        let runner = try runner()
        switch try arguments.string("action") {
        case "pause": runner.pause()
        case "resume": runner.resume()
        case "stop": runner.stop()
        case "done": runner.done()
        case nil: throw Failure(message: messages.missing("action"))
        default: throw Failure(message: messages.invalid("action"))
        }
        return .changed(try completionJSON(runner), subject: nil)
    }

    private func completionJSON(_ runner: CompletionRunner) throws -> JSONValue {
        guard let run = runner.run else { return .fields([("state", .string("none"))]) }
        let state = run.stopped ? "stopped" : run.isFinished ? "finished" : run.paused ? "paused" : runner.notice != nil ? "waiting" : "running"
        func items(_ list: [CompletionItem]) -> JSONValue {
            .array(list.map { item in
                var fields: [(String, JSONValue?)] = [("book_id", .string(item.bookID.uuidString)), ("title", .string(item.title))]
                if let editions = item.editions { fields.append(("editions", .integer(editions))) }
                return .fields(fields)
            })
        }
        var fields: [(String, JSONValue?)] = [
            ("state", .string(state)), ("list", .string(run.name)),
            ("done", .integer(run.next)), ("total", .integer(run.total)),
            ("filled", .integer(run.filled)), ("nothing_missing", .integer(run.nothingMissing)),
            ("needs_choice", items(run.needsChoice)), ("not_found", items(run.notFound)),
        ]
        if let notice = runner.notice { fields.append(("notice", .string(CompletionMessages(locale: locale).notice(notice)))) }
        if runner.googleQuotaUsedUp { fields.append(("google_books", .string(CompletionMessages(locale: locale).googleQuota))) }
        if let title = runner.currentTitle, run.isRunning { fields.append(("current", .string(title))) }
        return .fields(fields)
    }

    private func lookupText(_ error: LookupError) -> String {
        switch error {
        case .noSourceReached(let sources): lookupMessages.unreachable(sources)
        case .unreachable(let source), .keyRejected(let source), .rateLimited(let source, _), .quotaExhausted(let source):
            lookupMessages.unreachable([source])
        }
    }

    // MARK: Finding models

    private func book(_ arguments: Arguments) throws -> Book {
        guard let id = try arguments.string("book_id") else { throw Failure(message: messages.missing("book_id")) }
        return try book(id: id)
    }

    private func book(id: String) throws -> Book {
        guard let uuid = UUID(uuidString: id), let book = library.book(withID: uuid) else {
            throw Failure(message: messages.unknownBook(id))
        }
        return book
    }

    private func books(_ arguments: Arguments, _ name: String) throws -> [Book] {
        try (arguments.strings(name) ?? []).map { try book(id: $0) }
    }

    private func collection(_ arguments: Arguments) throws -> Collection {
        guard let id = try arguments.string("collection_id") else { throw Failure(message: messages.missing("collection_id")) }
        return try collection(id: id)
    }

    private func collection(id: String) throws -> Collection {
        guard let uuid = UUID(uuidString: id), let collection = library.collection(withID: uuid) else {
            throw Failure(message: messages.unknownCollection(id))
        }
        return collection
    }

    private func collections(_ arguments: Arguments, _ name: String) throws -> [Collection] {
        try (arguments.strings(name) ?? []).map { try collection(id: $0) }
    }

    private func author(_ arguments: Arguments) throws -> Author {
        guard let id = try arguments.string("author_id") else { throw Failure(message: messages.missing("author_id")) }
        guard let uuid = UUID(uuidString: id), let author = library.author(withID: uuid) else {
            throw Failure(message: messages.unknownAuthor(id))
        }
        return author
    }

    private func reading(_ arguments: Arguments) throws -> Reading {
        guard let id = try arguments.string("reading_id") else { throw Failure(message: messages.missing("reading_id")) }
        guard let uuid = UUID(uuidString: id) else { throw Failure(message: messages.unknownReading(id)) }
        var descriptor = FetchDescriptor<Reading>(predicate: #Predicate { $0.id == uuid })
        descriptor.fetchLimit = 1
        guard let reading = (try? library.context.fetch(descriptor))?.first else {
            throw Failure(message: messages.unknownReading(id))
        }
        return reading
    }

    /// A list of books: a built-in list, or a collection by its id (with or without "collection:").
    private func bookList(_ value: String) throws -> LibraryListID {
        if let list = LibraryListID(rawValue: value), list != .authors {
            if case .collection(let id) = list, library.collection(withID: id) == nil {
                throw Failure(message: messages.unknownList(value))
            }
            return list
        }
        if let id = UUID(uuidString: value), library.collection(withID: id) != nil { return .collection(id) }
        throw Failure(message: messages.unknownList(value))
    }

    private func sortableList(_ arguments: Arguments) throws -> LibraryListID {
        guard let value = try arguments.string("list") else { throw Failure(message: messages.missing("list")) }
        return try bookList(value)
    }
}

// MARK: - Arguments

/// Typed access to a call's arguments. A value of the wrong type is an error
/// naming the parameter; a missing one is nil.
@MainActor
struct Arguments {
    private let values: [String: JSONValue]
    private let encoding: AgentEncoding
    private let messages: AgentMessages

    init(_ value: JSONValue, encoding: AgentEncoding, messages: AgentMessages) {
        values = value.object ?? [:]
        self.encoding = encoding
        self.messages = messages
    }

    private func invalid(_ name: String) -> AgentTools.Failure {
        AgentTools.Failure(message: messages.invalid(name))
    }

    /// Nil when absent or null.
    func string(_ name: String) throws -> String? {
        guard let value = values[name], !value.isNull else { return nil }
        if let text = value.string { return text }
        if let number = value.int { return String(number) }
        throw invalid(name)
    }

    /// Absent: nil. Present: the value, which is nil for null or an empty text.
    func optionalString(_ name: String) throws -> String?? {
        guard let value = values[name] else { return nil }
        if value.isNull { return .some(nil) }
        guard let text = try string(name) else { return .some(nil) }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return .some(trimmed.isEmpty ? nil : text)
    }

    func int(_ name: String) throws -> Int? {
        guard let value = values[name], !value.isNull else { return nil }
        guard let number = value.int else { throw invalid(name) }
        return number
    }

    func optionalInt(_ name: String) throws -> Int?? {
        guard let value = values[name] else { return nil }
        if value.isNull || value.string?.trimmingCharacters(in: .whitespaces).isEmpty == true { return .some(nil) }
        return .some(try int(name))
    }

    func number(_ name: String) throws -> Double? {
        guard let value = values[name], !value.isNull else { return nil }
        if let number = value.number { return number }
        if let text = value.string, let number = Double(text) { return number }
        throw invalid(name)
    }

    func optionalNumber(_ name: String) throws -> Double?? {
        guard let value = values[name] else { return nil }
        if value.isNull { return .some(nil) }
        return .some(try number(name))
    }

    func bool(_ name: String) throws -> Bool? {
        guard let value = values[name], !value.isNull else { return nil }
        guard let flag = value.bool else { throw invalid(name) }
        return flag
    }

    func array(_ name: String) throws -> [JSONValue]? {
        guard let value = values[name], !value.isNull else { return nil }
        guard let items = value.array else { throw invalid(name) }
        return items
    }

    /// A list of texts; a single text counts as a list of one.
    func strings(_ name: String) throws -> [String]? {
        guard let value = values[name], !value.isNull else { return nil }
        if let text = value.string { return [text] }
        guard let items = value.array else { throw invalid(name) }
        return try items.map { item in
            guard let text = item.string else { throw invalid(name) }
            return text
        }
    }

    func optionalStrings(_ name: String) throws -> [String]?? {
        guard let value = values[name] else { return nil }
        if value.isNull { return .some(nil) }
        return .some(try strings(name))
    }

    func day(_ name: String) throws -> Date? {
        guard let text = try string(name) else { return nil }
        guard let date = encoding.parseDay(text) else { throw AgentTools.Failure(message: messages.invalidDate(name)) }
        return date
    }

    func optionalDay(_ name: String) throws -> Date?? {
        guard let value = values[name] else { return nil }
        if value.isNull || value.string?.isEmpty == true { return .some(nil) }
        return .some(try day(name))
    }
}
