import Foundation

/// Spaces the requests to each host of a book source: each starts at least
/// `interval` after the one before to the same host, however many callers
/// (the editor, the agents, Complete Books) ask at once. Covers usually come
/// from another host than the search, so Complete is barely slowed. Open Library allows 1 request per second
/// without a contact in the User-Agent; the others get the same pace, which
/// keeps a long run polite without slowing a single Complete noticeably.
public actor PacedHTTPClient: HTTPClient {
    public static let defaultInterval: Duration = .seconds(1)

    private let base: any HTTPClient
    private let interval: Duration
    /// When the next request to each host may start.
    private var nextStart: [String: ContinuousClock.Instant] = [:]
    private let clock = ContinuousClock()

    public init(base: any HTTPClient = URLSessionHTTPClient(), interval: Duration = defaultInterval) {
        self.base = base
        self.interval = interval
    }

    /// Reserves the next slot before waiting, so callers queue in order.
    private func reserve(_ url: URL) -> Duration {
        let host = url.host() ?? ""
        let now = clock.now
        let start = max(now, nextStart[host] ?? now)
        nextStart[host] = start + interval
        return start - now
    }

    private func waitForSlot(_ url: URL) async throws {
        let wait = reserve(url)
        if wait > .zero { try await clock.sleep(for: wait) }
    }

    public func get(_ url: URL, headers: [String: String], timeout: TimeInterval) async throws -> (Data, Int) {
        try await waitForSlot(url)
        return try await base.get(url, headers: headers, timeout: timeout)
    }

    public func fetch(_ url: URL, headers: [String: String], timeout: TimeInterval) async throws -> HTTPResponse {
        try await waitForSlot(url)
        return try await base.fetch(url, headers: headers, timeout: timeout)
    }
}
