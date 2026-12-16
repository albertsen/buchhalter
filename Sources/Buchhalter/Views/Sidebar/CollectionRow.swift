import SwiftUI
import BuchhalterCore

/// A collection in the sidebar, and on iOS in the collection it is inside:
/// name and count, an inline rename field, a context menu, and on the Mac a
/// triangle and a drop target.
struct CollectionRow: View {
    @Environment(\.library) private var library
    var model: WindowModel
    var collection: Collection
    var tree: CollectionTree
    var count: Int
    /// The Mac sidebar's indentation; 0 at the top level.
    var level = 0
    /// The Mac sidebar's triangle: whether it is open. Nil on a collection
    /// with nothing inside. It sits in the sidebar's margin, so it moves nothing.
    var isOpen: Bool? = nil
    var toggle: () -> Void = {}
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
                #if os(macOS)
                .padding(.leading, Self.indent(level))
                #endif
            } else {
                row
            }
        }
        .contextMenu { menu }
    }

    static func indent(_ level: Int) -> CGFloat { CGFloat(level) * 16 }
    private static let triangleWidth: CGFloat = 12

    private var row: some View {
        HStack(spacing: 6) {
            Label(collection.name, systemImage: "folder")
                .lineLimit(1)
            Spacer()
            Text(count, format: .number)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        #if os(macOS)
        .padding(.leading, Self.indent(level))
        #endif
        .padding(.vertical, 1)
        .background(isDropTarget ? Theme.accent.opacity(0.25) : Color.clear, in: RoundedRectangle(cornerRadius: 5))
        #if os(macOS)
        .draggable(LibraryDragItem(kind: .collection, id: collection.id))
        #endif
        .dropDestination(for: LibraryDragItem.self) { items, _ in
            drop(items)
        } isTargeted: { isDropTarget = $0 }
        #if os(macOS)
        // Left of the folder, in the margin: the top level lines up with the
        // Library rows, with or without a triangle.
        .overlay(alignment: .leading) {
            triangle.offset(x: Self.indent(level) - Self.triangleWidth)
        }
        #endif
    }

    #if os(macOS)
    @ViewBuilder
    private var triangle: some View {
        if let isOpen {
            Button(action: toggle) {
                Image(systemName: isOpen ? "chevron.down" : "chevron.right")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: Self.triangleWidth, height: 14)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isOpen ? Text("Hide Collections Inside") : Text("Show Collections Inside"))
        }
    }
    #endif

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

    @ViewBuilder
    private var menu: some View {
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
