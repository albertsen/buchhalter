import Foundation

/// The link between `buchhalter-mcp` and the running app: JSON-RPC lines over
/// TCP on 127.0.0.1. The helper's first line is `hello` with the agent's name;
/// the app answers `{"state": "on"}` or `{"state": "off"}` and closes when
/// off. Anything else as the first line, such as an HTTP request a web page
/// sends to localhost, closes the connection. Turning the server off sends
/// `off` to every helper and closes.
public enum AgentLink {
    /// Fixed, so the helper finds the app without reading its container.
    public static let defaultPort: UInt16 = 47823
    public static let portVariable = "BUCHHALTER_MCP_PORT"

    public static let hello = "buchhalter/hello"
    public static let off = "buchhalter/off"

    /// `BUCHHALTER_MCP_PORT` overrides the port for both sides, so a test run
    /// never reaches the user's running app.
    public static func port(environment: [String: String] = ProcessInfo.processInfo.environment) -> UInt16 {
        environment[portVariable].flatMap(UInt16.init) ?? defaultPort
    }

    public static func helloResult(on: Bool) -> JSONValue {
        .fields([("state", .string(on ? "on" : "off"))])
    }
}

/// The lines Settings → MCP Server offers to copy, for the helper inside the
/// copy of Buchhalter that is running.
public struct AgentSetupLines: Sendable, Equatable {
    public var helperPath: String

    public init(helperPath: String) {
        self.helperPath = helperPath
    }

    /// The helper inside an app bundle.
    public init(bundleURL: URL) {
        helperPath = bundleURL.appending(path: "Contents/MacOS/buchhalter-mcp").path
    }

    /// For the Terminal. User scope, so every project has it, not only the current folder.
    public var claudeCode: String { "claude mcp add --scope user buchhalter -- \(shellQuoted)" }

    /// The entry for `mcpServers` in Claude Desktop's `claude_desktop_config.json`.
    public var claudeDesktop: String {
        let command = JSONValue.string(helperPath).encodedString()
        return "\"buchhalter\": { \"command\": \(command) }"
    }

    public var codex: String { "codex mcp add buchhalter -- \(shellQuoted)" }

    /// The path as one shell word: plain when it is safe, else in single quotes.
    var shellQuoted: String {
        let safe = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789/._-+")
        if !helperPath.isEmpty, helperPath.unicodeScalars.allSatisfy(safe.contains) { return helperPath }
        return "'" + helperPath.replacingOccurrences(of: "'", with: #"'\''"#) + "'"
    }
}
