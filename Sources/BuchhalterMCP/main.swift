import Foundation
import BuchhalterCore

// `buchhalter-mcp`: the MCP server an agent starts (Claude Code, Claude
// Desktop, Codex). It lives in Buchhalter.app/Contents/MacOS, so
// `Bundle.main` is the app and its texts come from the app's catalog. It
// speaks MCP on stdin and stdout and hands the tools to the running app;
// stdout carries nothing but protocol lines.

let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
let session = MCPSession(backend: AppLink(port: AgentLink.port()), version: version)

do {
    for try await line in FileHandle.standardInput.bytes.lines {
        for message in await session.handle(line: Data(line.utf8)) {
            FileHandle.standardOutput.write(message.line)
        }
    }
} catch {
    FileHandle.standardError.write(Data("buchhalter-mcp: \(error)\n".utf8))
}
