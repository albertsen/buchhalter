import Foundation
import SwiftData

/// What happens to a deleted collection's books.
public enum CollectionBooks: String, Sendable, CaseIterable {
    case keep
    /// Only those in no other collection.
    case deleteOnlyHere = "only_here"
    case deleteAll = "all"
}

@MainActor
extension Library {
    // MARK: Tree

    public func collectionTree() -> CollectionTree {
        CollectionTree(fetchCollections())
    }

    // MARK: Names

    /// Nil when the name is acceptable inside `parent` (nil for the top
    /// level): not empty after trimming, and not taken by a sibling (compared
    /// case- and diacritic-folded). `excluding` lets a collection keep its own
    /// name when it is renamed.
    public func validateCollectionName(
        _ name: String, in parent: Collection? = nil, excluding: Collection? = nil
    ) -> LibraryError? {
        if AuthorName.normalize(name).isEmpty { return .emptyCollectionName }
        let siblings = collectionTree().children(of: parent).filter { $0 !== excluding }
        return Self.isTaken(name, among: siblings) ? .duplicateCollectionName : nil
    }

    private static func isTaken(_ name: String, among collections: [Collection]) -> Bool {
        let key = TextFolding.fold(AuthorName.normalize(name))
        return collections.contains { TextFolding.fold(AuthorName.normalize($0.name)) == key }
    }

    // MARK: Create, rename, delete

    @discardableResult
    public func createCollection(named name: String, in parent: Collection? = nil) throws -> Collection {
        if let error = validateCollectionName(name, in: parent) { throw error }
        return try change("New Collection") { makeCollection(named: name, in: parent) }
    }

    /// One undo step for "New Collection…" in the book menu.
    @discardableResult
    public func createCollection(named name: String, adding book: Book) throws -> Collection {
        if let error = validateCollectionName(name) { throw error }
        return try change("New Collection") {
            let collection = makeCollection(named: name, in: nil)
            book.collections?.append(collection)
            return collection
        }
    }

    public func renameCollection(_ collection: Collection, to name: String) throws {
        let parent = collectionTree().parent(of: collection)
        if let error = validateCollectionName(name, in: parent, excluding: collection) { throw error }
        try change("Rename Collection") {
            collection.name = AuthorName.normalize(name)
        }
    }

    /// The books a collection shows, its own and those of everything inside
    /// it, and among them the ones in no collection that would be left after
    /// deleting it.
    public func booksInCollection(_ collection: Collection) -> (all: [Book], onlyHere: [Book]) {
        let doomed = Set(([collection] + collectionTree().descendants(of: collection)).map(\.id))
        let all = LibraryLists.books(in: .collection(collection.id), from: fetchBooks())
        let onlyHere = all.filter { book in (book.collections ?? []).allSatisfy { doomed.contains($0.id) } }
        return (all, onlyHere)
    }

    /// The collection and everything inside it go, with their list settings
    /// (cascade). The books stay unless asked otherwise. One undo step.
    public func deleteCollection(_ collection: Collection, books choice: CollectionBooks = .keep) throws {
        let inside = collectionTree().descendants(of: collection)
        let held = booksInCollection(collection)
        let books = switch choice {
        case .keep: [Book]()
        case .deleteOnlyHere: held.onlyHere
        case .deleteAll: held.all
        }
        try change("Delete Collection", covers: books) {
            for book in books { context.delete(book) }
            for item in inside + [collection] { context.delete(item) }
        }
    }

    // MARK: Move and reorder

    /// Puts the collection, with what is inside it, into `parent` (nil for the
    /// top level) at `position` among its new siblings; at the end for nil.
    public func moveCollection(_ collection: Collection, into parent: Collection?, at position: Int? = nil) throws {
        let tree = collectionTree()
        guard tree.canMove(collection, into: parent) else { throw LibraryError.collectionInsideItself }
        let current = tree.children(of: parent)
        var siblings = current.filter { $0 !== collection }
        let changesParent = tree.parent(of: collection) !== parent
        if changesParent, Self.isTaken(collection.name, among: siblings) {
            if let parent { throw LibraryError.collectionNameTaken(collection.name, in: parent.name) }
            throw LibraryError.collectionNameTakenAtTopLevel(collection.name)
        }
        // A move within the same parent without a position goes to the end too.
        siblings.insert(collection, at: max(0, min(position ?? siblings.count, siblings.count)))
        if !changesParent, siblings.map(\.id) == current.map(\.id) { return }
        try change("Move Collection") {
            if changesParent { collection.parent = parent }
            renumber(siblings)
        }
    }

    /// A drop between two rows: in front of `target`, as its sibling; for nil,
    /// last at the top level. A drop that would put a collection inside
    /// itself does nothing.
    public func placeCollection(_ collection: Collection, before target: Collection?) throws {
        guard collection !== target else { return }
        let tree = collectionTree()
        let parent = target.flatMap { tree.parent(of: $0) }
        guard tree.canMove(collection, into: parent) else { return }
        let siblings = tree.children(of: parent).filter { $0 !== collection }
        let position = target.flatMap { target in siblings.firstIndex { $0 === target } }
        try moveCollection(collection, into: parent, at: position)
    }

    /// `offsets` and `destination` follow `onMove`: they index the collections
    /// inside `parent`. The result is renumbered 0…n.
    public func moveCollections(
        fromOffsets offsets: IndexSet, toOffset destination: Int, in parent: Collection? = nil
    ) throws {
        try change("Move Collection") {
            let current = collectionTree().children(of: parent)
            var ordered = current.enumerated().filter { !offsets.contains($0.offset) }.map(\.element)
            let moving = offsets.sorted().compactMap { current.indices.contains($0) ? current[$0] : nil }
            let target = destination - offsets.filter { $0 < destination }.count
            ordered.insert(contentsOf: moving, at: max(0, min(target, ordered.count)))
            renumber(ordered)
        }
    }

    // MARK: Membership

    public func add(_ book: Book, to collection: Collection) throws {
        guard !(book.collections ?? []).contains(where: { $0 === collection }) else { return }
        try change("Add to Collection") {
            book.collections?.append(collection)
        }
    }

    public func remove(_ book: Book, from collection: Collection) throws {
        try change("Remove from Collection") {
            book.collections?.removeAll { $0 === collection }
        }
    }

    /// Adds the book, or removes it when it is already in the collection.
    public func toggle(_ book: Book, in collection: Collection) throws {
        if (book.collections ?? []).contains(where: { $0 === collection }) {
            try remove(book, from: collection)
        } else {
            try add(book, to: collection)
        }
    }

    // MARK: Helpers

    private func makeCollection(named name: String, in parent: Collection?) -> Collection {
        let collection = Collection()
        collection.name = AuthorName.normalize(name)
        collection.sortIndex = (fetchCollections().map(\.sortIndex).max() ?? -1) + 1
        context.insert(collection)
        collection.parent = parent
        return collection
    }

    private func renumber(_ collections: [Collection]) {
        for (index, collection) in collections.enumerated() where collection.sortIndex != Double(index) {
            collection.sortIndex = Double(index)
        }
    }
}
