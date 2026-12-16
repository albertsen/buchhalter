import Foundation
import SwiftData
import Testing
@testable import BuchhalterCore

@MainActor
struct NestedCollectionTests {
    /// Classics › (English, Russian › Short Stories), Owned.
    @MainActor private struct Sample {
        let t: TestLibrary
        let classics, english, russian, stories, owned: Collection

        init(undo: Bool = false) throws {
            t = try TestLibrary(undo: undo)
            classics = try t.library.createCollection(named: "Classics")
            english = try t.library.createCollection(named: "English", in: classics)
            russian = try t.library.createCollection(named: "Russian", in: classics)
            stories = try t.library.createCollection(named: "Short Stories", in: russian)
            owned = try t.library.createCollection(named: "Owned")
        }

        var paths: [String] {
            let tree = t.library.collectionTree()
            return tree.flattened.map { tree.pathName(of: $0) }
        }
    }

    private let original = [
        "Classics", "Classics › English", "Classics › Russian",
        "Classics › Russian › Short Stories", "Owned",
    ]

    @Test func theTreeKeepsOrderAndFolds() throws {
        let s = try Sample()
        #expect(s.paths == original)
        let tree = s.t.library.collectionTree()
        #expect(tree.rows(open: []).map(\.collection.name) == ["Classics", "Owned"])
        let rows = tree.rows(open: [s.classics.id])
        #expect(rows.map(\.level) == [0, 1, 1, 0])
        #expect(rows.map(\.hasChildren) == [true, false, true, false])
        #expect(tree.moveTargets(for: s.russian).map(\.name) == ["Classics", "English", "Owned"])
    }

    @Test func aCycleIsShownWithItsOldestAtTheTop() throws {
        let s = try Sample()
        s.classics.createdAt = date(2026, 1, 1)
        s.stories.createdAt = date(2026, 6, 1)
        s.russian.createdAt = date(2026, 3, 1)
        s.classics.parent = s.stories
        let tree = s.t.library.collectionTree()
        #expect(tree.flattened.count == 5)
        #expect(tree.parent(of: s.classics) == nil)
        #expect(s.stories.selfAndAncestorIDs.count == 3)
    }

    @Test func namesAreUniqueAmongSiblingsOnly() throws {
        let s = try Sample()
        #expect(throws: LibraryError.self) { try s.t.library.createCollection(named: "russian", in: s.classics) }
        try s.t.library.createCollection(named: "Russian")
        try s.t.library.createCollection(named: "Russian", in: s.owned)
        #expect(throws: LibraryError.self) { try s.t.library.renameCollection(s.english, to: "Russian") }
        try s.t.library.renameCollection(s.english, to: "Owned")
    }

    @Test func movingKeepsWhatIsInside() throws {
        let s = try Sample()
        try s.t.library.moveCollection(s.russian, into: s.owned)
        #expect(s.paths == [
            "Classics", "Classics › English", "Owned", "Owned › Russian", "Owned › Russian › Short Stories",
        ])
        try s.t.library.moveCollection(s.russian, into: nil, at: 0)
        #expect(s.paths.first == "Russian")
    }

    @Test func movingIsRefusedIntoItselfAndForATakenName() throws {
        let s = try Sample()
        #expect(throws: LibraryError.self) { try s.t.library.moveCollection(s.classics, into: s.stories) }
        #expect(throws: LibraryError.self) { try s.t.library.moveCollection(s.classics, into: s.classics) }
        let other = try s.t.library.createCollection(named: "english")
        #expect(throws: LibraryError.self) { try s.t.library.moveCollection(other, into: s.classics) }
        #expect(throws: LibraryError.self) { try s.t.library.moveCollection(s.english, into: nil) }
        #expect(s.paths == original + ["english"])
    }

    @Test func droppingBetweenRowsMakesASibling() throws {
        let s = try Sample()
        try s.t.library.placeCollection(s.owned, before: s.russian)
        #expect(s.paths[2] == "Classics › Owned")
        try s.t.library.placeCollection(s.owned, before: nil)
        #expect(s.paths == original)
        // Into itself: nothing happens.
        try s.t.library.placeCollection(s.classics, before: s.english)
        #expect(s.paths == original)
    }

    @Test func siblingsReorder() throws {
        let s = try Sample()
        try s.t.library.moveCollections(fromOffsets: IndexSet(integer: 1), toOffset: 0, in: s.classics)
        #expect(s.paths[1] == "Classics › Russian")
    }

    @Test func deletingTakesTheSubtreeAndKeepsBooks() throws {
        let s = try Sample()
        try s.t.add("Book", collections: [s.stories.id])
        try s.t.library.deleteCollection(s.classics)
        #expect(s.paths == ["Owned"])
        #expect(s.t.library.fetchBooks().count == 1)
    }

    @Test func deletingCanTakeTheBooksAndOneUndoBringsThemBack() throws {
        for (choice, left) in [(CollectionBooks.keep, 3), (.deleteOnlyHere, 2), (.deleteAll, 1)] {
            let s = try Sample(undo: true)
            try s.t.add("Only here", collections: [s.stories.id])
            try s.t.add("Also owned", collections: [s.classics.id, s.owned.id])
            try s.t.add("Elsewhere", collections: [s.owned.id])
            let held = s.t.library.booksInCollection(s.classics)
            #expect(held.all.count == 2 && held.onlyHere.map(\.title) == ["Only here"])
            try s.t.library.deleteCollection(s.classics, books: choice)
            #expect(s.t.library.fetchBooks().count == left)
            try #require(s.t.undo).undo()
            #expect(s.t.library.fetchBooks().count == 3)
            #expect(s.paths == original)
        }
    }

    @Test func contentsAndCountsIncludeWhatIsBelowOnce() throws {
        let s = try Sample()
        try s.t.add("Both", collections: [s.classics.id, s.russian.id])
        try s.t.add("Deep", collections: [s.stories.id])
        let books = s.t.library.fetchBooks()
        #expect(LibraryLists.books(in: .collection(s.classics.id), from: books).count == 2)
        let counts = LibraryLists.counts(books: books, collections: s.t.library.fetchCollections())
        #expect(counts[.collection(s.classics.id)] == 2)
        #expect(counts[.collection(s.russian.id)] == 2)
        #expect(counts[.collection(s.stories.id)] == 1)
        #expect(counts[.collection(s.english.id)] == 0)
    }

    @Test func undoRestoresADeletedSubtreeAndAMove() throws {
        let s = try Sample(undo: true)
        let undo = try #require(s.t.undo)
        try s.t.add("Book", collections: [s.stories.id])
        try s.t.library.setViewMode(.grid, for: .collection(s.stories.id))
        try s.t.library.moveCollection(s.russian, into: s.owned)
        undo.undo()
        #expect(s.paths == original)
        undo.redo()
        #expect(s.paths.contains("Owned › Russian"))
        undo.undo()
        try s.t.library.deleteCollection(s.classics)
        undo.undo()
        #expect(s.paths == original)
        let restored = try #require(s.t.library.collection(withID: s.stories.id))
        #expect(restored.books?.count == 1)
        #expect(restored.settings?.viewModeRaw == "grid")
    }

    // MARK: Sync

    private func insert(_ name: String, in parent: Collection?, year: Int, _ context: ModelContext) -> Collection {
        let collection = Collection()
        collection.name = name
        collection.createdAt = date(year, 1, 1)
        context.insert(collection)
        collection.parent = parent
        return collection
    }

    @Test func siblingsWithOneNameMergeWithWhatIsInside() throws {
        var results: [[String]] = []
        for reversed in [false, true] {
            let t = try TestLibrary()
            let c = t.context
            var years = [2026, 2027]
            if reversed { years.reverse() }
            for year in years {
                let top = insert("Classics", in: nil, year: year, c)
                let russian = insert("Russian", in: top, year: year, c)
                _ = insert("Only \(year)", in: russian, year: year, c)
            }
            let elsewhere = insert("Russian", in: nil, year: 2025, c)
            try c.save()
            #expect(try t.library.mergeSyncDuplicates() == 2)
            #expect(elsewhere.parent == nil)
            let tree = t.library.collectionTree()
            results.append(tree.flattened.map { tree.pathName(of: $0) }.sorted())
        }
        #expect(results[0] == results[1])
        #expect(results[0] == [
            "Classics", "Classics › Russian", "Classics › Russian › Only 2026",
            "Classics › Russian › Only 2027", "Russian",
        ])
    }

    @Test func aCycleFromTwoDevicesIsBroken() throws {
        let t = try TestLibrary()
        let c = t.context
        let a = insert("A", in: nil, year: 2026, c)
        let b = insert("B", in: a, year: 2027, c)
        a.parent = b
        try c.save()
        try t.library.mergeSyncDuplicates()
        #expect(a.parent == nil)
        #expect(b.parent === a)
    }
}
