import SwiftUI

/// Whether the sidebar shows "Agents can use the library", and what a click
/// on it does. Only the Mac runs an MCP server and fills it in; the default
/// is off, so iOS never shows the line.
struct AgentsLine {
    var isOn = false
    /// Opens Settings on the Agents tab.
    var openSettings: () -> Void = {}
}

extension EnvironmentValues {
    @Entry var agentsLine = AgentsLine()
}
