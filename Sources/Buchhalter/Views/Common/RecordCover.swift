import SwiftUI
import BuchhalterCore

/// The small cover of a found edition, in Choose an edition and the book
/// search; a generated one until, or unless, the image arrives.
struct RecordCover: View {
    var record: LookupRecord
    var data: Data?

    var body: some View {
        Group {
            if let data, let image = ThumbnailCache.image(from: data, longestSide: 54) {
                Image(decorative: image, scale: 1).resizable().scaledToFill()
            } else {
                GeneratedCoverView(
                    id: Self.stableID(record.id), title: record.title,
                    author: record.authors.map(\.name).joined(separator: ", "), size: CGSize(width: 36, height: 54)
                )
            }
        }
        .frame(width: 36, height: 54)
        .clipShape(RoundedRectangle(cornerRadius: 2))
        .accessibilityHidden(true)
    }

    /// A generated cover needs a UUID for its colour; a record has a string
    /// id. FNV-1a over the bytes keeps the colour stable between runs.
    private static func stableID(_ text: String) -> UUID {
        var hash: UInt64 = 0xcbf29ce484222325
        var bytes: [UInt8] = []
        for round in 0..<2 {
            for byte in text.utf8 {
                hash = (hash ^ UInt64(byte)) &* 0x100000001b3
            }
            hash = (hash ^ UInt64(round)) &* 0x100000001b3
            withUnsafeBytes(of: hash.bigEndian) { bytes.append(contentsOf: $0) }
        }
        return UUID(uuid: (
            bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
            bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]
        ))
    }
}
