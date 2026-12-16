import Foundation
import Testing
@testable import BuchhalterCore

@Suite struct LookupSearchTests {
    private let english = Locale(identifier: "en")

    // MARK: Query

    @Test(arguments: [
        "978-3-453-42157-8", "9783453421578", "978 3 453 42157 8", "ISBN 978-3-453-42157-8",
        "isbn-13: 9783453421578", "3453421574",
    ])
    func anISBNInAnyNotationIsSearchedAsOne(input: String) {
        guard case .isbn(let isbn, _)? = LookupQuery.search(input) else {
            Issue.record("not an ISBN: \(input)")
            return
        }
        #expect(isbn.isbn13 == "9783453421578")
    }

    @Test func otherTextIsSearchedAsWords() {
        #expect(LookupQuery.search("  ishiguro   remains ") == .text("ishiguro remains"))
        #expect(LookupQuery.search("978-3-453-42157-0") == .text("978-3-453-42157-0"))
        #expect(LookupQuery.search("   ") == nil)
    }

    // MARK: Requests

    @Test func dnbSearchesEveryWordInAllFieldsNewestFirst() {
        let url = DNBService.url(for: .text("ishiguro (remains) and day")).absoluteString
        #expect(url.removingPercentEncoding?.hasSuffix(
            "query=woe=ishiguro and woe=remains and woe=day and mat=books sortby jhr/sort.descending"
        ) == true)
    }

    @Test func googleSendsTheWordsAsTyped() {
        let url = GoogleBooksService.url(for: .text("inauthor:mann c++")).absoluteString
        #expect(url.contains("q=inauthor%3Amann+c%2B%2B&"))
    }

    @Test func openLibraryUsesItsGeneralQuery() {
        let url = OpenLibraryService.url(for: .text("ishiguro remains")).absoluteString
        #expect(url.contains("q=ishiguro%20remains"))
    }

    // MARK: Results

    private func record(
        _ id: String, _ source: LookupSource, isbn: String? = nil, year: Int? = nil,
        language: String? = nil, original: String? = nil, publisher: String? = nil
    ) -> LookupRecord {
        LookupRecord(
            id: id, source: source, title: id, year: year, language: language, originalLanguage: original,
            publisher: publisher, isbn13s: isbn.map { [$0] } ?? []
        )
    }

    private struct Service: BookLookupService {
        var source: LookupSource
        /// Nil: the source cannot be reached.
        var records: [LookupRecord]?

        func search(_ query: LookupQuery) async throws -> LookupResponse {
            guard let records else { throw LookupError.unreachable(source) }
            return LookupResponse(records: records, totalCount: records.count)
        }

        func coverData(for reference: CoverReference, size: CoverSize) async -> Data? { nil }
    }

    @Test func everySourceListsItsOwnEditionAlsoForTheSameISBN() async throws {
        let lookup = BookLookup(services: [
            Service(source: .openLibrary, records: [
                record("ol", .openLibrary, isbn: "9783453421578", year: 2021, language: "de"),
            ]),
            Service(source: .dnb, records: [
                record("dnb", .dnb, isbn: "9783453421578", year: 2021, original: "en"),
            ]),
        ])
        let found = try await lookup.search(.text("x"))
        #expect(found.records.map(\.id) == ["ol", "dnb"])
        #expect(found.records.first?.originalLanguage == nil)
    }

    @Test func editionsAreGroupedBySourceEachNewestFirst() async throws {
        let lookup = BookLookup(services: [
            Service(source: .dnb, records: [record("old", .dnb, year: 1990), record("none", .dnb)]),
            Service(source: .openLibrary, records: [
                record("older", .openLibrary, year: 2000), record("new", .openLibrary, year: 2021),
            ]),
        ])
        let found = try await lookup.search(.text("x"))
        #expect(found.records.map(\.id) == ["old", "none", "new", "older"])
        #expect(found.groups.map(\.source) == [.dnb, .openLibrary])
        #expect(found.groups.map { $0.records.count } == [2, 2])
        #expect(found.failed.isEmpty)
    }

    @Test func uncheckingHidesASourceAndNewestFirstMixesThem() {
        let results = BookSearchResults(
            records: [
                record("d21", .dnb, year: 2021), record("d90", .dnb, year: 1990),
                record("o21", .openLibrary, year: 2021), record("o00", .openLibrary, year: 2000),
            ],
            failed: [.googleBooks], asked: [.dnb, .openLibrary, .googleBooks]
        )
        let all: Set<LookupSource> = [.dnb, .openLibrary, .googleBooks]
        #expect(results.shown(all, order: .source).records == results.records)
        #expect(results.shown(all, order: .newest).records.map(\.id) == ["d21", "o21", "o00", "d90"])
        let onlyOpenLibrary = results.shown([.openLibrary], order: .source)
        #expect(onlyOpenLibrary.records.map(\.id) == ["o21", "o00"])
        #expect(onlyOpenLibrary.failed.isEmpty)
        #expect(results.unsearched([.dnb]).isEmpty)
        #expect(BookSearchResults(records: [], asked: [.dnb]).unsearched([.dnb, .openLibrary]) == [.openLibrary])
    }

    @Test func titlesWithTheSearchedWordsComeFirst() async throws {
        var novel = record("Exit Party", .dnb, year: 1990)
        novel.authors = [LookupAuthor(name: "Emily St. John Mandel")]
        let lookup = BookLookup(services: [
            Service(source: .dnb, records: [record("The exit of a party", .dnb, year: 2010), novel]),
            Service(source: .openLibrary, records: [record("Elections", .openLibrary, year: 2026), record("Party Exit", .openLibrary)]),
        ])
        let found = try await lookup.search(.text("exit party"))
        #expect(found.records.map(\.id) == ["The exit of a party", "Exit Party", "Party Exit", "Elections"])
        #expect(found.shown([.dnb, .openLibrary], order: .newest).records.map(\.id)
            == ["The exit of a party", "Exit Party", "Party Exit", "Elections"])
        // An author's name counts beside the title, not without it.
        #expect(try await lookup.search(.text("exit party mandel")).records.first?.id == "Exit Party")
        #expect(try await lookup.search(.text("mandel")).records.first?.id == "The exit of a party")
    }

    @Test func aSourceThatFailsIsNamedAndTheOthersStillAnswer() async throws {
        let lookup = BookLookup(services: [
            Service(source: .dnb, records: nil),
            Service(source: .openLibrary, records: [record("ol", .openLibrary)]),
        ])
        let found = try await lookup.search(.text("x"))
        #expect(found.records.map(\.id) == ["ol"])
        #expect(found.failed == [.dnb])
    }

    @Test func allSourcesFailingThrows() async {
        let lookup = BookLookup(services: [Service(source: .dnb, records: nil)])
        await #expect(throws: LookupError.noSourceReached([.dnb])) {
            try await lookup.search(.text("x"))
        }
    }

    // MARK: Source choice

    @Test func theFirstSearchChecksTheActiveSources() {
        let list = LookupSourceList(raw: "dnb:on,openLibrary:off,googleBooks:on")
        #expect(list.searchSelection(saved: nil, hasGoogleKey: false) == [.dnb])
        #expect(list.searchSelection(saved: nil, hasGoogleKey: true) == [.dnb, .googleBooks])
    }

    @Test func laterSearchesKeepTheChoiceAndGoogleNeedsAKey() {
        let list = LookupSourceList(raw: "openLibrary:off,dnb:on,googleBooks:off")
        #expect(list.searchSelection(saved: "openLibrary,googleBooks", hasGoogleKey: true) == [.openLibrary, .googleBooks])
        #expect(list.searchSelection(saved: "openLibrary,googleBooks", hasGoogleKey: false) == [.openLibrary])
        #expect(list.searchSelection(saved: "", hasGoogleKey: true).isEmpty)
        #expect(list.ordered([.dnb, .openLibrary]) == [.openLibrary, .dnb])
    }

    // MARK: Row texts

    @Test func aRowNamesPublicationAndLanguages() {
        let formatting = BookFormatting(locale: english)
        let translated = record(
            "x", .dnb, isbn: "9783453421578", year: 2021, language: "de", original: "en", publisher: "Heyne"
        )
        #expect(formatting.searchPublication(translated) == "Heyne · 2021 · ISBN 978-3-453-42157-8")
        #expect(formatting.searchLanguages(translated) == "German · Original: English")
        #expect(formatting.searchLanguages(record("y", .openLibrary, language: "en")) == "English")
        #expect(formatting.searchPublication(record("z", .openLibrary)).isEmpty)
    }
}
