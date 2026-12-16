import SwiftUI
import BuchhalterCore

/// The Library lists and the user's collections, with counts.
struct SidebarView: View {
    @Environment(\.library) private var library
    var model: WindowModel
    var collections: [Collection]
    var counts: [LibraryListID: Int]
    /// Where the order of the built-in lists lives (a `ListSettings` row that syncs).
    var settings: [ListSettings]
    /// Nil only on an iPhone, where it means the Library screen itself.
    @Binding var selection: LibraryListID?
    @Environment(CloudSyncMonitor.self) private var syncMonitor
    @Environment(\.agentsLine) private var agentsLine

    #if os(macOS)
    /// The collections folded out, per Mac: their ids, joined by commas.
    @AppStorage("openCollections") private var openRaw = ""
    @State private var isHeaderTarget = false

    private var openIDs: Set<UUID> { Set(openRaw.split(separator: ",").compactMap { UUID(uuidString: String($0)) }) }

    private func setOpen(_ id: UUID, _ open: Bool) {
        var ids = openIDs
        if open { ids.insert(id) } else { ids.remove(id) }
        openRaw = ids.map(\.uuidString).sorted().joined(separator: ",")
    }
    #endif

    /// The user's order of the Library rows (`LibraryListOrder`).
    private var libraryOrder: LibraryListOrder { ListSettings.libraryListOrder(among: settings) }

    var body: some View {
        // A click on empty space deselects; the list stays as it was.
        List(selection: $selection) {
            Section("Library") {
                ForEach(libraryOrder.lists, id: \.self) { list in
                    builtInRow(list)
                }
                .onMove { offsets, destination in
                    var order = libraryOrder
                    order.move(fromOffsets: offsets, toOffset: destination)
                    model.attempt { try library?.setLibraryListOrder(order) }
                }
            }
            Section {
                if collections.isEmpty && !model.isCreatingCollection {
                    Text("Group books your way, like \u{201C}Read in 2026\u{201D}.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                collectionRows
            } header: {
                collectionsHeader
            }
        }
        .listStyle(.sidebar)
        #if os(macOS)
        .onChange(of: model.creatingCollectionIn) { _, parent in
            if let parent { setOpen(parent, true) }
        }
        #endif
        .safeAreaInset(edge: .bottom) {
            VStack(alignment: .leading, spacing: 8) {
                if let line = syncMonitor.state.sidebarLine {
                    SidebarSyncLine(line: line, isError: isFailure)
                }
                #if os(macOS)
                // iOS has New Collection in the bottom bar (iPhone) or the toolbar (iPad).
                HStack {
                    Button {
                        model.creatingCollectionIn = nil
                        model.isCreatingCollection = true
                    } label: {
                        Label("New Collection", systemImage: "plus")
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    Spacer()
                }
                #endif
                SidebarCompletionLine(model: model)
                if agentsLine.isOn {
                    SidebarAgentsLine()
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
        }
    }

    // MARK: Collections

    #if os(macOS)
    /// A line of the folded tree, or the name field of a new collection at
    /// its future place.
    private enum Entry: Identifiable {
        case row(CollectionTree.Row)
        case newField(parent: UUID?, level: Int)

        var id: String {
            switch self {
            case .row(let row): row.id.uuidString
            case .newField: "new"
            }
        }
    }

    private func entries(_ tree: CollectionTree) -> [Entry] {
        let rows = tree.rows(open: openIDs)
        var result = rows.map(Entry.row)
        if let parent = model.creatingCollectionIn, let index = rows.firstIndex(where: { $0.id == parent }) {
            // After everything that shows inside the parent.
            let level = rows[index].level
            let end = rows[(index + 1)...].firstIndex { $0.level <= level } ?? rows.count
            result.insert(.newField(parent: parent, level: level + 1), at: end)
        }
        if model.isCreatingCollection { result.append(.newField(parent: nil, level: 0)) }
        return result
    }

    private var collectionRows: some View {
        let tree = CollectionTree(collections)
        let entries = entries(tree)
        return ForEach(entries) { entry in
            switch entry {
            case .row(let row):
                CollectionRow(
                    model: model, collection: row.collection, tree: tree,
                    count: counts[.collection(row.id)] ?? 0, level: row.level,
                    isOpen: row.hasChildren ? openIDs.contains(row.id) : nil,
                    toggle: { setOpen(row.id, !openIDs.contains(row.id)) }
                )
                .tag(LibraryListID.collection(row.id))
            case .newField(let parent, let level):
                NewCollectionRow(model: model, parentID: parent)
                    .padding(.leading, CollectionRow.indent(level))
            }
        }
        // A drop between rows: in front of the row below, as its sibling.
        .dropDestination(for: LibraryDragItem.self) { items, index in
            let below = entries.dropFirst(index).lazy.compactMap { entry -> Collection? in
                if case .row(let row) = entry { row.collection } else { nil }
            }.first
            model.attempt {
                for item in items where item.kind == .collection {
                    if let dragged = library?.collection(withID: item.id) {
                        try library?.placeCollection(dragged, before: below)
                    }
                }
            }
        }
    }

    /// "Collections", where a dragged collection goes back to the top level.
    private var collectionsHeader: some View {
        Text("Collections")
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(isHeaderTarget ? Theme.accent.opacity(0.25) : Color.clear, in: RoundedRectangle(cornerRadius: 5))
            .dropDestination(for: LibraryDragItem.self) { items, _ in
                model.attempt {
                    for item in items where item.kind == .collection {
                        if let dragged = library?.collection(withID: item.id), dragged.parent != nil {
                            try library?.moveCollection(dragged, into: nil)
                        }
                    }
                }
                return true
            } isTargeted: { isHeaderTarget = $0 }
    }
    #else
    /// iPhone and iPad list the top level only; a collection opens to what is inside it.
    @ViewBuilder
    private var collectionRows: some View {
        let tree = CollectionTree(collections)
        ForEach(tree.roots) { collection in
            CollectionRow(model: model, collection: collection, tree: tree, count: counts[.collection(collection.id)] ?? 0)
                .tag(LibraryListID.collection(collection.id))
        }
        .onMove { offsets, destination in
            model.attempt { try library?.moveCollections(fromOffsets: offsets, toOffset: destination) }
        }
    }

    private var collectionsHeader: some View { Text("Collections") }
    #endif

    /// Sync stopped for a reason other than sign-in or storage: the line is red.
    private var isFailure: Bool {
        if case .failed = syncMonitor.state.problem { return true }
        return false
    }

    @ViewBuilder
    private func builtInRow(_ list: LibraryListID) -> some View {
        switch list {
        case .reading: row("Reading", symbol: "book", list: .reading)
        case .wantToRead: row("Want to Read", symbol: "bookmark", list: .wantToRead)
        case .read: row("Read", symbol: "checkmark.circle", list: .read)
        case .all: row("All Books", symbol: "books.vertical", list: .all)
        case .authors: row("Authors", symbol: "person", list: .authors)
        case .collection: EmptyView()
        }
    }

    private func row(_ title: LocalizedStringKey, symbol: String, list: LibraryListID) -> some View {
        HStack {
            Label(title, systemImage: symbol)
            Spacer()
            Text(counts[list] ?? 0, format: .number)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .tag(list)
        #if os(macOS)
        .contextMenu {
            if list != .authors { CompleteBooksMenuItem(model: model, target: .list(list)) }
        }
        #endif
    }
}

/// The inline name field for a new collection at the end of the list.
struct NewCollectionRow: View {
    var model: WindowModel
    /// The collection it goes inside; nil for the top level.
    var parentID: UUID? = nil
    @Environment(\.library) private var library
    @State private var name = ""
    @State private var error: String?

    var body: some View {
        CollectionNameField(
            text: $name, error: error,
            onSubmit: {
                guard let library else { return }
                let parent = parentID.flatMap { library.collection(withID: $0) }
                if let problem = library.validateCollectionName(name, in: parent) {
                    error = problem.localizedDescription
                    return
                }
                do {
                    let created = try library.createCollection(named: name, in: parent)
                    close()
                    model.selectedBookID = nil
                    NotificationCenter.default.post(name: .selectCollection, object: created.id)
                } catch {
                    self.error = error.localizedDescription
                }
            },
            onCancel: close
        )
    }

    private func close() {
        model.isCreatingCollection = false
        model.creatingCollectionIn = nil
    }
}

extension Notification.Name {
    /// Posted with a collection id after it was created, so the window can select it.
    static let selectCollection = Notification.Name("local.buchhalter.selectCollection")
}
