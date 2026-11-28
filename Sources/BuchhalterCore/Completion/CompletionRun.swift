import Foundation

/// What a Complete Books run works on: a Library row or collection, or one
/// author's books.
public enum CompletionTarget: Codable, Hashable, Sendable {
    case list(LibraryListID)
    case author(UUID)
}

/// The start sheet's choices.
public struct CompletionOptions: Codable, Equatable, Sendable {
    public var bookData = true
    public var covers = true
    public var synopses = true
    /// Replace values a book has with the source's (never title and authors).
    public var replace = false

    public init(bookData: Bool = true, covers: Bool = true, synopses: Bool = true, replace: Bool = false) {
        self.bookData = bookData
        self.covers = covers
        self.synopses = synopses
        self.replace = replace
    }

    public var isEmpty: Bool { !bookData && !covers && !synopses }

    public static let dataFields: Set<LookupField> = [
        .title, .subtitle, .authors, .year, .pages, .language, .originalLanguage, .publisher, .isbn,
    ]

    /// The fields the run may write.
    public var fields: Set<LookupField> {
        var result = Set<LookupField>()
        if bookData { result.formUnion(Self.dataFields) }
        if covers { result.insert(.cover) }
        if synopses { result.insert(.synopsis) }
        return result
    }
}

/// A book a run left for the user: several editions, or not found.
public struct CompletionItem: Codable, Equatable, Identifiable, Sendable {
    public var bookID: UUID
    public var title: String
    /// The number of editions, for Needs a choice.
    public var editions: Int?

    public var id: UUID { bookID }
}

/// A run's whole state, written after every book so a quit or a crash
/// loses at most the book in progress. Belongs to this Mac; never synced.
public struct CompletionRun: Codable, Equatable, Sendable {
    public var target: CompletionTarget
    /// The list's name as it was at the start ("Read in 2026").
    public var name: String
    public var options: CompletionOptions
    /// The books in the list's order at the start.
    public var bookIDs: [UUID]
    /// The first book not done yet.
    public var next = 0
    public var filled = 0
    public var nothingMissing = 0
    public var needsChoice: [CompletionItem] = []
    public var notFound: [CompletionItem] = []
    public var paused = false
    public var stopped = false
    public var startedAt: Date
    public var finishedAt: Date?
    /// The day Google Books' quota ran out; it is left out until the next day.
    public var googleUnavailableDay: Date?

    public init(target: CompletionTarget, name: String, options: CompletionOptions, bookIDs: [UUID], startedAt: Date) {
        self.target = target
        self.name = name
        self.options = options
        self.bookIDs = bookIDs
        self.startedAt = startedAt
    }

    public var total: Int { bookIDs.count }
    public var isFinished: Bool { finishedAt != nil }
    /// Going on: not paused and not over.
    public var isRunning: Bool { !paused && !isFinished }
}

/// Where a run is kept between launches.
public protocol CompletionStore {
    func load() -> CompletionRun?
    func save(_ run: CompletionRun?)
}

/// `complete-books.json` beside the library store, so `BUCHHALTER_HOME` keeps
/// an agent's scratch run apart from the real one. Written atomically.
public struct FileCompletionStore: CompletionStore {
    public static let fileName = "complete-books.json"
    public let url: URL

    public init(folder: URL = LibraryLocation.folder()) {
        url = folder.appending(path: Self.fileName)
    }

    public func load() -> CompletionRun? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(CompletionRun.self, from: data)
    }

    public func save(_ run: CompletionRun?) {
        guard let run else {
            try? FileManager.default.removeItem(at: url)
            return
        }
        guard let data = try? JSONEncoder().encode(run) else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }
}

/// A store in memory, for tests and previews.
public final class MemoryCompletionStore: CompletionStore {
    public var run: CompletionRun?
    public init(run: CompletionRun? = nil) { self.run = run }
    public func load() -> CompletionRun? { run }
    public func save(_ run: CompletionRun?) { self.run = run }
}
