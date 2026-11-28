import SwiftUI
import BuchhalterCore

extension EnvironmentValues {
    /// The Mac app's Complete Books runner. Nil on iOS, which runs none, so
    /// its line, menu items and editor hooks stay away there.
    @Entry var completionRunner: CompletionRunner? = nil
}

/// What the menu's "Complete Books in “…”…" needs from the window, built by
/// `RootView` for the open list or author.
struct CompleteBooksMenuState {
    /// Nil with Authors open and no author chosen: the item is off.
    var target: CompletionTarget?
    /// The list's or author's name.
    var name: String
    var isAuthor: Bool
    var open: () -> Void
}

extension FocusedValues {
    @Entry var completeBooksMenu: CompleteBooksMenuState?
}
