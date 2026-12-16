# MCP server

While Buchhalter is open on the Mac, an agent (Claude Code, Claude Desktop, Codex or any MCP client) can do with the library what the window can do. iOS has no server.

## Parts

| Part | Where | Job |
|---|---|---|
| `buchhalter-mcp` | `Sources/BuchhalterMCP/`, in the bundle at `Contents/MacOS/` | The stdio MCP server the agent starts. Not sandboxed, so it can read a cover file. Signed before the bundle, whose seal covers it |
| Core | `Sources/BuchhalterCore/Agent/` | `MCPSession` (the helper's protocol state), `AgentToolCatalog` (the tools), `AgentTools` (runs them), `AgentLink` (helper ↔ app), `AgentMessages`, `AgentEncoding`, `DesktopExtension` |
| App | `Sources/Buchhalter/Mac/Agent*.swift` | `AgentServer` (listener, connections, status), `AgentConnection`, Settings → MCP Server |

The app needs the `com.apple.security.network.server` entitlement to listen.

## Protocol

- MCP 2025-11-25 over stdio; 2025-06-18 and 2025-03-26 are accepted. `server/discover` (2026-07-28) gets "method not found", so a newer client falls back to `initialize`.
- Helper and app speak JSON-RPC lines over TCP on 127.0.0.1, port 47823. `BUCHHALTER_MCP_PORT` changes it for both.
- The helper's first line is `buchhalter/hello` with the agent's name. The app answers on or off. Any other first line closes the connection, so a web page's request to localhost gets nothing.
- The helper owns the MCP session. While the app is closed or the server off, it lists the tools itself and answers each call with the reason. Once the app answers again, it sends `notifications/tools/list_changed`, so the list comes back in the app's language.
- The listener runs whenever the app runs. "MCP Server enabled" (`agentServerEnabled`, per Mac, off by default) decides whether a helper may use the library. Turning it off lets a running call finish, then disconnects every agent.

## Tools

- A feature that adds something the user can do in the window adds its tool to `AgentToolCatalog` and `AgentTools`. Each tool is a read, a change or a delete, which sets its MCP annotations.
- Calls run on the main context through `Library` without an undo manager: saved at once, not on the window's undo stack. One connection's calls run one at a time, in order.
- Collections nest: `list_lists` gives each with `parent_id` and `path`, in tree order; `create_collection` takes `parent_id`; `move_collection` takes `parent_id` (empty for the top level), `position` among siblings, or both; `delete_collection` takes the collections inside with it, and with `books` also their books (`only_here` or `all`; the default keeps them). `remove_from_collection` refuses, and changes nothing, for a book that is only in a collection inside the given one.
- `list_shops` and `set_shops` (the whole list, or `restore_defaults`; delete kind, because it can remove shops). `get_book` adds `shop_links`.
- `look_up_book` with `query` runs the window's book search (`BookLookup.search`, all sources that are on); with `isbn` or `title` it runs like Complete.
- Lookup results are kept per connection (the last 200, by `record_id`) for `fill_from_lookup`. A book added from one has origin `assistant` and the record id as origin note.
- `set_cover` takes a URL or a file. The helper turns a file into `image_base64`; the app never opens a path.

## Interface

- Settings → MCP Server: the checkbox, the status, the number of connected agents, the last change since launch, the lines that add the running copy's helper to Claude Code and Codex, and Add to Claude Desktop…, which writes `Buchhalter.mcpb` (`DesktopExtension`: a manifest naming that helper, and the app's icon) to the temporary folder and opens it with Claude Desktop, which asks to install it. The extension holds no copy of the helper, so it needs no update with the app; moving the app means adding it again. Another copy holding the port shows as a problem with Try Again.
- While the server is on, the sidebar's bottom shows "MCP Server enabled (n)", which opens that tab.
- Results and the tool list follow the app's language. The helper's own messages follow the system language, because a per-app language is stored in the sandbox container.

## Testing

`AgentProtocolTests` and `AgentToolsTests` cover the session, the catalog and every tool. A run against a real app needs `BUCHHALTER_HOME` set to a scratch folder and the same other `BUCHHALTER_MCP_PORT` for app and helper, or it reaches the user's running app and library.
