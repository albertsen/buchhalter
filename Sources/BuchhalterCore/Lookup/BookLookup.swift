import Foundation

/// What the sheet does with a finished lookup.
public enum LookupOutcome: Sendable {
    /// Exactly one book matches: fill the sheet at once.
    case single(LookupRecord)
    /// Several match: the user chooses an edition.
    case several(EditionList)
    /// No source found a match.
    case none
}

/// The matches of a lookup, ready for the "Choose an edition" sheet.
public struct EditionList: Equatable, Sendable {
    public var source: LookupSource
    /// Ordered: the draft's language first, then newest first.
    public var records: [LookupRecord]
    /// The service's own total, before the match filter.
    public var totalCount: Int

    public init(source: LookupSource, records: [LookupRecord], totalCount: Int) {
        self.source = source
        self.records = records
        self.totalCount = totalCount
    }

    /// The service returned as many records as it ever does (100), so older ones may be missing.
    public var isTruncated: Bool { source.maximumListedRecords.map { totalCount > $0 } ?? false }
}

/// What happened to one source during a lookup, in the order it happened.
public enum LookupEvent: Equatable, Sendable {
    /// The source is about to be asked, so a status line can name it.
    case asking(LookupSource)
    /// The source answered, with matches or without.
    case answered(LookupSource)
    /// The source could not be asked or refused the key.
    case failed(LookupSource, LookupError)
}

/// Runs the sources the user turned on, in the user's order, and says what the
/// sheet must do. A source that cannot be reached is skipped and the next one
/// is asked; only when every source asked has failed does the lookup fail. It
/// touches neither the library nor the draft; the sheet applies the outcome.
public struct BookLookup: Sendable {
    public typealias Observer = @MainActor @Sendable (LookupEvent) -> Void

    /// The active services, in the order they are asked.
    public var services: [any BookLookupService]
    /// Hears every event of every call, so the app can follow a source's
    /// health (a rejected key) without each caller forwarding it.
    public var observer: Observer?

    public init(services: [any BookLookupService], observer: Observer? = nil) {
        self.services = services
        self.observer = observer
    }

    public static let live = BookLookup(services: [DNBService(), OpenLibraryService()])

    public var sources: [LookupSource] { services.map(\.source) }
    public var isEmpty: Bool { services.isEmpty }

    private func emit(_ event: LookupEvent, _ onEvent: @MainActor @Sendable (LookupEvent) -> Void) async {
        await onEvent(event)
        if let observer { await observer(event) }
    }

    /// - Parameter onEvent: called on the main actor for each source asked and
    ///   what came of it, so the status line can name the source.
    /// - Throws: `LookupError.noSourceReached` when every source asked failed,
    ///   and `CancellationError` when the task is cancelled.
    @concurrent
    public func run(
        _ query: LookupQuery, preferredLanguage: String?,
        onEvent: @MainActor @Sendable (LookupEvent) -> Void
    ) async throws -> LookupOutcome {
        var asked: [LookupSource] = []
        var answered = false
        for service in services {
            asked.append(service.source)
            await emit(.asking(service.source), onEvent)
            let response: LookupResponse
            do {
                response = try await service.search(query)
            } catch let error as LookupError {
                await emit(.failed(service.source, error), onEvent)
                continue
            }
            try Task.checkCancellation()
            answered = true
            await emit(.answered(service.source), onEvent)
            let matches = LookupMatching.matches(response.records, for: query)
            switch matches.count {
            case 0: continue
            case 1: return .single(matches[0])
            default:
                let ordered = LookupMatching.ordered(matches, preferredLanguage: preferredLanguage)
                return .several(EditionList(source: service.source, records: ordered, totalCount: response.totalCount))
            }
        }
        if !answered, !asked.isEmpty { throw LookupError.noSourceReached(asked) }
        return .none
    }

    /// The book search: asks every service at once and gives all their
    /// editions, grouped by source in the services' order, each group with the
    /// titles that match the words first, then newest first. Nothing is merged, so an edition that two sources have is listed
    /// once for each.
    ///
    /// - Throws: `LookupError.noSourceReached` when every service failed, and
    ///   `CancellationError`.
    @concurrent
    public func search(_ query: LookupQuery) async throws -> BookSearchResults {
        let answers = await withTaskGroup(of: (Int, [LookupRecord]?).self) { group in
            for (index, service) in services.enumerated() {
                group.addTask {
                    await emit(.asking(service.source), { _ in })
                    do {
                        let response = try await service.search(query)
                        await emit(.answered(service.source), { _ in })
                        return (index, LookupMatching.matches(response.records, for: query))
                    } catch let error as LookupError {
                        await emit(.failed(service.source, error), { _ in })
                        return (index, nil)
                    } catch {
                        return (index, nil)
                    }
                }
            }
            var answers = [[LookupRecord]?](repeating: nil, count: services.count)
            for await (index, records) in group { answers[index] = records }
            return answers
        }
        try Task.checkCancellation()
        let failed = zip(sources, answers).compactMap { source, records in records == nil ? source : nil }
        if !services.isEmpty, failed.count == services.count { throw LookupError.noSourceReached(sources) }
        let records = answers.compactMap { $0 }.flatMap { LookupMatching.ordered($0, searching: query) }
        return BookSearchResults(records: records, failed: failed, asked: sources, query: query)
    }

    /// The large cover of a record, downscaled like any stored cover. Nil on
    /// any failure; a missing cover is normal.
    @concurrent
    public func cover(for record: LookupRecord) async -> Data? {
        guard let reference = record.cover, let data = await coverData(for: record, reference, .large) else { return nil }
        return try? await CoverImage.normalize(data)
    }

    /// Find Cover in the detail's cover menu: the first cover any source has
    /// for the book. The queries run in order (see `LookupQuery.coverQueries`);
    /// for each, every source is asked in the user's order, and a source's
    /// edition covers are tried before its work covers. Unlike `run`, a source
    /// without a cover falls through to the next, because only the image is
    /// used: an Open Library cover for a German book is fine. A source that
    /// cannot be reached is skipped. At most `maximumCandidates` matching
    /// editions per source and query; a cover is downloaded only once.
    ///
    /// - Returns: the normalized cover, or nil when no source has one.
    /// - Throws: `LookupError.noSourceReached` when no source answered any
    ///   query, and `CancellationError`.
    @concurrent
    public func findCover(
        _ queries: [LookupQuery], preferredLanguage: String?,
        onEvent: @MainActor @Sendable (LookupEvent) -> Void = { _ in }
    ) async throws -> Data? {
        var asked: [LookupSource] = []
        var reached = false
        var tried = Set<String>()
        for query in queries {
            for service in services {
                if !asked.contains(service.source) { asked.append(service.source) }
                await emit(.asking(service.source), onEvent)
                let response: LookupResponse
                do {
                    response = try await service.search(query)
                    reached = true
                } catch let error as LookupError {
                    await emit(.failed(service.source, error), onEvent)
                    continue
                }
                try Task.checkCancellation()
                await emit(.answered(service.source), onEvent)
                let candidates = LookupMatching.ordered(
                    LookupMatching.matches(response.records, for: query), preferredLanguage: preferredLanguage
                ).prefix(Self.maximumCandidates)
                let references = candidates.compactMap(\.cover) + candidates.compactMap(\.workCover)
                for reference in references where tried.insert(String(describing: reference)).inserted {
                    if let data = await service.coverData(for: reference, size: .large),
                       let normalized = try? await CoverImage.normalize(data) {
                        return normalized
                    }
                    try Task.checkCancellation()
                }
            }
        }
        if !reached, !asked.isEmpty { throw LookupError.noSourceReached(asked) }
        return nil
    }

    /// Editions tried per source by `findCover`.
    public static let maximumCandidates = 5

    /// Complete and Find Synopsis: a synopsis in the book's language if any
    /// source has one. `first` (the record Complete used) is tried before
    /// anything else; then the queries run in order, each against every
    /// source in the user's order, with at most `maximumSynopsisCandidates`
    /// matching editions per source. The first text in the book's language
    /// returns at once; the first in another or an unknown language is kept
    /// and returned only when nothing better turns up (`SynopsisChoice`).
    ///
    /// - Throws: `LookupError.noSourceReached` when queries were asked, no
    ///   source answered and `first` gave nothing; `CancellationError`.
    @concurrent
    public func findSynopsis(
        _ queries: [LookupQuery], first: LookupRecord? = nil, bookLanguage: String?
    ) async throws -> Synopsis? {
        var choice = SynopsisChoice(bookLanguage: bookLanguage)
        var tried = Set<String>()
        if let first, let service = services.first(where: { $0.source == first.source }) {
            tried.insert(first.id)
            if let synopsis = await synopsis(of: first, from: service),
               choice.offer(synopsis, language: first.synopsisLanguage) {
                return choice.best
            }
            try Task.checkCancellation()
        }
        var asked = false
        var reached = false
        for query in queries {
            for service in services {
                asked = true
                let response: LookupResponse
                do {
                    response = try await service.search(query)
                    reached = true
                } catch is LookupError {
                    continue
                }
                try Task.checkCancellation()
                let candidates = LookupMatching.ordered(
                    LookupMatching.matches(response.records, for: query), preferredLanguage: bookLanguage
                ).prefix(Self.maximumSynopsisCandidates)
                for record in candidates where record.synopsis != nil && tried.insert(record.id).inserted {
                    if let synopsis = await synopsis(of: record, from: service),
                       choice.offer(synopsis, language: record.synopsisLanguage) {
                        return choice.best
                    }
                    try Task.checkCancellation()
                }
            }
        }
        if asked, !reached, choice.best == nil, first == nil { throw LookupError.noSourceReached(sources) }
        return choice.best
    }

    /// Editions tried per source and query by `findSynopsis`.
    public static let maximumSynopsisCandidates = 3

    private func synopsis(of record: LookupRecord, from service: any BookLookupService) async -> Synopsis? {
        guard let reference = record.synopsis, let text = await service.synopsis(for: reference),
              !text.isEmpty else { return nil }
        return Synopsis(text: text, source: record.source)
    }

    /// A small cover for a row of the edition list.
    @concurrent
    public func thumbnail(for record: LookupRecord) async -> Data? {
        guard let reference = record.cover else { return nil }
        return await coverData(for: record, reference, .small)
    }

    private func coverData(for record: LookupRecord, _ reference: CoverReference, _ size: CoverSize) async -> Data? {
        guard let service = services.first(where: { $0.source == record.source }) else { return nil }
        return await service.coverData(for: reference, size: size)
    }
}

/// How the book search lists what it found.
public enum BookSearchOrder: String, Sendable, CaseIterable {
    /// One section per source.
    case source
    /// One list of all sources.
    case newest
}

/// What the book search found.
public struct BookSearchResults: Equatable, Sendable {
    /// One source's editions.
    public struct SourceGroup: Identifiable, Equatable, Sendable {
        public var source: LookupSource
        public var records: [LookupRecord]
        public var id: LookupSource { source }
    }

    /// Every source's editions, one source after the other.
    public var records: [LookupRecord]
    /// The sources that could not be asked, in the order they were chosen.
    public var failed: [LookupSource]
    /// Every source the search asked.
    public var asked: [LookupSource]
    /// What was searched, for the order of the mixed list.
    public var query: LookupQuery?

    public init(
        records: [LookupRecord], failed: [LookupSource] = [], asked: [LookupSource] = [], query: LookupQuery? = nil
    ) {
        self.records = records
        self.failed = failed
        self.asked = asked
        self.query = query
    }

    /// What the list shows: the checked sources' results, in the chosen order.
    /// Unchecking a source only hides it, so checking it again needs no search.
    public func shown(_ chosen: Set<LookupSource>, order: BookSearchOrder) -> BookSearchResults {
        var shown = self
        shown.records = records.filter { chosen.contains($0.source) }
        // Stable, so the sources keep their order within a year.
        if order == .newest { shown.records = LookupMatching.ordered(shown.records, searching: query) }
        shown.failed = failed.filter(chosen.contains)
        return shown
    }

    /// The checked sources the search didn't ask, checked only afterwards.
    public func unsearched(_ chosen: [LookupSource]) -> [LookupSource] {
        chosen.filter { !asked.contains($0) }
    }

    /// The records by source, for the list's sections. A source that found
    /// nothing has none.
    public var groups: [SourceGroup] {
        records.reduce(into: []) { groups, record in
            if groups.last?.source == record.source {
                groups[groups.count - 1].records.append(record)
            } else {
                groups.append(SourceGroup(source: record.source, records: [record]))
            }
        }
    }
}

/// The language rule of `findSynopsis`: a text in the book's language wins at
/// once; otherwise the first text found is kept. A book without a language
/// takes the first text.
public struct SynopsisChoice: Sendable {
    public let bookLanguage: String?
    public private(set) var best: Synopsis?

    public init(bookLanguage: String?) {
        self.bookLanguage = bookLanguage
    }

    /// Returns true when the search can stop.
    public mutating func offer(_ synopsis: Synopsis, language: String?) -> Bool {
        if bookLanguage == nil || language == bookLanguage {
            best = synopsis
            return true
        }
        if best == nil { best = synopsis }
        return false
    }
}
