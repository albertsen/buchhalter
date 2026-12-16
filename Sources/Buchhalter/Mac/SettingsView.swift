import SwiftUI
import AppKit

// Mac-only: the `Settings` scene's content. The panes themselves are shared-ready.

/// The Settings window: Book Lookup, Shops, iCloud and MCP Server. The selected tab is
/// stored so the sidebar's sync and MCP server lines can open theirs.
struct SettingsView: View {
    @Environment(BookSources.self) private var sources
    @AppStorage(SyncDefaults.settingsTab) private var tab = "bookLookup"

    var body: some View {
        TabView(selection: $tab) {
            Tab("Book Lookup", systemImage: "magnifyingglass", value: "bookLookup") {
                BookLookupSettingsPane()
            }
            Tab("Shops", systemImage: "cart", value: "shops") {
                ShopsSettingsPane()
            }
            Tab("iCloud", systemImage: "icloud", value: "iCloud") {
                ICloudSettingsPane()
            }
            Tab("MCP Server", systemImage: "powerplug", value: "agents") {
                AgentsSettingsPane()
            }
        }
        .frame(width: 620)
        // "The key works. Google Books is now on" gives way to "…is on" once the window has been closed.
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.willCloseNotification)) { note in
            if (note.object as? NSWindow)?.isSheet == false { sources.justSavedKey = false }
        }
    }
}
