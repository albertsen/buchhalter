import Foundation
import SwiftData
import Testing
@testable import BuchhalterCore

@MainActor
struct BookLinkTests {
    private let link = BookLink(name: "S", address: "https://example.com/s?q={search}&x=1")

    @Test func searchesByISBN() throws {
        let t = try TestLibrary()
        let book = try t.add("Buddenbrooks", by: ["Thomas Mann"], isbn: "978-3-596-29431-2")
        #expect(book.linkURL(link)?.absoluteString == "https://example.com/s?q=9783596294312&x=1")
    }

    @Test func searchesByTitleAndFirstAuthorWithoutAnISBN() throws {
        let t = try TestLibrary()
        let both = try t.add("Krieg & Frieden", by: ["Leo Tolstoi", "Zweite Person"])
        #expect(both.linkURL(link)?.absoluteString == "https://example.com/s?q=Krieg%20%26%20Frieden%20Leo%20Tolstoi&x=1")
        let none = try t.add("Über C# + =")
        #expect(none.linkURL(link)?.absoluteString == "https://example.com/s?q=%C3%9Cber%20C%23%20%2B%20%3D&x=1")
    }

    @Test func validatesAddresses() {
        func problem(_ address: String) -> BookLink.AddressProblem? { BookLink(name: "S", address: address).addressProblem }
        #expect(problem("www.thalia.de/{search}") == .missingScheme)
        #expect(problem("https://www.thalia.de/") == .missingPlaceholder)
        #expect(problem("https:///{search}") == .notAnAddress)
        #expect(problem(" https://www.bücher.de/{search} ") == nil)
        #expect(!BookLink(name: " ", address: "https://a.de/{search}").isUsable)
        let unusable = BookLink.defaults.filter { !$0.isUsable }
        #expect(unusable.isEmpty)
    }

    @Test func withoutARowTheDefaultsShow() throws {
        let t = try TestLibrary()
        #expect(t.library.links() == BookLink.defaults)
        #expect(BookLink.defaults.map(\.name) == ["Amazon", "bücher.de", "Hugendubel", "Bücher Hacker"])
    }

    @Test func savesAndRestoresWithoutUndo() throws {
        let t = try TestLibrary(undo: true)
        try t.library.setLinks([link])
        #expect(t.library.links() == [link])
        try t.library.setLinks([])
        #expect(t.library.links().isEmpty)
        try t.library.restoreDefaultLinks()
        #expect(t.library.links() == BookLink.defaults)
        #expect(t.undo?.canUndo == false)
        #expect(try t.context.fetchCount(FetchDescriptor<ListSettings>()) == 1)
    }

    @Test func theNewestRowWinsAndDuplicatesMerge() throws {
        let t = try TestLibrary()
        for (name, day) in [("old", 1), ("new", 2)] {
            let row = ListSettings()
            row.key = ListSettings.linksKey
            row.sortLevelsRaw = BookLink.encode([BookLink(name: name)])
            row.updatedAt = date(2026, 12, day)
            t.context.insert(row)
        }
        #expect(t.library.links().map(\.name) == ["new"])
        #expect(try t.library.mergeSyncDuplicates() == 1)
        #expect(t.library.links().map(\.name) == ["new"])
    }

    @Test func aRowWithTheFormerKeyIsReadUntilTheListIsSavedLater() throws {
        let t = try TestLibrary()
        let row = ListSettings()
        row.key = "shops"
        row.sortLevelsRaw = BookLink.encode([link])
        row.updatedAt = date(2026, 12, 1)
        t.context.insert(row)
        #expect(t.library.links() == [link])
        try t.library.setLinks([])
        #expect(t.library.links().isEmpty)
    }

    @Test func aDamagedValueGivesTheDefaults() {
        #expect(BookLink.decode("nonsense") == BookLink.defaults)
        #expect(BookLink.decode("") == BookLink.defaults)
        #expect(BookLink.decode("[]").isEmpty)
    }
}
