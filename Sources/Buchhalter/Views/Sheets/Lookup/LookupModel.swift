import SwiftUI
import BuchhalterCore

/// The lookup state of one Add or Edit Book sheet: what is running, which hint
/// or banner shows, and the edition list while the user chooses. It never
/// writes to the store and holds no model objects; the sheet's draft is the
/// only thing it changes, through a binding.
///
/// Every await point checks the `generation`, so a stopped or replaced lookup
/// never writes late.
@Observable
final class LookupModel {
    enum Phase: Equatable {
        case idle
        case running(LookupQuery, LookupSource)
        case noMatch(LookupQuery)
        /// Every source asked failed; carries the sources asked.
        case unreachable(LookupQuery, [LookupSource])
    }

    private(set) var phase: Phase = .idle
    /// What the last lookup did to the draft: drives the banner, notes and highlights.
    private(set) var result: LookupResult?
    /// The matches to choose from. Setting it presents the picker.
    private(set) var editions: EditionList?
    /// The query behind `editions`, for the picker's headline.
    private(set) var query: LookupQuery?

    private var task: Task<Void, Never>?
    private var generation = UUID()
    /// Set while a picked edition's cover and synopsis load: Stop still fills
    /// the sheet with the edition, without them.
    private var fillPicked: (() -> Void)?

    var isRunning: Bool {
        if case .running = phase { true } else { false }
    }

    // MARK: Start and stop

    /// Starts a lookup. A running one is replaced and the old banner and notes are cleared.
    func start(_ query: LookupQuery, draft: Binding<BookDraft>, using lookup: BookLookup, library: Library) {
        cancelTask()
        result = nil
        editions = nil
        self.query = query
        phase = .running(query, lookup.sources.first ?? .dnb)
        let generation = generation
        task = Task {
            do {
                let outcome = try await lookup.run(
                    query, preferredLanguage: draft.wrappedValue.language
                ) { [weak self] event in
                    // The status line names the source being asked right now.
                    guard case .asking(let source) = event, let self, self.generation == generation else { return }
                    self.phase = .running(query, source)
                }
                guard self.generation == generation else { return }
                switch outcome {
                case .none:
                    phase = .noMatch(query)
                case .several(let list):
                    phase = .idle
                    editions = list
                case .single(let record):
                    await fill(from: record, queries: [query], draft: draft, using: lookup, library: library, generation: generation)
                }
            } catch let error as LookupError {
                guard self.generation == generation else { return }
                if case .noSourceReached(let sources) = error { phase = .unreachable(query, sources) }
            } catch {
                // Cancelled: `stop()` already reset the state.
            }
        }
    }

    /// The user picked an edition: download its cover and fill the sheet.
    func choose(_ record: LookupRecord, draft: Binding<BookDraft>, using lookup: BookLookup, library: Library) {
        guard let query else { return }
        editions = nil
        phase = .running(query, record.source)
        let generation = generation
        task = Task {
            await fill(from: record, queries: [query], draft: draft, using: lookup, library: library, generation: generation)
        }
    }

    /// The book search's edition: its cover and synopsis are fetched and the
    /// blank draft filled, as after Complete.
    func take(_ record: LookupRecord, draft: Binding<BookDraft>, using lookup: BookLookup, library: Library) {
        cancelTask()
        result = nil
        editions = nil
        var found = BookDraft()
        found.title = record.title
        found.isbnText = record.isbnDisplay ?? record.isbn13s.first ?? ""
        found.authors = record.authors.map {
            AuthorDraft(name: $0.name, sortName: $0.sortName ?? AuthorName.guessSortName($0.name))
        }
        let queries = LookupQuery.coverQueries(for: found)
        let query = queries.first ?? .text(record.title)
        self.query = query
        phase = .running(query, record.source)
        let generation = generation
        let finish: (Data?, Synopsis?) -> Void = { [weak self] cover, synopsis in
            self?.merge(record, cover: cover, synopsis: synopsis, into: draft, library: library)
        }
        fillPicked = { finish(nil, nil) }
        task = Task {
            let (cover, synopsis) = await downloads(for: record, queries: queries, language: record.language, using: lookup)
            guard self.generation == generation, !Task.isCancelled else { return }
            fillPicked = nil
            finish(cover, synopsis)
        }
    }

    /// The picker was cancelled: nothing changes.
    func cancelEditions() {
        editions = nil
        phase = .idle
    }

    /// Ends a running lookup without changing anything, except that a picked
    /// edition is filled in as far as it is known. A late answer is dropped.
    func stop() {
        let pending = fillPicked
        cancelTask()
        editions = nil
        phase = .idle
        pending?()
    }

    private func cancelTask() {
        task?.cancel()
        task = nil
        generation = UUID()
        fillPicked = nil
    }

    /// Downloads the cover and finds the synopsis at the same time, then
    /// merges against the draft as it is now, so values typed during the
    /// lookup count as the user's and win. The synopsis search starts with the
    /// record's own text and asks the other sources only when that is missing
    /// or in another language than the book's; it never fails the lookup.
    private func fill(
        from record: LookupRecord, queries: [LookupQuery], draft: Binding<BookDraft>, using lookup: BookLookup,
        library: Library, generation: UUID
    ) async {
        let language = record.language ?? draft.wrappedValue.language
        let (cover, synopsis) = await downloads(for: record, queries: queries, language: language, using: lookup)
        guard self.generation == generation, !Task.isCancelled else { return }
        merge(record, cover: cover, synopsis: synopsis, into: draft, library: library)
    }

    private func downloads(
        for record: LookupRecord, queries: [LookupQuery], language: String?, using lookup: BookLookup
    ) async -> (Data?, Synopsis?) {
        async let cover = lookup.cover(for: record)
        async let found = try? lookup.findSynopsis(queries, first: record, bookLanguage: language)
        let (data, synopsis) = await (cover, found)
        return (data, synopsis ?? nil)
    }

    private func merge(
        _ record: LookupRecord, cover: Data?, synopsis: Synopsis?, into draft: Binding<BookDraft>, library: Library
    ) {
        let authors = library.lookupAuthors(record.authors)
        let merged = LookupResult.merge(
            record, authors: authors, cover: cover, synopsis: synopsis, into: draft.wrappedValue
        )
        draft.wrappedValue = merged.draft
        result = merged.result
        phase = .idle
    }

    // MARK: After filling

    /// Takes over a lookup that ran elsewhere (the iOS scan card), so the
    /// banner, highlights and notes show as if Complete had filled the sheet.
    func adopt(_ result: LookupResult?) {
        self.result = result
        phase = .idle
    }

    /// The hints go away when the user changes the title, the authors or the
    /// ISBN. The banner and the notes stay.
    func clearHint() {
        switch phase {
        case .noMatch, .unreachable: phase = .idle
        case .idle, .running: break
        }
    }

    /// "Use" next to a differing field.
    func use(_ field: LookupField, draft: inout BookDraft) {
        guard var current = result else { return }
        draft = current.use(field, on: draft)
        result = current
    }

    /// The banner's Undo: every filled or used field goes back, and the banner, notes and highlights go away.
    func undo(draft: inout BookDraft) {
        guard let current = result else { return }
        draft = current.undo(on: draft)
        result = nil
    }
}
