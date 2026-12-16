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

    /// Folds a collection out or in; one with nothing inside stays as it is.
    private func toggleOpen(_ id: UUID) {
        guard collections.contains(where: { $0.parent?.id == id }) else { return }
        setOpen(id, !openIDs.contains(id))
    }

    @ViewBuilder
    private func rowMenu(_ list: LibraryListID?) -> some View {
        switch list {
        case .collection(let id):
            if let collection = collections.first(where: { $0.id == id }) {
                CollectionMenu(model: model, collection: collection, tree: CollectionTree(collections))
            }
        case .authors, nil:
            EmptyView()
        case let list?:
            CompleteBooksMenuItem(model: model, target: .list(list))
        }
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
        // The list's menu, not the rows': only this way does a double click
        // reach a row without breaking its selection.
        .contextMenu(forSelectionType: LibraryListID.self) { ids in
            rowMenu(ids.first)
        } primaryAction: { ids in
            if case .collection(let id) = ids.first { toggleOpen(id) }
        }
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
    private var collectionRows: some View {
        let tree = CollectionTree(collections)
        return Group {
            CollectionLevel(
                model: model, tree: tree, parent: nil, counts: counts,
                isOpen: { id in Binding(get: { openIDs.contains(id) }, set: { setOpen(id, $0) }) }
            )
            if model.isCreatingCollection { NewCollectionRow(model: model) }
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
            CollectionRow(model: model, collection: collection, tree: tree, count: counts[.collection(collection.id)] ?? 0, marksInside: true)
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
            #if os(iOS)
            InsideMark(isShown: false)
            #endif
        }
        .tag(list)
    }
}

#if os(macOS)
/// The collections inside `parent` (the top level for nil), each folding out to
/// its own level. The system draws the triangles and indents the levels.
private struct CollectionLevel: View {
    @Environment(\.library) private var library
    var model: WindowModel
    var tree: CollectionTree
    var parent: Collection?
    var counts: [LibraryListID: Int]
    var isOpen: (UUID) -> Binding<Bool>

    var body: some View {
        let siblings = tree.children(of: parent)
        ForEach(siblings) { collection in
            // A collection with nothing inside yet gets a triangle for the name field.
            if !tree.children(of: collection).isEmpty || model.creatingCollectionIn == collection.id {
                DisclosureGroup(isExpanded: isOpen(collection.id)) {
                    CollectionLevel(model: model, tree: tree, parent: collection, counts: counts, isOpen: isOpen)
                    if model.creatingCollectionIn == collection.id {
                        NewCollectionRow(model: model, parentID: collection.id)
                    }
                } label: {
                    row(collection)
                }
            } else {
                row(collection)
            }
        }
        // A drop between rows: in front of the row below, or last on this level.
        .dropDestination(for: LibraryDragItem.self) { items, index in
            model.attempt {
                for item in items where item.kind == .collection {
                    guard let library, let dragged = library.collection(withID: item.id),
                          tree.canMove(dragged, into: parent) else { continue }
                    if siblings.indices.contains(index) {
                        try library.placeCollection(dragged, before: siblings[index])
                    } else {
                        try library.moveCollection(dragged, into: parent)
                    }
                }
            }
        }
    }

    private func row(_ collection: Collection) -> some View {
        CollectionRow(model: model, collection: collection, tree: tree, count: counts[.collection(collection.id)] ?? 0)
            .tag(LibraryListID.collection(collection.id))
    }
}
#endif

/// The inline name field for a new collection at the end of its level.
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
