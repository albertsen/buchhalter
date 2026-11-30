import Foundation

/// The book's note with its web addresses as links, for the detail. Only
/// http, https and www addresses count: a mail address or a phone number
/// stays text. A `www.` address opens with https.
public enum NoteText {
    public static func attributed(_ text: String) -> AttributedString {
        var result = AttributedString(text)
        for (range, url) in links(in: text) {
            guard let lower = AttributedString.Index(range.lowerBound, within: result),
                  let upper = AttributedString.Index(range.upperBound, within: result) else { continue }
            result[lower..<upper].link = url
        }
        return result
    }

    /// Each web address and the URL it opens.
    public static func links(in text: String) -> [(range: Range<String.Index>, url: URL)] {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return [] }
        let matches = detector.matches(in: text, range: NSRange(text.startIndex..., in: text))
        return matches.compactMap { match in
            guard let range = Range(match.range, in: text), let found = match.url else { return nil }
            let typed = text[range].lowercased()
            if typed.hasPrefix("https://") || typed.hasPrefix("http://") { return (range, found) }
            if typed.hasPrefix("www."), let url = URL(string: "https://" + text[range]) { return (range, url) }
            return nil
        }
    }
}
