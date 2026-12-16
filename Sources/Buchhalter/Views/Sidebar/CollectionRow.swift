import SwiftUI
import BuchhalterCore

/// A collection in the sidebar, and on iOS in the collection it is inside:
/// name and count, an inline rename field and a drop target. On the Mac the
/// sidebar's list gives it its context menu and folds it.
struct CollectionRow: View {
    @Environment(\.library) private var library
    var model: WindowModel
    var collection: Collection
    var tree: CollectionTree
    var count: Int
    /// Whether the row itself marks that there are collections inside. Off in
    /// an open collection, where every row is a link with the system's chevron.
    var marksInside = false
    @State private var name = ""
    @State private var error: String?
    @State private var isDropTarget = false

    var body: some View {
        Group {
            if model.renamingCollectionID == collection.id {
                CollectionNameField(
                    text: $name, error: error,
                    onSubmit: rename,
                    onCancel: { model.renamingCollectionID = nil }
                )
                .onAppear { name = collection.name; error = nil }
            } else {
                row
            }
        }
        #if os(iOS)
        .contextMenu { CollectionMenu(model: model, collection: collection, tree: tree) }
        #endif
    }

    private var row: some View {
        HStack(spacing: 6) {
            Label(collection.name, systemImage: "folder")
                .lineLimit(1)
            Spacer()
            Text(count, format: .number)
                .foregroundStyle(.secondary)
                .monospacedDigit()
            #if os(iOS)
            if marksInside {
                InsideMark(isShown: !tree.children(of: collection).isEmpty)
            }
            #endif
        }
        .padding(.vertical, 1)
        .background(isDropTarget ? Theme.accent.opacity(0.25) : Color.clear, in: RoundedRectangle(cornerRadius: 5))
        #if os(macOS)
        .draggable(LibraryDragItem(kind: .collection, id: collection.id))
        #endif
        .dropDestination(for: LibraryDragItem.self) { items, _ in
            drop(items)
        } isTargeted: { isDropTarget = $0 }
    }

    /// A book goes into the collection; a collection moves inside it, unless
    /// that would put it inside itself or it is there already.
    private func drop(_ items: [LibraryDragItem]) -> Bool {
        guard let library else { return false }
        model.attempt {
            for item in items {
                switch item.kind {
                case .book:
                    if let book = library.book(withID: item.id) { try library.add(book, to: collection) }
                case .collection:
                    guard let dragged = library.collection(withID: item.id),
                          tree.canMove(dragged, into: collection),
                          tree.parent(of: dragged) !== collection else { continue }
                    try library.moveCollection(dragged, into: collection)
                }
            }
        }
        return true
    }

    private func rename() {
        guard let library else { return }
        do {
            try library.renameCollection(collection, to: name)
            model.renamingCollectionID = nil
        } catch {
            self.error = error.localizedDescription
        }
    }
}

#if os(iOS)
/// The ">" after the count of a sidebar row with collections inside. It keeps
/// its room when hidden, so the counts stay in one column.
struct InsideMark: View {
    var isShown: Bool

    var body: some View {
        Image(systemName: "chevron.right")
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.tertiary)
            .opacity(isShown ? 1 : 0)
            .accessibilityHidden(!isShown)
            .accessibilityLabel("Has collections inside")
    }
}
#endif

/// What a right click (or long press) on a collection offers.
struct CollectionMenu: View {
    @Environment(\.library) private var library
    var model: WindowModel
    var collection: Collection
    var tree: CollectionTree

    var body: some View {
        #if os(macOS)
        CompleteBooksMenuItem(model: model, target: .list(.collection(collection.id)))
        Divider()
        Button("New Collection Inside\u{2026}") {
            model.isCreatingCollection = false
            model.creatingCollectionIn = collection.id
        }
        #else
        Button("New Collection Inside\u{2026}") { model.sheet = .newCollectionInside(collection.id) }
        #endif
        Menu("Move To") {
            destination(nil, title: Text("Top Level"))
            ForEach(tree.moveTargets(for: collection)) { target in
                destination(target, title: Text(verbatim: tree.pathName(of: target)))
            }
        }
        Divider()
        Button("Rename") { model.renamingCollectionID = collection.id }
        Button("Delete Collection\u{2026}", role: .destructive) { model.pendingDeleteCollectionID = collection.id }
    }

    /// One place in "Move To", checked where the collection is now.
    private func destination(_ parent: Collection?, title: Text) -> some View {
        let isCurrent = tree.parent(of: collection) === parent
        return Toggle(isOn: Binding(
            get: { isCurrent },
            set: { _ in
                guard !isCurrent else { return }
                model.attempt { try library?.moveCollection(collection, into: parent) }
            }
        )) { title }
    }
}

/// A text field with an error line. Return submits, Esc cancels.
struct CollectionNameField: View {
    @Binding var text: String
    var error: String?
    var onSubmit: () -> Void
    var onCancel: () -> Void
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            TextField("Name", text: $text)
                .textFieldStyle(.roundedBorder)
                .focused($focused)
                .onSubmit(onSubmit)
                #if os(macOS)
                .onExitCommand(perform: onCancel)
                #endif
                .accessibilityLabel("Collection name")
            if let error {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(Theme.error)
            }
        }
        .onAppear { focused = true }
    }
}
