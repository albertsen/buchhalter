import Foundation

/// The library as agents read it: books, readings, collections, authors and
/// found editions as JSON. Ids are the models' UUIDs; days are `yyyy-MM-dd`
/// in the user's calendar and time zone, as the window shows them. Status
/// names and language names are in the app's language; book data is never
/// translated.
@MainActor
struct AgentEncoding {
    var locale: Locale
    var calendar = Calendar.current

    // MARK: Days

    func day(_ date: Date?) -> JSONValue? {
        guard let date else { return nil }
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return .string(String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0))
    }

    /// The start of the day, as the date fields store it. Nil when the text is not a date.
    func parseDay(_ text: String) -> Date? {
        let pieces = text.trimmingCharacters(in: .whitespaces).split(separator: "-").map { Int($0) }
        guard pieces.count == 3, let year = pieces[0], let month = pieces[1], let day = pieces[2],
              (1...12).contains(month), (1...31).contains(day) else { return nil }
        let components = DateComponents(year: year, month: month, day: day)
        guard let date = calendar.date(from: components),
              calendar.component(.day, from: date) == day else { return nil }
        return calendar.startOfDay(for: date)
    }

    // MARK: Status

    /// The machine value: want_to_read, reading, finished, abandoned.
    static func statusValue(_ status: ReadingStatus) -> String {
        switch status {
        case .wantToRead: "want_to_read"
        case .reading: "reading"
        case .finished: "finished"
        case .abandoned: "abandoned"
        }
    }

    func statusName(_ status: ReadingStatus) -> String {
        var name = status.displayName
        name.locale = locale
        return String(localized: name)
    }

    // MARK: Books

    /// A row of a list: enough to pick a book and call get_book.
    func summary(_ book: Book, excludingAuthor authorID: UUID? = nil) -> JSONValue {
        var pairs: [(String, JSONValue?)] = [
            ("id", .string(book.id.uuidString)),
            ("title", .string(book.title)),
            ("authors", .array(book.orderedAuthors.filter { $0.id != authorID }.map { .string($0.name) })),
            ("year", .integer(book.year)),
            ("stars", .decimal(book.displayRating)),
        ]
        if let status = book.status {
            pairs.append(("status", .string(Self.statusValue(status))))
            pairs.append(("status_name", .string(statusName(status))))
        }
        if authorID != nil { pairs[2].0 = "other_authors" }
        return .fields(pairs)
    }

    /// With `links`, also the links to the ones that are usable.
    func full(_ book: Book, links: [BookLink]? = nil) -> JSONValue {
        var pairs: [(String, JSONValue?)] = [
            ("id", .string(book.id.uuidString)),
            ("title", .string(book.title)),
            ("subtitle", .text(book.subtitle)),
            ("authors", .array(book.orderedAuthors.map(author))),
            ("year", .integer(book.year)),
            ("pages", .integer(book.pageCount)),
            ("language", .text(book.language)),
            ("language_name", .text(book.language.map { LanguageOptions.name($0, locale) })),
            ("original_language", .text(book.originalLanguage)),
            ("publisher", .text(book.publisher)),
            ("isbn", .text(book.isbnText)),
            ("added", day(book.addedAt)),
            ("has_cover", .bool(book.coverImage != nil)),
            ("synopsis", .text(book.synopsis)),
            ("synopsis_source", .text(book.synopsisSource?.displayName)),
            ("note", .text(book.note)),
            ("readings", .array(book.readingsByCreation.map(reading))),
            ("collections", .array((book.collections ?? []).sorted { $0.sortIndex < $1.sortIndex }.map(collectionReference))),
        ]
        if let status = book.status {
            pairs.append(("status", .string(Self.statusValue(status))))
            pairs.append(("status_name", .string(statusName(status))))
        }
        if let links {
            pairs.append(("links", .array(links.compactMap { link in
                guard let url = book.linkURL(link) else { return nil }
                return .fields([("name", .string(link.trimmedName)), ("url", .string(url.absoluteString))])
            })))
        }
        return .fields(pairs)
    }

    func links(_ links: [BookLink]) -> JSONValue {
        .fields([("links", .array(links.map { link in
            .fields([("name", .string(link.name)), ("address", .string(link.address)), ("usable", .bool(link.isUsable))])
        }))])
    }

    /// Newest first, as `readingsByCreation`; the first is the current one.
    func reading(_ reading: Reading) -> JSONValue {
        .fields([
            ("id", .string(reading.id.uuidString)),
            ("status", .string(Self.statusValue(reading.status))),
            ("status_name", .string(statusName(reading.status))),
            ("started", day(reading.startedAt)),
            ("ended", day(reading.endedAt)),
            ("stars", .decimal(reading.stars)),
            ("notes", .text(reading.notes)),
        ])
    }

    func author(_ author: Author) -> JSONValue {
        .fields([
            ("id", .string(author.id.uuidString)),
            ("name", .string(author.name)),
            ("sort_name", .string(author.sortName)),
        ])
    }

    func authorEntry(_ entry: AuthorEntry) -> JSONValue {
        .fields([
            ("id", .string(entry.id.uuidString)),
            ("name", .string(entry.name)),
            ("sort_name", .string(entry.sortName)),
            ("books", .number(Double(entry.bookCount))),
        ])
    }

    func collectionReference(_ collection: Collection) -> JSONValue {
        .fields([
            ("id", .string(collection.id.uuidString)), ("name", .string(collection.name)),
            ("path", .string(pathName(collection))),
        ])
    }

    /// "Classics › Russian". One collection at a time, without loading them all.
    private func pathName(_ collection: Collection) -> String {
        var names = [collection.name]
        var seen: Set<UUID> = [collection.id]
        var current = collection.parent
        while let parent = current, seen.insert(parent.id).inserted {
            names.insert(parent.name, at: 0)
            current = parent.parent
        }
        return names.joined(separator: CollectionTree.pathSeparator)
    }

    // MARK: Lookup

    func record(_ record: LookupRecord) -> JSONValue {
        .fields([
            ("record_id", .string(record.id)),
            ("source", .string(record.source.displayName)),
            ("title", .string(record.title)),
            ("subtitle", .text(record.subtitle)),
            ("authors", .array(record.authors.map { .string($0.name) })),
            ("year", .integer(record.year)),
            ("pages", .integer(record.pages)),
            ("language", .text(record.language)),
            ("publisher", .text(record.publisher)),
            ("isbn", .text(record.isbnDisplay ?? record.isbn13s.first.map(ISBN.formatted))),
            ("has_cover", .bool(record.cover != nil)),
            ("has_synopsis", .bool(record.synopsis != nil)),
        ])
    }

    /// The names the tools use for the fields Complete fills.
    static func fieldName(_ field: LookupField) -> String {
        switch field {
        case .title: "title"
        case .subtitle: "subtitle"
        case .authors: "authors"
        case .year: "year"
        case .pages: "pages"
        case .language: "language"
        case .originalLanguage: "original_language"
        case .publisher: "publisher"
        case .isbn: "isbn"
        case .cover: "cover"
        case .synopsis: "synopsis"
        }
    }
}
