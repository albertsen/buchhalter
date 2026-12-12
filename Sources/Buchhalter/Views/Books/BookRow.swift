import SwiftUI
import BuchhalterCore

/// One book in the list: small cover, serif title, author, then the year
/// published, the status line and the rating when the book has one.
struct BookRow: View {
    @Environment(\.locale) private var locale
    var book: Book
    var isSelected: Bool
    /// Shown in place of the authors, among an author's books ("1959 · with
    /// Lisa Seidl"). Nil shows the authors; an empty line shows nothing.
    var lineInsteadOfAuthors: String? = nil

    var body: some View {
        let formatting = BookFormatting(locale: locale)
        HStack(alignment: .top, spacing: 12) {
            CoverView(book: book, size: CGSize(width: 40, height: 58))
            VStack(alignment: .leading, spacing: 2) {
                Text(book.title)
                    .font(Theme.serif(15))
                    .lineLimit(2)
                let second = lineInsteadOfAuthors ?? book.orderedAuthors.map(\.name).joined(separator: ", ")
                if !second.isEmpty {
                    Text(second)
                        .font(.system(size: 13))
                        .foregroundStyle(isSelected ? AnyShapeStyle(.white.opacity(0.9)) : AnyShapeStyle(.secondary))
                        .lineLimit(1)
                }
                detail(formatting)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }

    /// "1924 · Finished 14 Aug 2021" with the stars after it, or under it
    /// when the line is too long for both (German dates, a narrow phone).
    @ViewBuilder
    private func detail(_ formatting: BookFormatting) -> some View {
        let line = formatting.rowDetailLine(
            year: book.year, reading: book.currentReading, withYear: lineInsteadOfAuthors == nil
        )
        let stars = book.displayRating.map { StarRatingView(rating: $0, onAccent: isSelected) }
        if let line, let stars {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { detailText(line); stars }
                VStack(alignment: .leading, spacing: 2) { detailText(line); stars }
            }
        } else if let line {
            detailText(line)
        } else if let stars {
            stars
        }
    }

    private func detailText(_ line: String) -> some View {
        Text(line)
            .font(.system(size: 12))
            .foregroundStyle(isSelected ? AnyShapeStyle(.white.opacity(0.9)) : AnyShapeStyle(.secondary))
            .lineLimit(1)
            .fixedSize()
    }
}
