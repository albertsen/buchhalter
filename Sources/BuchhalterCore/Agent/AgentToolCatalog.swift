import Foundation

/// One tool an agent can call, as MCP's `tools/list` describes it.
public struct AgentTool: Sendable, Equatable {
    public enum Kind: Sendable, Equatable {
        /// Changes nothing.
        case read
        /// Changes the library.
        case change
        /// Deletes something; the agent asks the user first.
        case delete
    }

    public var name: String
    public var title: String
    public var description: String
    public var inputSchema: JSONValue
    public var kind: Kind
    /// Asks the book sources on the internet.
    public var usesInternet: Bool

    public var json: JSONValue {
        .fields([
            ("name", .string(name)),
            ("title", .string(title)),
            ("description", .string(description)),
            ("inputSchema", inputSchema),
            ("annotations", .fields([
                ("title", .string(title)),
                ("readOnlyHint", .bool(kind == .read)),
                ("destructiveHint", .bool(kind == .delete)),
                ("idempotentHint", .bool(kind != .change)),
                ("openWorldHint", .bool(usesInternet)),
            ])),
        ])
    }
}

/// Every tool, in a fixed order, with its texts in the app's language. The
/// helper lists them itself while the app is closed, so the list comes from
/// the same code on both sides. A feature that adds something the user can do
/// in the window adds its tool here and in `AgentTools`.
public struct AgentToolCatalog: Sendable {
    public var locale: Locale

    public init(locale: Locale = .current) {
        self.locale = locale
    }

    /// The `tools/list` result.
    public var listResult: JSONValue {
        .fields([("tools", .array(tools.map(\.json)))])
    }

    public var names: [String] { tools.map(\.name) }

    // MARK: The tools

    public var tools: [AgentTool] {
        [
            // Reading
            tool("list_lists", "List Lists", "Lists the Library rows (Reading, Want to Read, Read, All Books, Authors) and the collections, in the sidebar’s order, with their ids and book counts.",
                 .read, []),
            tool("list_books", "List Books", "Lists the books of a list or collection in that list’s sort. With a query, only the books whose title, subtitle, author, publisher or ISBN match, ignoring case and accents, like the search field.",
                 .read, [
                    param("list", string("The list: reading, wantToRead, read, all, or a collection’s id. Without it, all books.")),
                    param("query", string("Text to search for.")),
                 ]),
            tool("get_book", "Get Book", "Gives one book with every field: authors in order, readings with dates, stars and notes, collections, synopsis, the book’s note, whether it has a cover and the links to the user’s shops.",
                 .read, [param("book_id", bookID, required: true)]),
            tool("get_cover", "Get Cover", "Gives a book’s cover as an image.",
                 .read, [param("book_id", bookID, required: true)]),
            tool("list_authors", "List Authors", "Lists the authors who have books in the library, by sort name, with their number of books. With a query, only the authors whose name or sort name match.",
                 .read, [param("query", string("Text to search for."))]),
            tool("list_author_books", "List Author’s Books", "Lists an author’s books, oldest first.",
                 .read, [param("author_id", string("The author’s id."), required: true)]),

            // Books
            tool("add_book", "Add Book", "Adds a book. Only the title is required. A book whose ISBN is already in the library is not added unless add_even_if_duplicate is true.",
                 .change, bookFields(includingTitle: true) + [
                    param("status", enumeration(["want_to_read", "reading", "finished", "none"], "The book’s status. Without it, want_to_read.")),
                    param("started", date("The day the reading started.")),
                    param("finished", date("The day the reading was finished. Without it, today.")),
                    param("stars", stars),
                    param("notes", string("Notes on the reading.")),
                    param("collection_ids", .fields([("type", .string("array")), ("items", .fields([("type", .string("string"))])), ("description", textValue("The ids of the collections the book goes into."))])),
                    param("add_even_if_duplicate", boolean("Add the book even when the library already has its ISBN.")),
                 ]),
            tool("update_book", "Edit Book", "Changes the fields given and leaves the others as they are. An empty text removes a field. Readings, collections and the cover have their own tools.",
                 .change, [param("book_id", bookID, required: true)] + bookFields(includingTitle: false)),
            tool("delete_book", "Delete Book", "Deletes a book with its readings, on all the user’s devices. Buchhalter can’t undo this.",
                 .delete, [param("book_id", bookID, required: true)]),

            // Readings
            tool("start_reading", "Start Reading", "Starts reading a book the user wants to read, from today.",
                 .change, [param("book_id", bookID, required: true)]),
            tool("finish_reading", "Finish Reading", "Finishes the book being read.",
                 .change, [
                    param("book_id", bookID, required: true),
                    param("finished", date("The day it was finished. Without it, today.")),
                    param("stars", stars),
                    param("notes", string("Notes on the reading.")),
                 ]),
            tool("abandon_reading", "Abandon", "Abandons the book being read.",
                 .change, [
                    param("book_id", bookID, required: true),
                    param("date", date("The day it was abandoned.")),
                    param("notes", string("Notes on the reading.")),
                 ]),
            tool("read_again", "Read Again", "Starts a new reading of a finished or abandoned book, from today. Earlier readings stay.",
                 .change, [param("book_id", bookID, required: true)]),
            tool("set_status", "Set Status", "Sets the status as Edit Book does. A finished or abandoned reading stays and a new one starts. none removes the current reading unless it was abandoned.",
                 .change, [
                    param("book_id", bookID, required: true),
                    param("status", enumeration(["want_to_read", "reading", "finished", "none"], "The new status."), required: true),
                    param("started", date("The day the reading started.")),
                    param("finished", date("The day the reading was finished. Without it, today.")),
                    param("stars", stars),
                    param("notes", string("Notes on the reading.")),
                 ]),
            tool("update_reading", "Edit Reading", "Changes a reading’s dates, stars or notes. Fields left out stay; null removes one.",
                 .change, [
                    param("reading_id", readingID, required: true),
                    param("started", date("The day the reading started.")),
                    param("ended", date("The day it was finished or abandoned.")),
                    param("stars", stars),
                    param("notes", string("Notes on the reading.")),
                 ]),
            tool("delete_reading", "Delete Reading", "Deletes one reading of a book. Buchhalter can’t undo this.",
                 .delete, [param("reading_id", readingID, required: true)]),

            // Collections
            tool("create_collection", "New Collection", "Creates a collection, optionally inside another one and with books in it. Names are unique among the collections with the same parent, ignoring case and accents.",
                 .change, [
                    param("name", string("The collection’s name."), required: true),
                    param("parent_id", string("The id of the collection it goes inside. Without it, the top level.")),
                    param("book_ids", bookIDs),
                 ]),
            tool("rename_collection", "Rename Collection", "Renames a collection.",
                 .change, [
                    param("collection_id", collectionID, required: true),
                    param("name", string("The collection’s name."), required: true),
                 ]),
            tool("delete_collection", "Delete Collection", "Deletes a collection and every collection inside it. The books stay in the library unless books says otherwise. Ask the user what should happen to the books. Buchhalter can’t undo this.",
                 .delete, [
                    param("collection_id", collectionID, required: true),
                    param("books", enumeration(["keep", "only_here", "all"], "keep leaves the books (the default); only_here deletes those in no other collection; all deletes every book the collection shows.")),
                 ]),
            tool("move_collection", "Move Collection", "Moves a collection, with what is inside it, into another collection or to the top level, or to another place among its siblings. Give parent_id, position or both.",
                 .change, [
                    param("collection_id", collectionID, required: true),
                    param("parent_id", string("The id of the collection it goes inside; empty for the top level.")),
                    param("position", integer("The place among its siblings, from 0 for the first. Without it, a move to a new parent goes to the end.")),
                 ]),
            tool("add_to_collection", "Add to Collection", "Adds books to a collection.",
                 .change, [
                    param("collection_id", collectionID, required: true),
                    param("book_ids", bookIDs, required: true),
                 ]),
            tool("remove_from_collection", "Remove from Collection", "Takes books out of a collection. They stay in the library. Only books added to this collection itself can be taken out, not books of a collection inside it.",
                 .change, [
                    param("collection_id", collectionID, required: true),
                    param("book_ids", bookIDs, required: true),
                 ]),

            // Authors and lists
            tool("set_sort_name", "Edit Sorted As", "Changes how an author is sorted (“Mann, Thomas”), for all of the author’s books.",
                 .change, [
                    param("author_id", string("The author’s id."), required: true),
                    param("sort_name", string("The name as it is sorted."), required: true),
                 ]),
            tool("set_sort", "Sort Books", "Sets how a list or collection is sorted, by one or more levels.",
                 .change, [
                    param("list", listID, required: true),
                    param("levels", .fields([
                        ("type", .string("array")),
                        ("description", textValue("The sort levels, first one first.")),
                        ("items", object([
                            param("field", enumeration(SortField.allCases.map(\.rawValue), "What to sort by."), required: true),
                            param("direction", enumeration(["asc", "desc"], "asc or desc. Without it, asc.")),
                        ])),
                    ]), required: true),
                 ]),
            tool("reset_sort", "Reset to Default", "Gives a list or collection the default sort: Author, then Year Published.",
                 .change, [param("list", listID, required: true)]),
            tool("set_view_mode", "Set View", "Shows a list or collection as a list or as a grid of covers.",
                 .change, [
                    param("list", listID, required: true),
                    param("mode", enumeration(["list", "grid"], "list or grid."), required: true),
                 ]),
            tool("list_shops", "List Shops", "Lists the online shops a book’s page links to, in order, with their addresses.",
                 .read, []),
            tool("set_shops", "Set Shops", "Replaces the whole list of shops: to add, remove, rename or reorder, send the list as it should be. Or restore the four default shops with restore_defaults.",
                 .delete, [
                    param("shops", .fields([
                        ("type", .string("array")),
                        ("items", object([
                            param("name", string("The shop’s name."), required: true),
                            param("address", string("The search address, starting with https:// or http://, with {search} where the book’s ISBN, or title and author, goes."), required: true),
                        ])),
                        ("description", textValue("The shops, first link first.")),
                    ])),
                    param("restore_defaults", boolean("Restore the default shops instead.")),
                 ]),
            tool("set_library_order", "Set Library Order", "Sets the order of the Library rows in the sidebar. Rows left out go to the end.",
                 .change, [
                    param("order", .fields([
                        ("type", .string("array")),
                        ("items", enumeration(LibraryListOrder.builtIns.map(\.rawValue), "A Library row.")),
                        ("description", textValue("The rows, top first.")),
                    ]), required: true),
                 ]),

            // Lookup and covers
            tool("look_up_book", "Look Up Book", "Searches the book sources that are on. With query, all of them are asked for those words or that ISBN, and their editions come grouped by source, in the user’s order, each with matching titles first, then newest first. Otherwise they are asked in the user’s order by ISBN or by title and authors, and the first that has the book answers. Each edition has a record_id for fill_from_lookup.",
                 .read, [
                    param("query", string("Any words (title, author, publisher) or an ISBN. When given, the other arguments are not used.")),
                    param("isbn", string("An ISBN-10 or ISBN-13.")),
                    param("title", string("The title, with authors.")),
                    param("authors", stringArray("The authors’ names.")),
                 ], usesInternet: true),
            tool("fill_from_lookup", "Complete", "Fills a book from an edition that look_up_book found, with its cover and synopsis. With book_id, only empty fields are filled, and fields with a different value are given back for you to decide. Without book_id, a new book is added.",
                 .change, [
                    param("record_id", string("The edition’s record_id."), required: true),
                    param("book_id", string("The book to fill. Without it, a new book.")),
                    param("status", enumeration(["want_to_read", "reading", "finished", "none"], "A new book’s status. Without it, want_to_read.")),
                    param("collection_ids", .fields([("type", .string("array")), ("items", .fields([("type", .string("string"))])), ("description", textValue("The ids of the collections the book goes into."))])),
                    param("add_even_if_duplicate", boolean("Add the book even when the library already has its ISBN.")),
                 ], usesInternet: true),
            tool("find_cover", "Find Cover", "Finds a cover for a book without one in the book sources that are on, and saves it.",
                 .change, [param("book_id", bookID, required: true)], usesInternet: true),
            tool("find_synopsis", "Find Synopsis", "Finds a synopsis for a book without one in the book sources that are on, preferring the book’s language, and saves it.",
                 .change, [param("book_id", bookID, required: true)], usesInternet: true),
            tool("set_cover", "Change Cover", "Sets a book’s cover from an image on the web, an image file on this Mac, or image data.",
                 .change, [
                    param("book_id", bookID, required: true),
                    param("url", string("The address of a JPEG, PNG or HEIC image.")),
                    param("file", string("The path of an image file on this Mac.")),
                    param("image_base64", string("The image, base64-encoded.")),
                 ], usesInternet: true),
            tool("remove_cover", "Remove Cover", "Removes a book’s cover.",
                 .change, [param("book_id", bookID, required: true)]),
            // Complete Books
            tool("complete_books", "Complete Books", "Starts Complete Books in the background: completes every book of a list, a collection or an author from the book sources that are on, one at a time, at a pace the sources allow. Only one run at a time; read its progress with get_completion.",
                 .change, [
                    param("list", string("The list: reading, wantToRead, read, all, or a collection’s id. Or give author_id.")),
                    param("author_id", string("The author’s id, for the author’s books.")),
                    param("parts", .fields([
                        ("type", .string("array")),
                        ("items", .fields([("type", .string("string")), ("enum", .array([.string("data"), .string("cover"), .string("synopsis")]))])),
                        ("description", textValue("What to look up: data, cover, synopsis. Without it, all three.")),
                    ])),
                    param("mode", enumeration(["keep", "replace"], "keep fills only empty fields; replace takes the source’s values (never title and authors). Without it, keep.")),
                 ], usesInternet: true),
            tool("get_completion", "Get Completion", "Gives the Complete Books run: its state, progress, counts, the books that need an edition choice and the books not found.",
                 .read, []),
            tool("control_completion", "Control Completion", "Pauses, resumes or stops the Complete Books run, or removes a finished one (done). What was filled stays.",
                 .change, [param("action", enumeration(["pause", "resume", "stop", "done"], "What to do."), required: true)]),
        ]
    }

    // MARK: Shared parameters

    private var bookID: JSONValue { string("The book’s id.") }
    private var readingID: JSONValue { string("The reading’s id, from get_book.") }
    private var collectionID: JSONValue { string("The collection’s id, from list_lists.") }
    private var listID: JSONValue { string("The list: reading, wantToRead, read, all, or a collection’s id.") }
    private var bookIDs: JSONValue { stringArray("The books’ ids.") }
    private var stars: JSONValue {
        .fields([
            ("type", .string("number")), ("minimum", .number(0.5)), ("maximum", .number(5)), ("multipleOf", .number(0.5)),
            ("description", textValue("The rating, 0.5 to 5 stars in halves.")),
        ])
    }

    private func bookFields(includingTitle: Bool) -> [Parameter] {
        [
            param("title", string("The title."), required: includingTitle),
            param("subtitle", string("The subtitle.")),
            param("authors", stringArray("The authors’ names, in order.")),
            param("year", integer("The year published.")),
            param("pages", integer("The number of pages.")),
            param("language", string("The language as an ISO 639-1 code, such as de or en.")),
            param("original_language", string("For a translation, the original’s language as an ISO 639-1 code.")),
            param("publisher", string("The publisher.")),
            param("isbn", string("An ISBN-10 or ISBN-13.")),
            param("synopsis", string("The synopsis, plain text.")),
            param("note", string("The user’s own note on the book, plain text: why to read it, links to reviews. Empty removes it.")),
            param("added", date("The day the book came into the library.")),
        ]
    }

    // MARK: Schema building

    private struct Parameter {
        var name: String
        var schema: JSONValue
        var required: Bool
    }

    private func param(_ name: String, _ schema: JSONValue, required: Bool = false) -> Parameter {
        Parameter(name: name, schema: schema, required: required)
    }

    private func tool(
        _ name: String, _ title: LocalizedStringResource, _ description: LocalizedStringResource,
        _ kind: AgentTool.Kind, _ parameters: [Parameter], usesInternet: Bool = false
    ) -> AgentTool {
        AgentTool(
            name: name, title: text(title), description: text(description),
            inputSchema: object(parameters), kind: kind, usesInternet: usesInternet
        )
    }

    private func object(_ parameters: [Parameter]) -> JSONValue {
        var properties: [String: JSONValue] = [:]
        for parameter in parameters { properties[parameter.name] = parameter.schema }
        let required = parameters.filter(\.required).map { JSONValue.string($0.name) }
        return .fields([
            ("type", .string("object")),
            ("properties", .object(properties)),
            ("required", required.isEmpty ? nil : .array(required)),
        ])
    }

    private func text(_ resource: LocalizedStringResource) -> String {
        var resource = resource
        resource.locale = locale
        return String(localized: resource)
    }

    private func string(_ description: LocalizedStringResource) -> JSONValue {
        .fields([("type", .string("string")), ("description", .string(text(description)))])
    }

    private func integer(_ description: LocalizedStringResource) -> JSONValue {
        .fields([("type", .string("integer")), ("description", .string(text(description)))])
    }

    private func boolean(_ description: LocalizedStringResource) -> JSONValue {
        .fields([("type", .string("boolean")), ("description", .string(text(description)))])
    }

    private func date(_ description: LocalizedStringResource) -> JSONValue {
        .fields([("type", .string("string")), ("format", .string("date")), ("description", .string(text(description)))])
    }

    private func stringArray(_ description: LocalizedStringResource) -> JSONValue {
        .fields([
            ("type", .string("array")), ("items", .fields([("type", .string("string"))])),
            ("description", .string(text(description))),
        ])
    }

    private func enumeration(_ values: [String], _ description: LocalizedStringResource) -> JSONValue {
        .fields([
            ("type", .string("string")), ("enum", .array(values.map(JSONValue.string))),
            ("description", .string(text(description))),
        ])
    }

    private func textValue(_ value: LocalizedStringResource) -> JSONValue {
        .string(text(value))
    }
}
