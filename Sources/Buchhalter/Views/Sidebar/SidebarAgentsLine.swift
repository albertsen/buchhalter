import SwiftUI

/// The line at the very bottom of the sidebar while the MCP server is on.
/// It says only that the server is on, never what agents do. A click
/// opens Settings on the MCP Server tab.
struct SidebarAgentsLine: View {
    @Environment(\.agentsLine) private var line

    var body: some View {
        Button {
            line.openSettings()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "powerplug")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.accent)
                    .accessibilityHidden(true)
                Text("MCP Server enabled (\(line.connected))")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(Text("Opens the MCP Server settings"))
    }
}
