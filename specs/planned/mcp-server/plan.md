# MCP Server — Plan

## Current State (audited 2026-11-23)

- `Library(context:undoManager: nil)` already saves through `change` without registering undo: agent calls need no new undo path.
- The Mac app is sandboxed without `com.apple.security.network.server`; it can neither listen nor read files outside its container and user-selected ones.
- In core, `String(localized:)` reads `Bundle.main`. An executable in `Buchhalter.app/Contents/MacOS/` gets the app bundle as `Bundle.main`, so a helper there finds the compiled catalog.
- `SidebarView`'s bottom inset holds the sync line and, on the Mac, New Collection.

## Research

- **MCP 2025-11-25** (modelcontextprotocol.io/specification/2025-11-25): stdio is newline-delimited JSON-RPC; `initialize` / `notifications/initialized`; `tools/list` (`name`, `title`, `description`, `inputSchema`, `annotations`), `tools/call` → `content` (`text`, `image` with `data`, `mimeType`), `isError`; `notifications/tools/list_changed` needs `tools.listChanged: true`. Annotations `readOnlyHint`, `destructiveHint`, `idempotentHint`, `openWorldHint` (since 2025-03-26).
- **MCP 2026-07-28** (its changelog) drops `initialize` and adds `server/discover`, which clients use on stdio "as a backward-compatibility probe". Answering it with JSON-RPC `-32601` makes a client fall back to `initialize`. We speak 2025-11-25 and accept 2025-06-18 and 2025-03-26.
- **Codex** (developers.openai.com/codex/mcp): `codex mcp add <name> -- <command>`.
- **Claude Desktop:** `mcpServers.<name>.command` in `claude_desktop_config.json`. **Claude Code:** `claude mcp add <name> -- <command>`.
- **Sandbox:** listening needs `com.apple.security.network.server`. Unix sockets in a container or group container can trigger the "access data from other apps" prompt for the responsible app (Terminal, Claude) on macOS 15+ (Developer Forums 784301, 788364). Loopback TCP needs no file access and no Local Network prompt.

## Decisions

1. **A stdio helper, `buchhalter-mcp`, in `Contents/MacOS/`, talking to the app over loopback TCP.** Not Streamable HTTP from the app: Claude Desktop's local config needs stdio, and a closed app could not explain itself. The helper is not sandboxed, so it can read a cover file for the agent.
2. **The helper owns the MCP session** (`initialize`, `ping`, `server/discover` → `-32601`, notifications). It forwards `tools/list` and `tools/call` to the app and answers them itself when the app can't be reached: `tools/list` from the same core catalog, `tools/call` with the not-open or off message as `isError`. Each forwarded call reconnects first if needed. On a connection that came up after an offline `tools/list`, it sends `notifications/tools/list_changed` (`listChanged: true`), so the list comes back in the app's language.
3. **App ↔ helper line protocol:** the same JSON-RPC lines. First line `buchhalter/hello` with `clientInfo` (name, version). The app answers `{state: "on"}` or `{state: "off"}` and closes when off; anything else as the first line (an HTTP request from a browser) closes the connection. Turning the server off sends `buchhalter/off` to every connection and closes it.
4. **Fixed port 47823 on 127.0.0.1,** overridable by `BUCHHALTER_MCP_PORT` for both processes (agents' smoke tests must never reach the user's running app). A failed bind is the spec's Problem state; Try Again binds again. The listener runs whenever the app runs, so "off" can be answered.
5. **Tool logic in core, transport at the edges.** Core gets the session, the tool catalog and the tool runner; the app gets only the listener and the status, the helper only stdin/stdout and the TCP client.
6. **Agents work on the main context with `undoManager: nil`,** one request at a time on the main actor, in arrival order across connections. No undo step, no confirmation (spec).
7. **Partial updates:** `update_book` takes only the fields given and goes through `updateDetails` for book fields, plus `setSynopsis` and `setCover` where those are given, so readings and collections are never rewritten by a field edit.
8. **Lookups keep their records per connection** (the last 200, by `record_id`). `fill_from_lookup` with `book_id` merges by `LookupMerge.merge` and saves only filled fields, returning the differing values for the agent to decide on; without `book_id` it adds a book (origin `assistant`, origin note the record id) with the cover and synopsis fetched as Complete does.
9. **Cover input:** `set_cover` takes `url` (downloaded by the app's `HTTPClient`) or `file`. The helper replaces `file` with `image_base64` before forwarding; the app never opens a path.
10. **Texts follow the app's language** because results and the online tool list come from the app. The helper's own texts follow the system language (a per-app language is in the sandbox container, which the helper must not read). Known limitation, documented.
11. **Ids are the models' UUIDs; dates are `yyyy-MM-dd`** in the app's calendar, stored as the start of that day like the UI does.
12. **Settings key `agentServerEnabled`** (UserDefaults, per Mac, default false), and `settingsTab` value `agents`.

## Components

Core, `Sources/BuchhalterCore/Agent/` (new):

- `JSONValue.swift`: a `Sendable`, `Codable` JSON enum with accessors for arguments.
- `JSONRPC.swift`: request, response, notification and error types; line decoding and encoding.
- `MCPSession.swift`: the helper's state machine. Messages in, messages out, a `Backend` protocol (`call(method:params:) async -> Result`, `isReachable`) for the app link; protocol version choice; offline answers.
- `AgentToolCatalog.swift`: every tool with its localized title and description, its JSON Schema and annotations; read tools `readOnlyHint`, every `delete_*` `destructiveHint`, lookups `openWorldHint`. Fixed order.
- `AgentTools.swift`: `@MainActor`, takes `Library`, `BookLookup`, an `HTTPClient` and the session's record cache; runs a call and returns `content` plus `isError`, using `LibraryError`'s messages. Also returns the action name and the title for "Last change".
- `AgentEncoding.swift`: book, reading, collection, author, list and edition records as `JSONValue`; the cover as JPEG at most 800 px (`CoverImage.thumbnail`).
- `AgentMessages.swift`: not open, off, duplicate ISBN (naming the existing book), unknown id, no source on, no cover, no synopsis.

Tools: `list_lists`, `list_books` (list or collection id, optional `query`; the list's sort), `get_book`, `get_cover`, `list_authors` (optional `query`), `list_author_books`; `add_book` (with `add_even_if_duplicate`), `update_book`, `delete_book`; `start_reading`, `finish_reading`, `abandon_reading`, `read_again`, `update_reading`, `delete_reading`, `clear_status`; `create_collection`, `rename_collection`, `delete_collection`, `move_collection`, `add_to_collection`, `remove_from_collection`; `set_sort_name`; `set_sort`, `reset_sort`, `set_view_mode`, `set_library_order`; `look_up_book`, `fill_from_lookup`, `find_cover`, `find_synopsis`, `set_cover`, `remove_cover`.

Helper, `Sources/BuchhalterMCP/` (new executable target, product `buchhalter-mcp`, Foundation, Network, BuchhalterCore):

- `main.swift`: stdin lines → `MCPSession` → stdout; logs on stderr.
- `AppLink.swift`: the `Backend` over `NWConnection` to 127.0.0.1, hello, reconnect, the `file` → `image_base64` rewrite.

Mac app:

- `Mac/AgentServer.swift` (new): `@MainActor @Observable`; the `NWListener` with `requiredLocalEndpoint` on 127.0.0.1, its connections, the state (off, on, problem), connected client names and the last change; `start`, `retry`, `setEnabled`.
- `Mac/AgentConnection.swift` (new): line framing on one `NWConnection`, hello, hands calls to `AgentTools` on the main actor, owns the record cache.
- `Mac/AgentsSettingsPane.swift`, `Mac/AgentsHelpSheet.swift` (new): the tab and the help sheet from the design; the connect lines use the running bundle's path, quoted.
- `Mac/SettingsView.swift`: the third tab. `Mac/BuchhalterMacApp.swift`: creates and starts `AgentServer`, injects it.
- `App/AgentsLine.swift` (new, shared): an environment value with `isOn` and `openSettings`, default off, so iOS never shows the line. `Views/Sidebar/SidebarView.swift` shows `SidebarAgentsLine` (new, `Views/Sidebar/`) below the sync line.
- `Resources/Buchhalter.entitlements`: `com.apple.security.network.server`.
- `Makefile`: builds `buchhalter-mcp`, copies it into `Contents/MacOS/`, signs it (`--options runtime`, no entitlements) before the bundle.
- `Resources/Localizable.xcstrings`: every new text in German.
- `AGENTS.md`: a rule that a new user capability adds its agent tool in the same change; `docs/dev/agents.md` (new) at archive time.

## Testing

- `JSONRPCTests`: lines round-trip; a non-JSON first line is rejected.
- `MCPSessionTests`: `initialize` picks the client's version when supported, else 2025-11-25; `server/discover` gives `-32601`; offline `tools/list` is the catalog and `tools/call` gives the not-open text; off gives the off text; reconnect sends `list_changed` once.
- `AgentToolCatalogTests`: names unique and ordered, every schema an object, each `delete_*` destructive and each read tool read-only, every tool handled by `AgentTools`.
- `AgentToolsTests` (in-memory container, fake lookup services and HTTP): each tool's effect and errors; a duplicate ISBN adds nothing until `add_even_if_duplicate`; `update_book` leaves readings and collections; no undo registration on a given undo manager; `fill_from_lookup` fills only empty fields and reports differences; `set_cover` from `image_base64` normalizes.
- One smoke run by the agent: `.build/release/buchhalter` with `BUCHHALTER_HOME` a scratch folder, `BUCHHALTER_MCP_PORT=47999` and `-agentServerEnabled YES`, and `buchhalter-mcp` with the same port fed `initialize`, `tools/list` and `list_books`.

## Risks

- A smoke test without `BUCHHALTER_MCP_PORT` would reach the user's running app and real library.
- Signing the bundle before the helper invalidates the seal; the helper must be signed first.
- Model objects stay on the main actor; connections pass `JSONValue` only.
- A request in flight when the server is turned off must still get an answer before the close, or the agent hangs.
