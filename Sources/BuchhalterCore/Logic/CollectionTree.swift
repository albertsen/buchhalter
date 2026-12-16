import Foundation

/// The collections as a tree: who is inside whom, in the order the user gave
/// them. A value built from the fetched collections, so views and operations
/// read one consistent picture.
///
/// Two devices can move two collections into each other, which leaves a cycle
/// until `Library.mergeSyncDuplicates` repairs it. The tree already treats it
/// the way the repair will (the oldest of them is at the top level), so no
/// walk can loop and no collection disappears in the meantime.
@MainActor
public struct CollectionTree {
    /// A line of an indented list: the Mac sidebar's and the menus'.
    public struct Row: Identifiable {
        public let collection: Collection
        /// 0 at the top level.
        public let level: Int
        public let hasChildren: Bool
        public var id: UUID { collection.id }
    }

    /// Between the names of a path: "Classics › Russian".
    public static let pathSeparator = " \u{203A} "

    private var byID: [UUID: Collection] = [:]
    private var parentIDs: [UUID: UUID] = [:]
    private var childLists: [UUID?: [Collection]] = [:]

    public init(_ collections: [Collection]) {
        for collection in collections { byID[collection.id] = collection }
        for collection in collections {
            if let parent = collection.parent, byID[parent.id] != nil { parentIDs[collection.id] = parent.id }
        }
        for id in Self.cycleBreakers(in: collections) { parentIDs[id] = nil }
        for collection in collections { childLists[parentIDs[collection.id], default: []].append(collection) }
        for key in childLists.keys { childLists[key]?.sort(by: Self.precedes) }
    }

    // MARK: Reading the tree

    public var roots: [Collection] { childLists[nil] ?? [] }

    /// The collections directly inside `parent`; the top level for nil.
    public func children(of parent: Collection?) -> [Collection] {
        childLists[parent?.id] ?? []
    }

    public func parent(of collection: Collection) -> Collection? {
        parentIDs[collection.id].flatMap { byID[$0] }
    }

    /// From the top level down to the collection itself.
    public func path(to collection: Collection) -> [Collection] {
        var result = [collection]
        while let next = parent(of: result[0]) { result.insert(next, at: 0) }
        return result
    }

    public func pathName(of collection: Collection) -> String {
        path(to: collection).map(\.name).joined(separator: Self.pathSeparator)
    }

    /// Everything inside the collection, at any depth, in tree order.
    public func descendants(of collection: Collection) -> [Collection] {
        children(of: collection).flatMap { [$0] + descendants(of: $0) }
    }

    /// Every collection, each followed by what is inside it.
    public var flattened: [Collection] {
        roots.flatMap { [$0] + descendants(of: $0) }
    }

    /// The rows of the folded tree: what is inside a collection shows only
    /// while the collection is in `open`.
    public func rows(open: Set<UUID>) -> [Row] {
        var result: [Row] = []
        func append(_ collections: [Collection], level: Int) {
            for collection in collections {
                let inside = children(of: collection)
                result.append(Row(collection: collection, level: level, hasChildren: !inside.isEmpty))
                if open.contains(collection.id) { append(inside, level: level + 1) }
            }
        }
        append(roots, level: 0)
        return result
    }

    // MARK: Moving

    /// Not into itself and not into something inside it.
    public func canMove(_ collection: Collection, into parent: Collection?) -> Bool {
        guard let parent else { return true }
        return !path(to: parent).contains { $0.id == collection.id }
    }

    /// Where "Move To" can take the collection, apart from the top level.
    public func moveTargets(for collection: Collection) -> [Collection] {
        flattened.filter { canMove(collection, into: $0) }
    }

    // MARK: Order and cycles

    /// The user's order among siblings; the date and id settle equal indexes,
    /// so every device shows the same order.
    static func precedes(_ a: Collection, _ b: Collection) -> Bool {
        (a.sortIndex, a.createdAt, a.id.uuidString) < (b.sortIndex, b.createdAt, b.id.uuidString)
    }

    /// The age that picks a survivor or a cycle's top: earliest, then smallest id.
    static func isOlder(_ a: Collection, _ b: Collection) -> Bool {
        (a.createdAt, a.id.uuidString) < (b.createdAt, b.id.uuidString)
    }

    /// For every cycle of parents, the id of its oldest collection.
    static func cycleBreakers(in collections: [Collection]) -> Set<UUID> {
        var done = Set<UUID>()
        var breakers = Set<UUID>()
        for start in collections {
            var chain: [Collection] = []
            var positions: [UUID: Int] = [:]
            var current: Collection? = start
            while let collection = current, !done.contains(collection.id) {
                if let first = positions[collection.id] {
                    if let oldest = chain[first...].min(by: isOlder) { breakers.insert(oldest.id) }
                    break
                }
                positions[collection.id] = chain.count
                chain.append(collection)
                current = collection.parent
            }
            done.formUnion(chain.map(\.id))
        }
        return breakers
    }
}

extension Collection {
    /// This collection and every one it is inside, without looping on a cycle.
    public var selfAndAncestorIDs: Set<UUID> {
        var seen = Set<UUID>()
        var current: Collection? = self
        while let collection = current, seen.insert(collection.id).inserted {
            current = collection.parent
        }
        return seen
    }
}
