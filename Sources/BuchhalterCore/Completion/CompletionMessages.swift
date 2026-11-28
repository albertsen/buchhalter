import Foundation

/// Every sentence of Complete Books that holds a number, a duration or a
/// name: the sidebar line, the popover, the start sheet's subtitle and the
/// agents' answers. The locale is explicit so tests can check the formats.
public struct CompletionMessages: Sendable {
    public var locale: Locale
    public var timeZone: TimeZone

    public init(locale: Locale = .current, timeZone: TimeZone = .current) {
        self.locale = locale
        self.timeZone = timeZone
    }

    // MARK: Durations

    /// "40 seconds", "2 minutes", "1 hour, 5 minutes", in the locale's words.
    /// Under a minute in seconds, under an hour in whole minutes.
    public func duration(seconds: Int) -> String {
        let formatter = DateComponentsFormatter()
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        formatter.calendar = calendar
        formatter.unitsStyle = .full
        formatter.maximumUnitCount = 2
        let rounded: Int
        if seconds < 60 {
            formatter.allowedUnits = [.second]
            rounded = max(1, seconds)
        } else if seconds < 3600 {
            formatter.allowedUnits = [.minute]
            rounded = Int((Double(seconds) / 60).rounded(.up)) * 60
        } else {
            formatter.allowedUnits = [.hour, .minute]
            rounded = Int((Double(seconds) / 60).rounded(.up)) * 60
        }
        return formatter.string(from: TimeInterval(rounded)) ?? ""
    }

    // MARK: Start sheet

    /// "Read in 2026 · 23 books".
    public func listLine(name: String, count: Int) -> String {
        String(localized: "\(name) · \(count) books", locale: locale)
    }

    // MARK: Sidebar line

    /// The line under the sidebar for a run that exists.
    public func sidebarLine(_ run: CompletionRun, notice: CompletionRunner.Notice?) -> String {
        if run.isFinished {
            let books = run.stopped
                ? String(localized: "Stopped · \(run.next) of \(run.total)", locale: locale)
                : String(localized: "Completed \(run.total) books", locale: locale)
            if !run.needsChoice.isEmpty {
                let choice = String(localized: "\(run.needsChoice.count) need a choice", locale: locale)
                return "\(books) · \(choice)"
            }
            if !run.stopped, run.filled == 0 {
                return "\(books) · " + String(localized: "nothing was missing", locale: locale)
            }
            return books
        }
        if run.paused { return String(localized: "Completing books · paused", locale: locale) }
        if notice != nil { return String(localized: "Completing books · waiting", locale: locale) }
        return String(localized: "Completing books · \(run.next) of \(run.total)", locale: locale)
    }

    // MARK: Popover

    public func title(_ run: CompletionRun) -> String {
        run.isFinished
            ? String(localized: "Completed “\(run.name)”", locale: locale)
            : String(localized: "Completing “\(run.name)”", locale: locale)
    }

    /// "12 of 23 · Now: Buddenbrooks", or "Paused · 12 of 23".
    public func progress(_ run: CompletionRun, current: String?) -> String {
        if run.paused { return String(localized: "Paused · \(run.next) of \(run.total)", locale: locale) }
        if let current, !current.isEmpty {
            return String(localized: "\(run.next) of \(run.total) · Now: \(current)", locale: locale)
        }
        return String(localized: "\(run.next) of \(run.total)", locale: locale)
    }

    public func timeLeft(seconds: Int) -> String {
        let time = duration(seconds: seconds)
        return String(localized: "About \(time) left", locale: locale)
    }

    /// "23 books · Today, 14:52".
    public func ended(_ run: CompletionRun, now: Date = .now) -> String {
        let when = run.finishedAt.map { SyncMessages(locale: locale, timeZone: timeZone).lastSynced($0, now: now) } ?? ""
        return String(localized: "\(run.total) books · \(when)", locale: locale)
    }

    public func notice(_ notice: CompletionRunner.Notice, now: Date = .now) -> String {
        switch notice {
        case .waiting(.googleBooks, let until) where until.timeIntervalSince(now) > 3600:
            return String(localized: "Google Books’ daily limit is used up. Continuing tomorrow.", locale: locale)
        case .waiting(let source, let until):
            let source = source.displayName
            let time = duration(seconds: max(1, Int(until.timeIntervalSince(now).rounded(.up))))
            return String(localized: "\(source) asked to slow down. Continuing in \(time).", locale: locale)
        case .offline:
            return String(localized: "No connection to the book sources. Continuing when the Mac is online.", locale: locale)
        }
    }

    public var googleQuota: String {
        String(localized: "Google Books’ daily limit is used up. Continuing with the other sources; Google Books comes back tomorrow.", locale: locale)
    }

    public var alreadyRunning: String {
        String(localized: "Books are already being completed.", locale: locale)
    }
}
