import AppKit
import SwiftUI
import BuchhalterCore

// Mac-only: agents connect to the Mac app; iOS has no server.

/// The Agents tab: the checkbox that lets agents use the library, the
/// server's status, and the lines to add Buchhalter to an agent.
struct AgentsSettingsPane: View {
    @Environment(AgentServer.self) private var server
    @Environment(\.locale) private var locale
    @State private var showsHelp = false

    private var messages: AgentMessages { AgentMessages(locale: locale) }
    private var lines: AgentSetupLines { AgentSetupLines(bundleURL: Bundle.main.bundleURL) }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            serverSection
            connectSection
            Text("Agents work on this Mac’s library, and their changes sync like yours. They never see the Google Books key and can’t change Settings.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, BookLookupSettingsPane.margin)
        .padding(.top, 24)
        .padding(.bottom, 28)
        .paneWidth(620)
        .sheet(isPresented: $showsHelp) { AgentsHelpSheet(lines: lines) }
    }

    // MARK: MCP Server

    private var serverSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("MCP Server").font(.system(size: 13, weight: .semibold))
            Toggle(isOn: Binding(get: { server.isEnabled }, set: { server.setEnabled($0) })) {
                Text("Let agents use the library").font(.system(size: 13))
            }
            .toggleStyle(.checkbox)
            Text("While Buchhalter is open, an agent such as Claude or Codex can do what you can do in the app: find and read books, add and edit them, track readings, keep collections, and look up covers and synopses.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.leading, 22)
            statusBox
            if server.status == .problem {
                HStack {
                    Spacer()
                    Button("Try Again") { server.retry() }
                }
            } else if server.status == .on, server.clientNames.isEmpty {
                Text("Add Buchhalter to your agent below, then ask it about your books.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var statusBox: some View {
        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 10, verticalSpacing: 6) {
            GridRow {
                label("Status")
                HStack(spacing: 6) {
                    Circle().fill(dotColor).frame(width: 8, height: 8).accessibilityHidden(true)
                    Text(verbatim: statusText)
                }
                .fontWeight(.semibold)
                .foregroundStyle(statusColor)
            }
            switch server.status {
            case .off:
                EmptyView()
            case .problem:
                GridRow {
                    label("Problem")
                    Text("The connection for agents couldn’t be opened. Agents can’t use the library until it starts.")
                        .fixedSize(horizontal: false, vertical: true)
                }
            case .on:
                if !server.clientNames.isEmpty {
                    GridRow {
                        label("Connected")
                        Text(verbatim: server.clientNames.formatted(.list(type: .and).locale(locale)))
                    }
                }
                GridRow {
                    label("Last change")
                    if let last = server.lastChange {
                        Text(verbatim: messages.lastChange(last.change, at: last.date))
                    } else {
                        Text(verbatim: messages.noneYet).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .font(.system(size: 12))
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
        .overlay {
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(server.status == .problem ? Theme.error.opacity(0.4) : Color.secondary.opacity(0.25))
        }
        .accessibilityElement(children: .contain)
    }

    private var statusText: String {
        switch server.status {
        case .off: messages.statusOff
        case .on: messages.statusOn(connected: server.clientNames.count)
        case .problem: messages.statusProblem
        }
    }

    private var dotColor: Color {
        switch server.status {
        case .off: .secondary
        case .on: Theme.accent
        case .problem: Theme.error
        }
    }

    private var statusColor: AnyShapeStyle {
        switch server.status {
        case .off: AnyShapeStyle(.secondary)
        case .on: AnyShapeStyle(Theme.tintText)
        case .problem: AnyShapeStyle(Theme.errorText)
        }
    }

    private func label(_ key: LocalizedStringKey) -> some View {
        Text(key)
            .foregroundStyle(.secondary)
            .frame(width: 110, alignment: .trailing)
            .gridColumnAlignment(.trailing)
    }

    // MARK: Connect an agent

    private var connectSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Connect an agent").font(.system(size: 13, weight: .semibold))
            Text("Add Buchhalter to your agent once. It connects by itself whenever Buchhalter is open.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 8) {
                setupRow("Claude Code", lines.claudeCode)
                setupRow("Claude Desktop", lines.claudeDesktop)
                setupRow("Codex", lines.codex)
            }
            Button("How to connect other agents…") { showsHelp = true }
                .buttonStyle(.link)
                .font(.system(size: 12))
                .padding(.leading, 120)
        }
    }

    private func setupRow(_ name: String, _ line: String) -> some View {
        GridRow {
            Text(verbatim: name)
                .font(.system(size: 13))
                .frame(width: 110, alignment: .trailing)
                .gridColumnAlignment(.trailing)
            AgentSetupLine(line: line)
        }
    }
}

/// A line to paste, in a monospaced box, with its Copy button.
struct AgentSetupLine: View {
    var line: String

    var body: some View {
        HStack(spacing: 10) {
            Text(verbatim: line)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
                .textSelection(.enabled)
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity, minHeight: 24, alignment: .leading)
                .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 5))
                .overlay { RoundedRectangle(cornerRadius: 5).strokeBorder(Color.secondary.opacity(0.3)) }
                .help(Text(verbatim: line))
            Button("Copy") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(line, forType: .string)
            }
        }
    }
}

/// How to connect other agents: what any MCP client needs.
struct AgentsHelpSheet: View {
    var lines: AgentSetupLines
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Connect Other Agents").font(.system(size: 13, weight: .bold))
            Text("Any agent that can start a local MCP server can use Buchhalter. Add a server with these settings:")
                .font(.system(size: 12))
                .fixedSize(horizontal: false, vertical: true)
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 10, verticalSpacing: 8) {
                GridRow {
                    Text("Command").foregroundStyle(.secondary).gridColumnAlignment(.trailing)
                    AgentSetupLine(line: lines.helperPath)
                }
                GridRow {
                    Text("Arguments").foregroundStyle(.secondary)
                    Text("None")
                }
                GridRow {
                    Text("Key").foregroundStyle(.secondary)
                    Text("None")
                }
            }
            .font(.system(size: 12))
            Text("The agent starts the command itself and talks to it over standard input and output. Buchhalter must be open, with “Let agents use the library” on.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 480)
    }
}

/// Fills `AgentsLine` for the sidebar: on while the server is, and a click
/// opens Settings on the Agents tab.
struct AgentsLineModifier: ViewModifier {
    @Environment(AgentServer.self) private var server
    @Environment(\.openSettings) private var openSettings
    @AppStorage(SyncDefaults.settingsTab) private var settingsTab = "bookLookup"

    func body(content: Content) -> some View {
        content.environment(\.agentsLine, AgentsLine(isOn: server.isEnabled, openSettings: {
            settingsTab = "agents"
            openSettings()
        }))
    }
}
