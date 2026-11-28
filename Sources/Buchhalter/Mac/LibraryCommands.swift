import SwiftUI
import BuchhalterCore

// Mac-only: menu commands.

/// ⌘N Add Book… replaces the standard New item, with ⇧⌘N Scan Barcode… below
/// it; ⌘F focuses the search field.
struct LibraryCommands: Commands {
    @FocusedValue(\.windowModel) private var model
    @FocusedValue(\.completeBooksMenu) private var completeBooks
    var completion: CompletionRunner

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("Add Book…") { model?.sheet = .addBook }
                .keyboardShortcut("n", modifiers: .command)
                .disabled(model == nil)
            Button("Scan Barcode…") { model?.sheet = .scanBarcode }
                .keyboardShortcut("n", modifiers: [.command, .shift])
                .disabled(model == nil)
            Divider()
            Button(completeBooksTitle) { completeBooks?.open() }
                .disabled(completeBooks?.target == nil || completion.run != nil)
        }
        CommandGroup(after: .textEditing) {
            Button("Find") { model?.isSearchFocused = true }
                .keyboardShortcut("f", modifiers: .command)
                .disabled(model == nil)
        }
    }

    /// Names the open list or author: "Complete Books in “Read in 2026”…".
    private var completeBooksTitle: String {
        guard let menu = completeBooks, menu.target != nil, !menu.name.isEmpty else {
            return String(localized: "Complete Books…")
        }
        let name = menu.name
        return menu.isAuthor
            ? String(localized: "Complete Books by \(name)…")
            : String(localized: "Complete Books in “\(name)”…")
    }
}
