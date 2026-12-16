import Foundation
import SwiftData
import Testing
@testable import BuchhalterCore

@MainActor
struct ShopTests {
    private let shop = Shop(name: "S", address: "https://example.com/s?q={search}&x=1")

    @Test func searchesByISBN() throws {
        let t = try TestLibrary()
        let book = try t.add("Buddenbrooks", by: ["Thomas Mann"], isbn: "978-3-596-29431-2")
        #expect(book.shopURL(shop)?.absoluteString == "https://example.com/s?q=9783596294312&x=1")
    }

    @Test func searchesByTitleAndFirstAuthorWithoutAnISBN() throws {
        let t = try TestLibrary()
        let both = try t.add("Krieg & Frieden", by: ["Leo Tolstoi", "Zweite Person"])
        #expect(both.shopURL(shop)?.absoluteString == "https://example.com/s?q=Krieg%20%26%20Frieden%20Leo%20Tolstoi&x=1")
        let none = try t.add("Über C# + =")
        #expect(none.shopURL(shop)?.absoluteString == "https://example.com/s?q=%C3%9Cber%20C%23%20%2B%20%3D&x=1")
    }

    @Test func validatesAddresses() {
        func problem(_ address: String) -> Shop.AddressProblem? { Shop(name: "S", address: address).addressProblem }
        #expect(problem("www.thalia.de/{search}") == .missingScheme)
        #expect(problem("https://www.thalia.de/") == .missingPlaceholder)
        #expect(problem("https:///{search}") == .notAnAddress)
        #expect(problem(" https://www.bücher.de/{search} ") == nil)
        #expect(!Shop(name: " ", address: "https://a.de/{search}").isUsable)
        let unusable = Shop.defaults.filter { !$0.isUsable }
        #expect(unusable.isEmpty)
    }

    @Test func withoutARowTheDefaultsShow() throws {
        let t = try TestLibrary()
        #expect(t.library.shops() == Shop.defaults)
        #expect(Shop.defaults.map(\.name) == ["Amazon", "bücher.de", "Hugendubel", "Bücher Hacker"])
    }

    @Test func savesAndRestoresWithoutUndo() throws {
        let t = try TestLibrary(undo: true)
        try t.library.setShops([shop])
        #expect(t.library.shops() == [shop])
        try t.library.setShops([])
        #expect(t.library.shops().isEmpty)
        try t.library.restoreDefaultShops()
        #expect(t.library.shops() == Shop.defaults)
        #expect(t.undo?.canUndo == false)
        #expect(try t.context.fetchCount(FetchDescriptor<ListSettings>()) == 1)
    }

    @Test func theNewestRowWinsAndDuplicatesMerge() throws {
        let t = try TestLibrary()
        for (name, day) in [("old", 1), ("new", 2)] {
            let row = ListSettings()
            row.key = ListSettings.shopsKey
            row.sortLevelsRaw = Shop.encode([Shop(name: name)])
            row.updatedAt = date(2026, 12, day)
            t.context.insert(row)
        }
        #expect(t.library.shops().map(\.name) == ["new"])
        #expect(try t.library.mergeSyncDuplicates() == 1)
        #expect(t.library.shops().map(\.name) == ["new"])
    }

    @Test func aDamagedValueGivesTheDefaults() {
        #expect(Shop.decode("nonsense") == Shop.defaults)
        #expect(Shop.decode("") == Shop.defaults)
        #expect(Shop.decode("[]").isEmpty)
    }
}
