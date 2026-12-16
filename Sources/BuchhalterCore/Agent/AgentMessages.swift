import Foundation

/// Every sentence an agent receives outside a tool's own description: the
/// errors, the connection messages and the instructions sent with
/// `initialize`. Agents get the app's language like the window does, so these
/// are catalog keys. The locale is explicit so tests can check both languages;
/// in the test runner (no catalog) the values are the English keys.
public struct AgentMessages: Sendable {
    public var locale: Locale

    public init(locale: Locale = .current) {
        self.locale = locale
    }

    // MARK: Connection

    public var notOpen: String {
        String(localized: "Buchhalter isn’t open. Open Buchhalter and try again.", locale: locale)
    }

    public var off: String {
        String(localized: "Buchhalter’s MCP server is off. Turn on “MCP Server enabled” in Buchhalter’s Settings → MCP Server.", locale: locale)
    }

    public var instructions: String {
        String(localized: "Buchhalter is the user’s book library on this Mac. Ids come from the list and get tools. Dates are written like 2026-11-23. Buchhalter can’t undo an agent’s changes: ask the user before you delete anything.", locale: locale)
    }

    /// What Claude Desktop shows next to the extension it installs.
    public var extensionDescription: String {
        String(localized: "Your books in Buchhalter: find and add them, track what you read and keep your collections.", locale: locale)
    }

    public func unknownTool(_ name: String) -> String {
        String(localized: "There is no tool “\(name)”.", locale: locale)
    }

    public func fileUnreadable(_ path: String) -> String {
        String(localized: "Buchhalter can’t read the file “\(path)”.", locale: locale)
    }

    // MARK: Settings → MCP Server

    public var statusOff: String { String(localized: "Off", locale: locale) }
    /// The number of connected agents has its own row, "Connected".
    public var statusOn: String { String(localized: "On", locale: locale) }
    public var statusProblem: String { String(localized: "Can’t start the MCP server", locale: locale) }
    public var noneYet: String { String(localized: "None yet", locale: locale) }

    /// "Today, 14:32 · Add Book: “Der Zauberberg”".
    public func lastChange(_ change: AgentChange, at date: Date, now: Date = .now, timeZone: TimeZone = .current) -> String {
        let when = SyncMessages(locale: locale, timeZone: timeZone).lastSynced(date, now: now)
        guard let subject = change.subject else {
            return String(localized: "\(when) · \(change.action)", locale: locale)
        }
        return String(localized: "\(when) · \(change.action): “\(subject)”", locale: locale)
    }

    // MARK: Arguments

    public func missing(_ parameter: String) -> String {
        String(localized: "“\(parameter)” is missing.", locale: locale)
    }

    public func invalid(_ parameter: String) -> String {
        String(localized: "“\(parameter)” has a value Buchhalter can’t use.", locale: locale)
    }

    public func invalidDate(_ parameter: String) -> String {
        String(localized: "“\(parameter)” must be a date like 2026-11-23.", locale: locale)
    }

    public func unknownBook(_ id: String) -> String {
        String(localized: "There is no book with the id “\(id)”.", locale: locale)
    }

    public func unknownReading(_ id: String) -> String {
        String(localized: "There is no reading with the id “\(id)”.", locale: locale)
    }

    public func unknownCollection(_ id: String) -> String {
        String(localized: "There is no collection with the id “\(id)”.", locale: locale)
    }

    public func notInCollectionItself(_ book: String, _ collection: String) -> String {
        String(localized: "“\(book)” is in a collection inside “\(collection)”, not in “\(collection)” itself.", locale: locale)
    }

    public func unknownAuthor(_ id: String) -> String {
        String(localized: "There is no author with the id “\(id)”.", locale: locale)
    }

    public func unknownList(_ id: String) -> String {
        String(localized: "There is no list “\(id)”. Use reading, wantToRead, read, all or a collection’s id.", locale: locale)
    }

    public func unknownRecord(_ id: String) -> String {
        String(localized: "There is no edition “\(id)” from a recent lookup. Look the book up again.", locale: locale)
    }

    // MARK: Books

    /// The ISBN is taken: names the book that has it, and how to add another copy.
    public func duplicateISBN(label: String, id: UUID) -> String {
        String(localized: "The library already has a book with this ISBN: \(label), id \(id.uuidString). To add another copy, send the request again with add_even_if_duplicate set to true.", locale: locale)
    }

    // MARK: Lookup and covers

    public var noSourceOn: String {
        String(localized: "No book source is on. Turn one on in Buchhalter’s Settings → Book Lookup.", locale: locale)
    }

    public var noQuery: String {
        String(localized: "Give an ISBN, or a title and at least one author.", locale: locale)
    }

    public var nothingToSearchBy: String {
        String(localized: "This book has neither an ISBN nor a title and an author to search by.", locale: locale)
    }

    public var hasCover: String {
        String(localized: "This book already has a cover. Remove it first to find another one.", locale: locale)
    }

    public var hasSynopsis: String {
        String(localized: "This book already has a synopsis. Remove it first to find another one.", locale: locale)
    }

    public var noCover: String {
        String(localized: "This book has no cover.", locale: locale)
    }

    public var noCoverInput: String {
        String(localized: "Give a url, a file or image_base64.", locale: locale)
    }

    public var coverDownloadFailed: String {
        String(localized: "No image could be loaded from this address.", locale: locale)
    }

    public var notAnImage: String {
        String(localized: "This isn’t an image Buchhalter can use as a cover.", locale: locale)
    }
}
