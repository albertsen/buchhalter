import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import BuchhalterCore

/// A service that answers from a script, one entry per search, then repeats
/// the last: a rate limit first, then the book.
final class ScriptedLookupService: BookLookupService, @unchecked Sendable {
    let source: LookupSource
    private let lock = NSLock()
    private var script: [Result<[LookupRecord], LookupError>]
    private(set) var searches = 0
    private let cover: Data?

    init(_ source: LookupSource, _ script: [Result<[LookupRecord], LookupError>], cover: Data? = nil) {
        self.source = source
        self.script = script
        self.cover = cover
    }

    func search(_ query: LookupQuery) async throws -> LookupResponse {
        let next: Result<[LookupRecord], LookupError> = lock.withLock {
            searches += 1
            return script.count > 1 ? script.removeFirst() : script[0]
        }
        let records = try next.get()
        return LookupResponse(records: records, totalCount: records.count)
    }

    func coverData(for reference: CoverReference, size: CoverSize) async -> Data? { cover }

    func synopsis(for reference: SynopsisReference) async -> String? {
        if case .text(let text) = reference { return text }
        return nil
    }
}

private let zauberbergISBN = "9783596294312"
private let buddenbrooksISBN = "9783150115374"

private func record(
    _ title: String, isbn: String, year: Int = 1924, publisher: String = "S. Fischer", source: LookupSource = .dnb,
    synopsis: String? = nil
) -> LookupRecord {
    LookupRecord(
        id: "\(source.rawValue):\(isbn)", source: source, title: title,
        authors: [LookupAuthor(name: "Thomas Mann")], year: year, pages: 1008, language: "de", publisher: publisher,
        isbn13s: [isbn], isbnDisplay: isbn, cover: .dnb(isbn13: isbn), synopsis: synopsis.map { .text($0) }
    )
}

/// A small PNG the cover normalizer accepts.
private let jpeg: Data = {
    let space = CGColorSpaceCreateDeviceRGB()
    guard let context = CGContext(
        data: nil, width: 60, height: 90, bitsPerComponent: 8, bytesPerRow: 0,
        space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else { return Data() }
    context.setFillColor(CGColor(red: 0.2, green: 0.4, blue: 0.6, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: 60, height: 90))
    let data = NSMutableData()
    guard let image = context.makeImage(),
          let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)
    else { return Data() }
    CGImageDestinationAddImage(destination, image, nil)
    CGImageDestinationFinalize(destination)
    return data as Data
}()

@MainActor
struct CompletionStepTests {
    @Test func keepModeFillsOnlyEmptyCheckedFields() async throws {
        let t = try TestLibrary()
        let book = try t.add("Der Zauberberg", by: ["Thomas Mann"], year: 1930, isbn: zauberbergISBN)
        let lookup = BookLookup(services: [ScriptedLookupService(.dnb, [.success([record("Der Zauberberg", isbn: zauberbergISBN)])])])
        let result = try await CompletionStep.complete(
            bookID: book.id, options: CompletionOptions(covers: false, synopses: false), lookup: lookup, library: t.library
        )
        #expect(result == .filled)
        #expect(book.year == 1930)
        #expect(book.publisher == "S. Fischer" && book.pageCount == 1008)
    }

    @Test func replaceModeTakesTheSourcesValuesButNotTheTitle() async throws {
        let t = try TestLibrary()
        let book = try t.add("Der Zauberberg", by: ["Thomas Mann"], status: .read, year: 1930, isbn: zauberbergISBN, rating: 4)
        book.publisher = "Old"
        let found = record("Der Zauberberg : Roman", isbn: zauberbergISBN)
        let lookup = BookLookup(services: [ScriptedLookupService(.dnb, [.success([found])])])
        let options = CompletionOptions(covers: false, synopses: false, replace: true)
        _ = try await CompletionStep.complete(bookID: book.id, options: options, lookup: lookup, library: t.library)
        #expect(book.year == 1924 && book.publisher == "S. Fischer")
        #expect(book.title == "Der Zauberberg")
        #expect(book.currentReading?.stars == 4 && book.status == .finished)
    }

    @Test func coversAloneChangeOnlyTheCover() async throws {
        let t = try TestLibrary()
        let book = try t.add("Der Zauberberg", by: ["Thomas Mann"], isbn: zauberbergISBN)
        let service = ScriptedLookupService(.dnb, [.success([record("Der Zauberberg", isbn: zauberbergISBN)])], cover: jpeg)
        let options = CompletionOptions(bookData: false, covers: true, synopses: false)
        let result = try await CompletionStep.complete(bookID: book.id, options: options, lookup: BookLookup(services: [service]), library: t.library)
        #expect(result == .filled)
        #expect(book.coverImage != nil)
        #expect(book.publisher == nil && book.year == nil)
    }

    @Test func nothingMissingAsksNoSource() async throws {
        let t = try TestLibrary()
        let book = try t.add("Der Zauberberg", by: ["Thomas Mann"], isbn: zauberbergISBN)
        let service = ScriptedLookupService(.dnb, [.success([])])
        try t.library.setSynopsis("Text", source: nil, for: book)
        let options = CompletionOptions(bookData: false, covers: false, synopses: true)
        let result = try await CompletionStep.complete(bookID: book.id, options: options, lookup: BookLookup(services: [service]), library: t.library)
        #expect(result == .nothingMissing)
        #expect(service.searches == 0)
    }

    @Test func severalEditionsNeedAChoiceAndChangeNothing() async throws {
        let t = try TestLibrary()
        let book = try t.add("Buddenbrooks", by: ["Thomas Mann"])
        let editions = [
            record("Buddenbrooks", isbn: buddenbrooksISBN, year: 1989),
            record("Buddenbrooks", isbn: zauberbergISBN, year: 2002),
        ]
        let lookup = BookLookup(services: [ScriptedLookupService(.dnb, [.success(editions)])])
        let result = try await CompletionStep.complete(bookID: book.id, options: CompletionOptions(), lookup: lookup, library: t.library)
        #expect(result == .needsChoice(editions: 2))
        #expect(book.year == nil)
    }

    @Test func aBookWithoutAQueryIsNotFound() async throws {
        let t = try TestLibrary()
        let book = try t.add("Notizbuch")
        let lookup = BookLookup(services: [ScriptedLookupService(.dnb, [.success([])])])
        let result = try await CompletionStep.complete(bookID: book.id, options: CompletionOptions(), lookup: lookup, library: t.library)
        #expect(result == .notFound)
    }

    @Test func aRateLimitedSourceInterruptsTheBook() async throws {
        let t = try TestLibrary()
        let book = try t.add("Der Zauberberg", by: ["Thomas Mann"], isbn: zauberbergISBN)
        let lookup = BookLookup(services: [
            ScriptedLookupService(.dnb, [.failure(.rateLimited(.dnb, retryAfter: .seconds(5)))]),
            ScriptedLookupService(.openLibrary, [.success([record("Der Zauberberg", isbn: zauberbergISBN, source: .openLibrary)])]),
        ])
        await #expect(throws: CompletionStep.Interruption.rateLimited(.dnb, retryAfter: .seconds(5))) {
            try await CompletionStep.complete(bookID: book.id, options: CompletionOptions(), lookup: lookup, library: t.library)
        }
        #expect(book.publisher == nil)
    }
}

/// Collects the sleeps a runner asks for, without waiting.
final class SleepLog: @unchecked Sendable {
    private let lock = NSLock()
    private var log: [Duration] = []
    var durations: [Duration] { lock.withLock { log } }
    func add(_ duration: Duration) { lock.withLock { log.append(duration) } }
}

@MainActor
struct CompletionRunnerTests {
    private func runner(
        _ t: TestLibrary, services: @escaping () -> [any BookLookupService], store: MemoryCompletionStore = MemoryCompletionStore(),
        sleeps: SleepLog = SleepLog(), now: Date = Date(timeIntervalSince1970: 1_800_000_000)
    ) -> CompletionRunner {
        CompletionRunner(
            context: t.context, lookup: { BookLookup(services: services()) }, store: store,
            sleep: { duration in sleeps.add(duration); await Task.yield() }, now: { now }
        )
    }

    private func finish(_ runner: CompletionRunner) async {
        for _ in 0..<500 where runner.run?.isFinished != true {
            try? await Task.sleep(for: .milliseconds(5))
        }
    }

    @Test func aRunGoesThroughTheListInOrderAndCounts() async throws {
        let t = try TestLibrary()
        let collection = try t.library.createCollection(named: "Read in 2026")
        try t.add("Der Zauberberg", by: ["Thomas Mann"], isbn: zauberbergISBN, collections: [collection.id])
        try t.add("Notizbuch", collections: [collection.id])
        let service = ScriptedLookupService(.dnb, [.success([record("Der Zauberberg", isbn: zauberbergISBN)])])
        let store = MemoryCompletionStore()
        let runner = runner(t, services: { [service] }, store: store)
        try runner.start(.list(.collection(collection.id)), options: CompletionOptions(covers: false, synopses: false))
        await finish(runner)
        let run = try #require(runner.run)
        #expect(run.name == "Read in 2026" && run.total == 2 && run.next == 2)
        #expect(run.filled == 1 && run.notFound.map(\.title) == ["Notizbuch"])
        #expect(store.run?.isFinished == true)
        #expect(throws: CompletionError.alreadyRunning) {
            try runner.start(.list(.all), options: CompletionOptions())
        }
        runner.done()
        #expect(runner.run == nil && store.run == nil)
    }

    @Test func aDeletedBookIsLeftOut() async throws {
        let t = try TestLibrary()
        let book = try t.add("Der Zauberberg", by: ["Thomas Mann"], isbn: zauberbergISBN)
        let store = MemoryCompletionStore(run: CompletionRun(
            target: .list(.all), name: "All Books", options: CompletionOptions(), bookIDs: [UUID(), book.id], startedAt: .now
        ))
        let service = ScriptedLookupService(.dnb, [.success([record("Der Zauberberg", isbn: zauberbergISBN)])])
        let runner = runner(t, services: { [service] }, store: store)
        runner.restore()
        await finish(runner)
        let run = try #require(runner.run)
        #expect(run.next == 2 && run.filled == 1 && run.nothingMissing == 0 && run.notFound.isEmpty)
    }

    @Test func aRateLimitWaitsAndRedoesTheBook() async throws {
        let t = try TestLibrary()
        try t.add("Der Zauberberg", by: ["Thomas Mann"], isbn: zauberbergISBN)
        let service = ScriptedLookupService(.dnb, [
            .failure(.rateLimited(.dnb, retryAfter: .seconds(40))),
            .failure(.rateLimited(.dnb, retryAfter: nil)),
            .success([record("Der Zauberberg", isbn: zauberbergISBN)]),
        ])
        let sleeps = SleepLog()
        let runner = runner(t, services: { [service] }, sleeps: sleeps)
        try runner.start(.list(.all), options: CompletionOptions(covers: false, synopses: false))
        await finish(runner)
        #expect(sleeps.durations == [.seconds(40), .seconds(60)])
        #expect(runner.run?.filled == 1)
    }

    @Test func theQuotaLeavesGoogleOutForTheDay() async throws {
        let t = try TestLibrary()
        try t.add("Der Zauberberg", by: ["Thomas Mann"], isbn: zauberbergISBN)
        let google = ScriptedLookupService(.googleBooks, [.failure(.quotaExhausted(.googleBooks))])
        let dnb = ScriptedLookupService(.dnb, [.success([record("Der Zauberberg", isbn: zauberbergISBN)])])
        let runner = runner(t, services: { [google, dnb] })
        try runner.start(.list(.all), options: CompletionOptions(covers: false, synopses: false))
        await finish(runner)
        #expect(google.searches == 1)
        #expect(runner.run?.filled == 1 && runner.run?.googleUnavailableDay != nil)
    }

    @Test func offlineRetriesAfterThirtySeconds() async throws {
        let t = try TestLibrary()
        try t.add("Der Zauberberg", by: ["Thomas Mann"], isbn: zauberbergISBN)
        let service = ScriptedLookupService(.dnb, [
            .failure(.unreachable(.dnb)), .success([record("Der Zauberberg", isbn: zauberbergISBN)]),
        ])
        let sleeps = SleepLog()
        let runner = runner(t, services: { [service] }, sleeps: sleeps)
        try runner.start(.list(.all), options: CompletionOptions(covers: false, synopses: false))
        await finish(runner)
        #expect(sleeps.durations == [.seconds(30)])
        #expect(runner.run?.filled == 1)
    }

    @Test func pauseResumeAndStop() async throws {
        let t = try TestLibrary()
        let store = MemoryCompletionStore()
        let runner = runner(t, services: { [] }, store: store)
        try t.add("A", by: ["X"])
        try runner.start(.list(.all), options: CompletionOptions())
        runner.pause()
        #expect(runner.run?.paused == true && store.run?.paused == true && !runner.isActive)
        runner.resume()
        #expect(runner.isActive)
        runner.stop()
        #expect(runner.run?.stopped == true && runner.run?.isFinished == true)
    }

    @Test func aSavedRunContinuesAtTheNextBook() async throws {
        let t = try TestLibrary()
        let first = try t.add("Der Zauberberg", by: ["Thomas Mann"], isbn: zauberbergISBN)
        let second = try t.add("Buddenbrooks", by: ["Thomas Mann"], isbn: buddenbrooksISBN)
        var kept = CompletionRun(
            target: .list(.all), name: "All Books", options: CompletionOptions(covers: false, synopses: false),
            bookIDs: [first.id, second.id], startedAt: .now
        )
        kept.next = 1
        let service = ScriptedLookupService(.dnb, [.success([record("Buddenbrooks", isbn: buddenbrooksISBN, year: 1901)])])
        let runner = runner(t, services: { [service] }, store: MemoryCompletionStore(run: kept))
        runner.restore()
        await finish(runner)
        #expect(service.searches == 1)
        #expect(second.year == 1901 && first.publisher == nil)
    }

    @Test func resolvingABookRemovesItFromTheLists() async throws {
        let t = try TestLibrary()
        let book = try t.add("Notizbuch")
        let runner = runner(t, services: { [ScriptedLookupService(.dnb, [.success([])])] })
        try runner.start(.list(.all), options: CompletionOptions())
        await finish(runner)
        #expect(runner.run?.notFound.count == 1)
        runner.resolved(book.id)
        #expect(runner.run?.notFound.isEmpty == true)
    }
}

struct CompletionTransportTests {
    @Test func retryAfterInSecondsAndAsADate() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(HTTPResponse.retryAfter("120", now: now) == .seconds(120))
        #expect(HTTPResponse.retryAfter("Fri, 15 Jan 2027 08:00:30 GMT", now: Date(timeIntervalSince1970: 1_800_000_000)) != nil)
        #expect(HTTPResponse.retryAfter("soon", now: now) == nil)
        #expect(HTTPResponse.retryAfter(nil, now: now) == nil)
    }

    @Test func googlesDailyQuotaIsNotARejectedKey() {
        let daily = Data(#"{"error":{"code":429,"message":"Quota exceeded for quota metric 'Queries' and limit 'Queries per day' of service 'books.googleapis.com'","errors":[{"reason":"rateLimitExceeded"}]}}"#.utf8)
        let minute = Data(#"{"error":{"code":429,"message":"Quota exceeded for quota metric 'Queries' and limit 'Queries per minute per user'"}}"#.utf8)
        #expect(GoogleBooksService.failure(status: 429, body: daily) == .quotaExhausted(.googleBooks))
        #expect(GoogleBooksService.failure(status: 429, body: minute, retryAfter: .seconds(9)) == .rateLimited(.googleBooks, retryAfter: .seconds(9)))
        #expect(GoogleBooksService.failure(status: 401, body: Data()) == .keyRejected(.googleBooks))
        #expect(GoogleBooksKeyState.works.after(.failed(.googleBooks, .quotaExhausted(.googleBooks))) == .works)
    }

    @Test func aPacedClientSpacesRequestsToOneHost() async throws {
        let base = FakeHTTPClient { _ in (Data(), 200) }
        let paced = PacedHTTPClient(base: base, interval: .milliseconds(200))
        let url = try #require(URL(string: "https://openlibrary.org/search.json"))
        let other = try #require(URL(string: "https://covers.openlibrary.org/b/id/1-L.jpg"))
        let clock = ContinuousClock()
        let start = clock.now
        _ = try await paced.get(url, timeout: 5)
        _ = try await paced.get(other, timeout: 5)
        #expect(clock.now - start < .milliseconds(150))
        _ = try await paced.get(url, timeout: 5)
        #expect(clock.now - start >= .milliseconds(190))
    }

    @Test func aRateLimitedSourceIsSkippedByComplete() async throws {
        let lookup = BookLookup(services: [
            ScriptedLookupService(.dnb, [.failure(.rateLimited(.dnb, retryAfter: nil))]),
            ScriptedLookupService(.openLibrary, [.success([record("Der Zauberberg", isbn: zauberbergISBN, source: .openLibrary)])]),
        ])
        guard case .valid(let isbn) = ISBN.parse(zauberbergISBN) else { Issue.record("ISBN"); return }
        let outcome = try await lookup.run(.isbn(isbn, display: zauberbergISBN), preferredLanguage: nil) { _ in }
        guard case .single(let found) = outcome else { Issue.record("no match"); return }
        #expect(found.source == .openLibrary)
    }

    @Test func theMessages() {
        let en = CompletionMessages(locale: Locale(identifier: "en_GB"))
        #expect(en.duration(seconds: 40) == "40 seconds")
        #expect(en.duration(seconds: 69) == "2 minutes")
        var run = CompletionRun(target: .list(.all), name: "All Books", options: CompletionOptions(), bookIDs: [UUID(), UUID()], startedAt: .now)
        #expect(en.sidebarLine(run, notice: nil) == "Completing books · 0 of 2")
        run.paused = true
        #expect(en.sidebarLine(run, notice: nil) == "Completing books · paused")
        run.paused = false
        run.next = 2
        run.filled = 1
        run.finishedAt = .now
        run.needsChoice = [CompletionItem(bookID: UUID(), title: "X", editions: 3)]
        #expect(en.sidebarLine(run, notice: nil) == "Completed 2 books · 1 need a choice")
    }
}
