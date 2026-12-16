import SwiftData
import SwiftUI
import BuchhalterCore

/// The links from a book to the user's shops; no section without a usable one.
struct ShopLinksSection: View {
    var book: Book
    @Query private var settings: [ListSettings]

    #if os(iOS)
    private static let fontSize: CGFloat = 17
    private static let spacing: CGFloat = 18
    #else
    private static let fontSize: CGFloat = 13
    private static let spacing: CGFloat = 18
    #endif

    var body: some View {
        let links = ListSettings.shops(among: settings).compactMap { shop in
            book.shopURL(shop).map { (shop: shop, url: $0) }
        }
        if !links.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("Shops")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.secondary)
                FlowLayout(spacing: Self.spacing) {
                    ForEach(links, id: \.shop.id) { link in
                        Link(destination: link.url) {
                            HStack(spacing: 3) {
                                Text(verbatim: link.shop.trimmedName)
                                Image(systemName: "arrow.up.right")
                                    .font(.system(size: Self.fontSize - 4, weight: .semibold))
                                    .accessibilityHidden(true)
                            }
                            .font(.system(size: Self.fontSize))
                        }
                        #if os(macOS)
                        // The hand, as over a link in a browser.
                        .pointerStyle(.link)
                        #endif
                    }
                }
            }
        }
    }
}
