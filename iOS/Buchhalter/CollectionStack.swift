import SwiftUI
import BuchhalterCore

// iOS-only: a collection and the collections inside it, as a stack to drill
// down. The selected list is always the collection on top, so restored state
// and a change from another device need no stored path: the stack is the
// collection's place in the tree.

/// The open collection, with the ones it is inside below it in the stack.
struct CollectionStack<Detail: View>: View {
    @Environment(\.locale) private var locale
    @Bindable var model: WindowModel
    /// The selected list's collection, on top of the stack.
    var collection: Collection
    var books: [Book]
    var collections: [Collection]
    var settings: [ListSettings]
    var library: Library
    /// Whether a book is pushed onto this stack; otherwise it is selected and
    /// shows in the column beside it.
    var pushesBooks: Bool
    /// Makes another collection the selected list.
    var select: (UUID) -> Void
    @ViewBuilder var detail: (UUID) -> Detail

    private var tree: CollectionTree { CollectionTree(collections) }

    var body: some View {
        NavigationStack(path: path) {
            screen(tree.path(to: collection)[0])
                .navigationDestination(for: ListRoute.self) { route in
                    switch route {
                    case .collection(let id):
                        if let inside = collections.first(where: { $0.id == id }) { screen(inside) }
                    case .book(let id):
                        detail(id)
                    }
                }
        }
        // A book added or found elsewhere opens, as a tapped one does.
        .onChange(of: model.selectedBookID, initial: true) { _, id in
            guard pushesBooks, let id, model.gridPath.last != id,
                  books.contains(where: { $0.id == id && LibraryLists.contains($0, in: .collection(collection.id)) })
            else { return }
            model.gridPath = [id]
        }
    }

    private var path: Binding<[ListRoute]> {
        let chain = tree.path(to: collection)
        return Binding(
            get: { chain.dropFirst().map { .collection($0.id) } + model.gridPath.map { .book($0) } },
            set: { routes in
                var shown = chain[0].id
                var open: [UUID] = []
                for route in routes {
                    switch route {
                    case .collection(let id): shown = id
                    case .book(let id): open.append(id)
                    }
                }
                if shown != collection.id {
                    model.searchText = ""
                    select(shown)
                }
                model.gridPath = open
                if let id = open.last {
                    model.selectedBookID = id
                } else if pushesBooks {
                    // So the same book can be tapped again.
                    model.selectedBookID = nil
                }
            }
        )
    }

    // MARK: One collection

    private func screen(_ shown: Collection) -> some View {
        let list = LibraryListID.collection(shown.id)
        let preferences = ListSettings.preferences(for: list, among: settings, collections: collections)
        let inList = LibraryLists.books(in: list, from: books)
        let visible = BookSorter.sorted(BookSearch.filter(inList, query: model.searchText), by: preferences.sortLevels)
        let query = model.searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        // Searching shows books only.
        let inside = query.isEmpty ? tree.children(of: shown) : []
        let formatting = BookFormatting(locale: locale)
        let count = formatting.bookCount(visible.count)
        let subtitle = tree.parent(of: shown).map { String(localized: "\(count) · \($0.name)") } ?? count
        return Group {
            if inside.isEmpty, visible.isEmpty {
                if books.isEmpty {
                    EmptyLibraryView { model.sheet = .addBook }
                } else if query.isEmpty {
                    EmptyListView()
                } else {
                    NoMatchesView(searchText: query)
                }
            } else if preferences.viewMode == .list {
                BookListView(
                    model: model, books: visible, collections: collections, currentCollection: shown,
                    pushesBooks: pushesBooks,
                    collectionsInside: inside.isEmpty ? nil : AnyView(listRows(inside, of: shown))
                )
                .listStyle(.plain)
            } else {
                BookGridView(
                    model: model, books: visible, collections: collections, currentCollection: shown,
                    collectionsInside: inside.isEmpty ? nil : AnyView(gridRows(inside))
                )
            }
        }
        .navigationTitle(shown.name)
        .librarySubtitle(subtitle)
        .phoneListChrome(
            preferences: preferences, library: library, model: model, listID: list, listName: shown.name,
            isCurrent: shown.id == collection.id
        )
    }

    private func row(_ item: Collection) -> some View {
        let count = books.count { LibraryLists.contains($0, in: .collection(item.id)) }
        return CollectionRow(model: model, collection: item, tree: tree, count: count)
    }

    private func listRows(_ inside: [Collection], of parent: Collection) -> some View {
        ForEach(inside) { item in
            if model.renamingCollectionID == item.id {
                row(item)
            } else {
                NavigationLink(value: ListRoute.collection(item.id)) { row(item) }
            }
        }
        .onMove { offsets, destination in
            model.attempt { try library.moveCollections(fromOffsets: offsets, toOffset: destination, in: parent) }
        }
    }

    /// The same rows above the grid, which is no list.
    private func gridRows(_ inside: [Collection]) -> some View {
        VStack(spacing: 0) {
            ForEach(inside) { item in
                if model.renamingCollectionID == item.id {
                    row(item).frame(minHeight: 44)
                } else {
                    NavigationLink(value: ListRoute.collection(item.id)) {
                        HStack {
                            row(item)
                            Image(systemName: "chevron.right")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                Divider()
            }
        }
    }
}
