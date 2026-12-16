import AppKit
import SwiftUI
import BuchhalterCore

// Mac-only: agents connect to the Mac app; iOS has no server.

/// The MCP Server tab: the MCP Server enabled checkbox, the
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
                Text("MCP Server enabled").font(.system(size: 13))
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
            // Always there, with just the number: 0 while the server is off.
            GridRow {
                label("Connected")
                Text(server.status == .on ? server.clientNames.count : 0, format: .number)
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
        case .on: messages.statusOn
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
                GridRow(alignment: .firstTextBaseline) {
                    agentName("Claude Desktop")
                    ClaudeDesktopButton(helperPath: lines.helperPath)
                }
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
            agentName(name)
            AgentSetupLine(line: line)
        }
    }

    private func agentName(_ name: String) -> some View {
        Text(verbatim: name)
            .font(.system(size: 13))
            .frame(width: 110, alignment: .trailing)
            .gridColumnAlignment(.trailing)
    }
}

/// Writes the desktop extension and opens it with Claude Desktop, which asks
/// the user to install it.
private struct ClaudeDesktopButton: View {
    var helperPath: String
    @Environment(\.locale) private var locale
    @State private var claude = Self.findClaude()
    @State private var failed = false

    private static func findClaude() -> URL? {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.anthropic.claudefordesktop")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Button("Add to Claude Desktop…") { add() }
                .disabled(claude == nil)
            // Always one of the three, so nothing moves when it changes.
            note
                .font(.system(size: 11))
                .fixedSize(horizontal: false, vertical: true)
        }
        // Claude Desktop may have been installed while the window was open.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            claude = Self.findClaude()
        }
    }

    @ViewBuilder
    private var note: some View {
        if claude == nil {
            Text("Claude Desktop isn’t installed.").foregroundStyle(.secondary)
        } else if failed {
            Text("Claude Desktop couldn’t be opened.").foregroundStyle(Theme.errorText)
        } else {
            Text("Claude Desktop then asks you to install it.").foregroundStyle(.secondary)
        }
    }

    private func add() {
        guard let claude else { return }
        failed = false
        do {
            let folder = FileManager.default.temporaryDirectory.appending(path: "ClaudeDesktop", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let file = folder.appending(path: DesktopExtension.fileName)
            let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
            let bundle = DesktopExtension(helperPath: helperPath, appVersion: version, icon: Self.icon(), locale: locale)
            try bundle.data.write(to: file, options: .atomic)
            NSWorkspace.shared.open([file], withApplicationAt: claude, configuration: NSWorkspace.OpenConfiguration()) { @Sendable _, error in
                if error != nil {
                    Task { @MainActor in failed = true }
                }
            }
        } catch {
            failed = true
        }
    }

    /// The app's icon as a PNG.
    private static func icon() -> Data? {
        let size = 256
        guard let image = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ), let context = NSGraphicsContext(bitmapImageRep: image) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = context
        NSApplication.shared.applicationIconImage.draw(in: NSRect(x: 0, y: 0, width: size, height: size))
        return image.representation(using: .png, properties: [:])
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
            Text("The agent starts the command itself and talks to it over standard input and output. Buchhalter must be open, with “MCP Server enabled” turned on.")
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
/// opens Settings on the MCP Server tab.
struct AgentsLineModifier: ViewModifier {
    @Environment(AgentServer.self) private var server
    @Environment(\.openSettings) private var openSettings
    @AppStorage(SyncDefaults.settingsTab) private var settingsTab = "bookLookup"

    func body(content: Content) -> some View {
        content.environment(\.agentsLine, AgentsLine(isOn: server.isEnabled, connected: server.clientNames.count, openSettings: {
            settingsTab = "agents"
            openSettings()
        }))
    }
}
