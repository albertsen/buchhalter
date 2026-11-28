import Foundation

/// Completes one book of a run, like Complete in Edit Book but without a
/// sheet: it searches, fetches the cover and the synopsis for the checked
/// parts, merges, and saves the fields the options allow.
@MainActor
public enum CompletionStep {
    public enum Result: Equatable, Sendable {
        case filled
        case nothingMissing
        case needsChoice(editions: Int)
        case notFound
        /// The book was deleted before its turn.
        case gone
    }

    /// Why the book must be done again later. A source skipped for its limit
    /// must not decide the book, so a book where one happened is redone.
    public enum Interruption: Error, Equatable {
        case rateLimited(LookupSource, retryAfter: Duration?)
        case quotaExhausted(LookupSource)
        /// No source could be reached.
        case offline
    }

    /// Book data counts as missing when one of these is empty. Subtitle and
    /// original language are often rightly empty.
    static let dataMarkers: [LookupField] = [.year, .pages, .language, .publisher, .isbn]

    /// Whether "Keep them" has anything to fill on this book.
    static func hasGaps(_ draft: BookDraft, options: CompletionOptions) -> Bool {
        if options.bookData, dataMarkers.contains(where: { LookupResult.isEmpty($0, draft) }) { return true }
        if options.covers, draft.coverData == nil { return true }
        if options.synopses, LookupResult.isEmpty(.synopsis, draft) { return true }
        return false
    }

    public static func complete(
        bookID: UUID, options: CompletionOptions, lookup: BookLookup, library: Library
    ) async throws -> Result {
        guard let book = library.book(withID: bookID) else { return .gone }
        let draft = BookDraft(book: book)
        if !options.replace, !hasGaps(draft, options: options) { return .nothingMissing }
        guard let query = LookupQuery(draft: draft) else { return .notFound }

        var failures: [LookupError] = []
        let outcome: LookupOutcome
        do {
            outcome = try await lookup.run(query, preferredLanguage: draft.language) { event in
                if case .failed(_, let error) = event { failures.append(error) }
            }
        } catch is LookupError {
            try interruption(in: failures)
            throw Interruption.offline
        }
        try interruption(in: failures)

        switch outcome {
        case .none:
            return .notFound
        case .several(let list):
            return .needsChoice(editions: list.records.count)
        case .single(let record):
            let wantsCover = options.covers && (options.replace || draft.coverData == nil)
            let wantsSynopsis = options.synopses && (options.replace || LookupResult.isEmpty(.synopsis, draft))
            let language = record.language ?? draft.language
            async let coverData: Data? = wantsCover ? await lookup.cover(for: record) : nil
            async let found: Synopsis? = wantsSynopsis
                ? ((try? await lookup.findSynopsis([query], first: record, bookLanguage: language)) ?? nil) : nil
            let (cover, synopsis) = await (coverData, found)
            try Task.checkCancellation()
            // The book as it is now: edits made while the sources answered count.
            guard let current = library.book(withID: bookID) else { return .gone }
            let merged = LookupResult.merge(
                record, authors: library.lookupAuthors(record.authors), cover: cover, synopsis: synopsis,
                into: BookDraft(book: current)
            )
            var fields = merged.result.filled
            if options.replace { fields.formUnion(merged.result.offered.subtracting([.title, .authors])) }
            fields.formIntersection(options.fields)
            try library.applyLookupFields(fields, from: merged.result.proposed, to: current)
            return fields.isEmpty ? .nothingMissing : .filled
        }
    }

    /// A limit outranks a plain failure: the book waits instead of being
    /// decided by the sources that happened to answer.
    private static func interruption(in failures: [LookupError]) throws {
        for failure in failures {
            if case .rateLimited(let source, let retryAfter) = failure {
                throw Interruption.rateLimited(source, retryAfter: retryAfter)
            }
        }
        for failure in failures {
            if case .quotaExhausted(let source) = failure { throw Interruption.quotaExhausted(source) }
        }
    }
}
