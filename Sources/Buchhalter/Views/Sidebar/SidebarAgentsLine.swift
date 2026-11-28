import SwiftUI

/// The line at the very bottom of the sidebar while the MCP server is on.
/// It says only that agents may use the library, never what they do. A
/// click opens Settings on the Agents tab.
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
                Text("Agents can use the library")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(Text("Opens the Agents settings"))
    }
}
