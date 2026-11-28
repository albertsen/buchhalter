import Foundation
import Observation
import SwiftData

public enum CompletionError: Error, Equatable {
    /// A run is going on, paused or waiting for Done.
    case alreadyRunning
    /// The list has no books, or none of the parts is checked.
    case nothingToDo
}

/// Runs Complete Books in the background: one book at a time, waiting when a
/// source asks to, leaving Google Books out for the day once its quota is
/// used up, retrying while offline, and keeping its state in a store after
/// every book so the next launch goes on where it stopped. The app, the
/// sidebar line and the agents share one instance.
@MainActor
@Observable
public final class CompletionRunner {
    /// While a source asks to slow down, or no source can be reached.
    public enum Notice: Equatable, Sendable {
        case waiting(LookupSource, until: Date)
        case offline
    }

    /// The pace the time left assumes: a search, a cover and a synopsis per
    /// book, each source at most one request a second.
    public nonisolated static let secondsPerBook = 3
    static let defaultWait: Duration = .seconds(60)
    static let offlineRetry: Duration = .seconds(30)

    public private(set) var run: CompletionRun?
    /// The book being completed now.
    public private(set) var currentTitle: String?
    public private(set) var notice: Notice?
    /// Called when the run starts or stops going on, so the app can keep App
    /// Nap from throttling it.
    @ObservationIgnored public var onActiveChange: (@MainActor (Bool) -> Void)?

    @ObservationIgnored private let library: Library
    @ObservationIgnored private let lookup: @MainActor () -> BookLookup
    @ObservationIgnored private let store: any CompletionStore
    @ObservationIgnored private let sleep: @Sendable (Duration) async throws -> Void
    @ObservationIgnored private let now: @Sendable () -> Date
    @ObservationIgnored private let calendar: Calendar
    @ObservationIgnored private var task: Task<Void, Never>?

    /// - Parameter context: the main context. Writes go through a `Library`
    ///   without an undo manager: a run is no undo step.
    public init(
        context: ModelContext,
        lookup: @escaping @MainActor () -> BookLookup,
        store: any CompletionStore,
        sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
        now: @escaping @Sendable () -> Date = { Date.now },
        calendar: Calendar = .current
    ) {
        library = Library(context: context, undoManager: nil)
        self.lookup = lookup
        self.store = store
        self.sleep = sleep
        self.now = now
        self.calendar = calendar
    }

    // MARK: State

    /// Going on: started, not paused, not over.
    public var isActive: Bool { run?.isRunning ?? false }

    /// Google Books' quota ran out today and the run goes on without it.
    public var googleQuotaUsedUp: Bool {
        guard let run, run.isRunning, let day = run.googleUnavailableDay else { return false }
        return calendar.isDate(day, inSameDayAs: now())
    }

    /// The seconds left at the estimated pace.
    public var secondsLeft: Int {
        guard let run else { return 0 }
        return max(0, run.total - run.next) * Self.secondsPerBook
    }

    // MARK: Targets

    /// The name and the books of a target, in the order the list shows them.
    /// Nil for Authors itself, an unknown collection or author.
    public func books(for target: CompletionTarget) -> (name: String, ids: [UUID])? {
        let all = library.fetchBooks()
        switch target {
        case .list(.authors):
            return nil
        case .list(let list):
            let name: String
            if case .collection(let id) = list {
                guard let collection = library.collection(withID: id) else { return nil }
                name = collection.name
            } else {
                name = list.builtInName.map { String(localized: $0) } ?? ""
            }
            let books = BookSorter.sorted(LibraryLists.books(in: list, from: all), by: library.preferences(for: list).sortLevels)
            return (name, books.map(\.id))
        case .author(let id):
            let books = AuthorIndex.books(by: id, in: all)
            guard let author = books.first?.orderedAuthors.first(where: { $0.id == id }) else { return nil }
            return (author.name, books.map(\.id))
        }
    }

    // MARK: Control

    /// Loads a run kept from the last launch; a running one goes on.
    public func restore() {
        guard run == nil, let kept = store.load() else { return }
        run = kept
        if kept.isRunning { launch() }
    }

    public func start(_ target: CompletionTarget, options: CompletionOptions) throws {
        guard run == nil else { throw CompletionError.alreadyRunning }
        guard !options.isEmpty, let (name, ids) = books(for: target), !ids.isEmpty else {
            throw CompletionError.nothingToDo
        }
        run = CompletionRun(target: target, name: name, options: options, bookIDs: ids, startedAt: now())
        persist()
        launch()
    }

    public func pause() {
        guard var current = run, current.isRunning else { return }
        halt()
        current.paused = true
        run = current
        persist()
    }

    public func resume() {
        guard var current = run, current.paused, !current.isFinished else { return }
        current.paused = false
        run = current
        persist()
        launch()
    }

    /// Ends the run; what was written stays.
    public func stop() {
        guard var current = run, !current.isFinished else { return }
        halt()
        current.paused = false
        current.stopped = true
        current.finishedAt = now()
        run = current
        persist()
    }

    /// Removes a finished run and its results.
    public func done() {
        guard run?.isFinished == true else { return }
        run = nil
        store.save(nil)
    }

    /// A book from Needs a choice or Not found was saved in Edit Book.
    public func resolved(_ bookID: UUID) {
        guard var current = run else { return }
        let before = (current.needsChoice.count, current.notFound.count)
        current.needsChoice.removeAll { $0.bookID == bookID }
        current.notFound.removeAll { $0.bookID == bookID }
        guard before != (current.needsChoice.count, current.notFound.count) else { return }
        run = current
        persist()
    }

    // MARK: The loop

    private func launch() {
        task?.cancel()
        onActiveChange?(true)
        task = Task { [weak self] in
            await self?.work()
        }
    }

    private func halt() {
        task?.cancel()
        task = nil
        currentTitle = nil
        notice = nil
        onActiveChange?(false)
    }

    private func persist() {
        store.save(run)
    }

    private func work() async {
        while !Task.isCancelled, var current = run, current.isRunning {
            guard current.next < current.total else {
                current.finishedAt = now()
                run = current
                persist()
                currentTitle = nil
                notice = nil
                onActiveChange?(false)
                return
            }
            let bookID = current.bookIDs[current.next]
            let active = activeLookup(for: current)
            if active.isEmpty {
                // Google alone was on and is out for today; or every source is off.
                let goesOn = googleWasOnlySource(current)
                    ? await wait(untilTomorrow(), notice: .waiting(.googleBooks, until: tomorrow()))
                    : await wait(Self.offlineRetry, notice: .offline)
                if !goesOn { return }
                continue
            }
            currentTitle = library.book(withID: bookID)?.title
            do {
                let result = try await CompletionStep.complete(
                    bookID: bookID, options: current.options, lookup: active, library: library
                )
                guard !Task.isCancelled, var latest = run else { return }
                record(result, bookID: bookID, in: &latest)
                latest.next += 1
                run = latest
                notice = nil
                persist()
            } catch let interruption as CompletionStep.Interruption {
                switch interruption {
                case .rateLimited(let source, let retryAfter):
                    let duration = retryAfter ?? Self.defaultWait
                    let until = now().addingTimeInterval(Self.seconds(duration))
                    if !(await wait(duration, notice: .waiting(source, until: until))) { return }
                case .quotaExhausted:
                    guard var latest = run else { return }
                    latest.googleUnavailableDay = calendar.startOfDay(for: now())
                    run = latest
                    persist()
                case .offline:
                    if !(await wait(Self.offlineRetry, notice: .offline)) { return }
                }
            } catch {
                // Cancelled, or the book could not be saved: it is tried again
                // at the next resume or launch.
                return
            }
        }
    }

    /// Sleeps with a notice; false when the run was paused or stopped meanwhile.
    private func wait(_ duration: Duration, notice: Notice) async -> Bool {
        self.notice = notice
        do {
            try await sleep(duration)
        } catch {
            return false
        }
        self.notice = nil
        return !Task.isCancelled
    }

    private func record(_ result: CompletionStep.Result, bookID: UUID, in run: inout CompletionRun) {
        let title = library.book(withID: bookID)?.title ?? ""
        switch result {
        case .filled: run.filled += 1
        case .nothingMissing: run.nothingMissing += 1
        case .needsChoice(let editions): run.needsChoice.append(CompletionItem(bookID: bookID, title: title, editions: editions))
        case .notFound: run.notFound.append(CompletionItem(bookID: bookID, title: title))
        case .gone: break
        }
    }

    /// The sources on in Settings now, without Google Books on the day its quota ran out.
    private func activeLookup(for run: CompletionRun) -> BookLookup {
        var current = lookup()
        if let day = run.googleUnavailableDay, calendar.isDate(day, inSameDayAs: now()) {
            current.services.removeAll { $0.source == .googleBooks }
        }
        return current
    }

    private func googleWasOnlySource(_ run: CompletionRun) -> Bool {
        lookup().sources == [.googleBooks] && run.googleUnavailableDay != nil
    }

    private func tomorrow() -> Date {
        calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now())) ?? now().addingTimeInterval(86_400)
    }

    private func untilTomorrow() -> Duration {
        .seconds(max(1, tomorrow().timeIntervalSince(now())))
    }

    private static func seconds(_ duration: Duration) -> TimeInterval {
        let (seconds, attoseconds) = duration.components
        return TimeInterval(seconds) + TimeInterval(attoseconds) / 1e18
    }
}
