import Foundation

/// The one door to the network for book lookup, so the services can be tested
/// against recorded responses.
public protocol HTTPClient: Sendable {
    /// The body and the HTTP status. Throws on transport errors; a cancelled
    /// task throws `CancellationError` or `URLError.cancelled`. `headers` carry
    /// an API key, which must never go into the URL.
    func get(_ url: URL, headers: [String: String], timeout: TimeInterval) async throws -> (Data, Int)
    /// Like `get`, with the `Retry-After` of a 429 or 503: the searches need
    /// it to wait as long as a source asks.
    func fetch(_ url: URL, headers: [String: String], timeout: TimeInterval) async throws -> HTTPResponse
}

/// A body, its status and how long the server asked to wait, if it did.
public struct HTTPResponse: Sendable {
    public var data: Data
    public var status: Int
    public var retryAfter: Duration?

    public init(data: Data, status: Int, retryAfter: Duration? = nil) {
        self.data = data
        self.status = status
        self.retryAfter = retryAfter
    }

    /// `Retry-After` is seconds or an HTTP-date (RFC 9110, 10.2.3). Nil for
    /// anything else, or a date in the past.
    public static func retryAfter(_ value: String?, now: Date = .now) -> Duration? {
        guard let value = value?.trimmingCharacters(in: .whitespaces), !value.isEmpty else { return nil }
        if let seconds = Int(value), seconds >= 0 { return .seconds(seconds) }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "GMT")
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        guard let date = formatter.date(from: value) else { return nil }
        let interval = date.timeIntervalSince(now)
        return interval > 0 ? .seconds(interval) : nil
    }
}

extension HTTPClient {
    public func get(_ url: URL, timeout: TimeInterval) async throws -> (Data, Int) {
        try await get(url, headers: [:], timeout: timeout)
    }

    /// Clients without headers (the test fakes) never ask to wait.
    public func fetch(_ url: URL, headers: [String: String], timeout: TimeInterval) async throws -> HTTPResponse {
        let (data, status) = try await get(url, headers: headers, timeout: timeout)
        return HTTPResponse(data: data, status: status)
    }

    public func fetch(_ url: URL, timeout: TimeInterval) async throws -> HTTPResponse {
        try await fetch(url, headers: [:], timeout: timeout)
    }
}

/// `URLSession` with an ephemeral configuration: no cookies and no disk
/// cache, so nothing about a lookup stays on disk. Every request names the
/// app, as Open Library asks, without a name or an email address. It never
/// logs a request or its headers.
public struct URLSessionHTTPClient: HTTPClient {
    public static let userAgent = userAgent(
        version: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
    )

    /// Without a version for `buchhalter-cli`, which has no Info.plist.
    static func userAgent(version: String?) -> String {
        let product = version.map { "Buchhalter/\($0)" } ?? "Buchhalter"
        return "\(product) (personal book app)"
    }

    private let session: URLSession

    public init() {
        session = URLSession(configuration: .ephemeral)
    }

    public func get(_ url: URL, headers: [String: String], timeout: TimeInterval) async throws -> (Data, Int) {
        let response = try await fetch(url, headers: headers, timeout: timeout)
        return (response.data, response.status)
    }

    public func fetch(_ url: URL, headers: [String: String], timeout: TimeInterval) async throws -> HTTPResponse {
        var request = URLRequest(url: url, timeoutInterval: timeout)
        for (name, value) in headers { request.setValue(value, forHTTPHeaderField: name) }
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        return HTTPResponse(
            data: data, status: http.statusCode,
            retryAfter: HTTPResponse.retryAfter(http.value(forHTTPHeaderField: "Retry-After"))
        )
    }
}

extension Error {
    /// True for the errors a cancelled task produces.
    var isCancellation: Bool {
        self is CancellationError || (self as? URLError)?.code == .cancelled
    }
}
