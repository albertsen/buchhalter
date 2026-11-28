import Foundation

/// The languages offered in the Language popup. Codes already used in the
/// library come first, then all two-letter ISO 639 codes sorted by their name
/// in the current locale. Nothing extra is stored.
public enum LanguageOptions {
    /// `excluding` leaves out the book's own language from the Original
    /// Language menus: the store drops an original that equals the language.
    public static func codes(
        used: [String], locale: Locale = .current, excluding: String? = nil
    ) -> (used: [String], others: [String]) {
        var seen = Set<String>()
        if let excluding { seen.insert(excluding) }
        let usedCodes = used.filter { !$0.isEmpty && seen.insert($0).inserted }
            .sorted { name($0, locale) < name($1, locale) }
        let all = Locale.LanguageCode.isoLanguageCodes.map(\.identifier).filter { $0.count == 2 }
        let others = all.filter { !seen.contains($0) && locale.localizedString(forLanguageCode: $0) != nil }
            .sorted { TextFolding.compare(name($0, locale), name($1, locale)) == .orderedAscending }
        return (usedCodes, others)
    }

    /// True for a code the Language popups offer: two letters, in the ISO 639
    /// list, with a name in the locale. A lookup leaves the field alone for any other.
    public static func isOffered(_ code: String, locale: Locale = .current) -> Bool {
        code.count == 2
            && Locale.LanguageCode.isoLanguageCodes.contains { $0.identifier == code }
            && locale.localizedString(forLanguageCode: code) != nil
    }

    public static func name(_ code: String, _ locale: Locale = .current) -> String {
        locale.localizedString(forLanguageCode: code) ?? code
    }

    /// The language of the most recently added book, or nil in an empty library.
    @MainActor
    public static func defaultLanguage(books: [Book]) -> String? {
        books.filter { $0.language != nil }.max { $0.addedAt < $1.addedAt }?.language
    }
}
