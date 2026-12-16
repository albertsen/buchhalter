import SwiftUI
import BuchhalterCore

/// The state of one book search: what is running, what it found, and the
/// small covers of its rows. Every await point checks the `generation`, so a
/// stopped or replaced search never writes late.
@Observable
final class BookSearchModel {
    enum Phase: Equatable {
        case idle
        /// Carries the sources asked, for the status line.
        case searching([LookupSource])
        case results(BookSearchResults)
        /// Every source asked failed.
        case unreachable
    }

    private(set) var phase: Phase = .idle
    private(set) var thumbnails: [LookupRecord.ID: Data] = [:]
    /// The lookup that found the results. Their covers and synopses come from
    /// it, also from a source that is off in Settings but was checked here.
    private(set) var lookup: BookLookup?

    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var generation = UUID()

    var records: [LookupRecord] {
        if case .results(let results) = phase { results.records } else { [] }
    }

    func search(_ query: LookupQuery, using lookup: BookLookup) {
        stop()
        self.lookup = lookup
        phase = .searching(lookup.sources)
        let generation = generation
        task = Task {
            do {
                let results = try await lookup.search(query)
                guard self.generation == generation else { return }
                phase = .results(results)
            } catch is LookupError {
                guard self.generation == generation else { return }
                phase = .unreachable
            } catch {
                // Cancelled: `stop()` already reset the state.
            }
        }
    }

    /// Ends the search and leaves the sheet as before it.
    func stop() {
        task?.cancel()
        task = nil
        generation = UUID()
        phase = .idle
    }

    /// A row's cover, fetched when the row appears and kept for the sheet's life.
    func loadThumbnail(for record: LookupRecord) async {
        guard thumbnails[record.id] == nil, record.cover != nil, let lookup else { return }
        if let data = await lookup.thumbnail(for: record) { thumbnails[record.id] = data }
    }
}
