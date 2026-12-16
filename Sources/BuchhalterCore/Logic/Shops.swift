import Foundation

/// An online shop a book's page links to. `address` is what the user typed,
/// kept even when it cannot be used yet, with `{search}` where the book goes.
public struct Shop: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var address: String

    public init(id: UUID = UUID(), name: String = "", address: String = "") {
        self.id = id
        self.name = name
        self.address = address
    }

    /// What `address` holds where the book's search text goes.
    public static let placeholder = "{search}"

    /// Why an address cannot be used.
    public enum AddressProblem: Equatable, Sendable {
        case missingScheme, missingPlaceholder, notAnAddress
    }

    public var addressProblem: AddressProblem? {
        let text = trimmedAddress
        let lowercased = text.lowercased()
        guard lowercased.hasPrefix("https://") || lowercased.hasPrefix("http://") else { return .missingScheme }
        guard text.contains(Self.placeholder) else { return .missingPlaceholder }
        return url(searching: "a") == nil ? .notAnAddress : nil
    }

    /// Whether books show the shop: it has a name and an address that works.
    public var isUsable: Bool { !trimmedName.isEmpty && addressProblem == nil }

    public var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var trimmedAddress: String { address.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// The address with `text` in place of the placeholder. Only unreserved
    /// characters stay as they are, because `urlQueryAllowed` keeps "&", "+"
    /// and "=", which would cut a title apart.
    func url(searching text: String) -> URL? {
        let unreserved = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
        guard let encoded = text.addingPercentEncoding(withAllowedCharacters: unreserved),
              let url = URL(string: trimmedAddress.replacingOccurrences(of: Self.placeholder, with: encoded)),
              url.scheme?.lowercased() == "https" || url.scheme?.lowercased() == "http",
              let host = url.host(), !host.isEmpty, !host.contains(" "), !host.contains("%20")
        else { return nil }
        return url
    }

    // MARK: Defaults and storage

    /// The shops until the user changes the list. The ids are fixed, so a row
    /// stays the same row when the list is first written.
    public static let defaults: [Shop] = [
        Shop(id: fixedID(1), name: "Amazon", address: "https://www.amazon.de/s?k={search}"),
        Shop(id: fixedID(2), name: "bücher.de", address: "https://www.buecher.de/suche?sq={search}"),
        Shop(id: fixedID(3), name: "Hugendubel", address: "https://www.hugendubel.de/de/search?q={search}"),
        Shop(id: fixedID(4), name: "Bücher Hacker", address: "https://buecherhacker.de/shop/search?titel={search}"),
    ]

    private static func fixedID(_ number: UInt8) -> UUID {
        UUID(uuid: (0x5B, 0x0F, 0x53, 0x10, 0, 0, 0x40, 0, 0x80, 0, 0, 0, 0, 0, 0, number))
    }

    static func encode(_ shops: [Shop]) -> String {
        let data = (try? JSONEncoder().encode(shops)) ?? Data()
        return String(decoding: data, as: UTF8.self)
    }

    /// The defaults for a value that cannot be read; "[]" is no shops.
    static func decode(_ raw: String) -> [Shop] {
        (try? JSONDecoder().decode([Shop].self, from: Data(raw.utf8))) ?? defaults
    }
}

extension Book {
    /// What a shop is searched for: the ISBN, which names this edition, or
    /// without a valid one the title and the first author.
    @MainActor
    public var shopSearchText: String {
        if let isbn13, !isbn13.isEmpty { return isbn13 }
        return [title, orderedAuthors.first?.name ?? ""].filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// Nil for a shop that is not usable.
    @MainActor
    public func shopURL(_ shop: Shop) -> URL? {
        shop.isUsable ? shop.url(searching: shopSearchText) : nil
    }
}
