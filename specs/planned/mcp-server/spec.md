# MCP Server

While Buchhalter is open on the Mac, an agent such as Claude Code, Claude Desktop or Codex can do everything with the library that the app's window can do, through an MCP server.

Design: https://claude.ai/artifact/KWjhfRAqkfyM8d4sYB3ggT (section "MCP Server")

## Problem

1. Bulk work on the library is click by click: setting the status of 30 books read last year, filling missing synopses, sorting a stack of new books into collections.
2. An agent cannot answer questions about the library ("What did I read in 2019 that I rated 5 stars?", "Which Thomas Mann have I not read yet?") because it cannot see it.

## Experience

### Turning it on

Settings gets a third tab after Book Lookup and iCloud: `MCP Server` / `MCP-Server`. Its section `MCP Server` / `MCP-Server` has one checkbox, "MCP Server enabled" / "MCP-Server aktiviert", off on a new Mac. Under it: "While Buchhalter is open, an agent such as Claude or Codex can do what you can do in the app: find and read books, add and edit them, track readings, keep collections, and look up covers and synopses." / "Solange Buchhalter geöffnet ist, kann ein Agent wie Claude oder Codex alles tun, was du in der App tun kannst: Bücher finden und lesen, hinzufügen und bearbeiten, Lektüren festhalten, Sammlungen pflegen und Cover und Klappentexte suchen."

The choice is kept per Mac and survives a relaunch. With it on, the server starts with Buchhalter and stops when Buchhalter quits. Turning it off disconnects every agent at once.

The footnote reads "Agents work on this Mac’s library, and their changes sync like yours. They never see the Google Books key and can’t change Settings." / "Agenten arbeiten mit der Bibliothek dieses Macs, ihre Änderungen werden wie deine synchronisiert. Sie sehen nie den Google-Books-Schlüssel und können die Einstellungen nicht ändern."

### Status

A status box like the one in the iCloud tab. In every state its second row is `Connected` / `Verbunden` with the number of connected agents only: 0, 1, 2 (0 while the server is off or has a problem).

| State | Status line | Below |
|---|---|---|
| Off | ● grey "Off" / "Aus" | — |
| On, nothing connected | ● green "On" / "An" | Connected: 0. Last change: "None yet" / "Noch keine". Hint: "Add Buchhalter to your agent below, then ask it about your books." / "Füge Buchhalter unten zu deinem Agenten hinzu und frag ihn dann nach deinen Büchern." |
| On, connected | ● green "On" / "An" | Connected: the number, "1", "2". Last change: the day, the time and the change, as the app names it, with the book or collection ("Today, 14:32 · Add Book: “Der Zauberberg”" / "Heute, 14:32 · Buch hinzufügen: „Der Zauberberg“") |
| Problem | ● red "Can’t start the MCP server" / "MCP-Server kann nicht starten" | "The connection for agents couldn’t be opened. Agents can’t use the library until it starts." / "Die Verbindung für Agenten konnte nicht geöffnet werden. Agenten können die Bibliothek erst verwenden, wenn sie startet." and a `Try Again` / `Erneut versuchen` button |

The box updates while the tab is open. "Last change" covers the time since Buchhalter was opened; reading the library is not a change.

### Connecting an agent

The section `Connect an agent` / `Einen Agenten verbinden`: "Add Buchhalter to your agent once. It connects by itself whenever Buchhalter is open." / "Füge Buchhalter einmal zu deinem Agenten hinzu. Er verbindet sich von selbst, wenn Buchhalter geöffnet ist."

Three rows, each with the line to paste and a `Copy` / `Kopieren` button:

- **Claude Code:** a `claude mcp add --scope user buchhalter -- …` command for the Terminal (user scope, so every project has it).
- **Claude Desktop:** the `"buchhalter"` entry for Claude Desktop's configuration file.
- **Codex:** a `codex mcp add buchhalter -- …` command for the Terminal.

The lines name the copy of Buchhalter that is running (`/Applications/Buchhalter.app` or `build/Buchhalter.app`), so after `make install` the line changes. They are the same whether the checkbox is on or off. `How to connect other agents…` / `Andere Agenten verbinden…` opens a short help sheet with the general settings any MCP client needs (the command to start, no arguments, no key) and a `Done` / `Fertig` button.

Only agents running on this Mac can connect. Nothing is reachable from the network, and no key or password is needed.

### In the main window

While the server is on, the bottom of the sidebar shows a line with the server icon and the number of connected agents in brackets: "MCP Server enabled (1)" / "MCP-Server aktiviert (1)", "(0)" when none is. It shows whether or not an agent is connected and whatever the agents do. A click opens Settings → MCP Server. When the iCloud line shows too, the agents line sits below it. Turning the server off removes the line.

Nothing else in the window shows what agents do: no progress, no alerts, no badges. Their changes appear in the lists and the detail as a change synced from another device does.

### What an agent can do

The same as the window, with the same rules and the same error messages (a collection name that is taken, a finish date before the start, an invalid ISBN):

- **Read:** the Library lists (Reading, Want to Read, Read, All Books) and the collections, each in its own sort; Authors with their book counts and an author's books, oldest first; search as the search field does (ignoring case and accents); a book with all its fields, its authors in order, its readings with dates, stars and notes, its collections, its synopsis and its cover as an image.
- **Books:** add a book with any of its fields, edit fields, delete a book. Adding a book whose ISBN is already in the library does not add it: the agent is told which book has that ISBN and can add it anyway in a second request, as Add Anyway does after a scan.
- **Readings:** Start Reading, Finish Reading (date, half stars, notes), Abandon, Read Again, edit a reading's dates, stars and notes, delete a reading, clear the status.
- **Collections:** create, rename, delete, reorder; add and remove books.
- **Authors:** edit an author's sort name (Edit Sorted As).
- **Lists:** change a list's or collection's sort levels and List/Grid view, reset a sort, change the order of the Library rows.
- **Lookup:** look up by ISBN or by title and author in the sources that are on, in the user's order. The agent gets the matching editions with their source and fills a new or existing book from one. Filling works like Complete: empty fields are filled, and the agent decides on a field that differs. Find Cover and Find Synopsis work as from the row menu and end in the same "No cover found" and "No synopsis found" answers. With every source off, lookups answer that no source is on.
- **Covers:** set a cover from a web address or from an image file on the Mac (normalized like a pasted cover), or remove it.

A book an agent adds counts as added by an agent; it looks like any other book.

### Deleting

Deleting a book, a reading or a collection is marked as a destructive action for the agent, so the agent asks before doing it, in its own way. Buchhalter shows no confirmation of its own and runs a deletion the moment it arrives.

### No undo in Buchhalter

An agent's changes are not on Edit → Undo. ⌘Z in the window undoes only the user's own steps, never an agent's change, and an agent's change does not clear the user's undo steps. To take back an agent's change, the user asks the agent.

### When the window is busy

An agent's change lands whatever the window is doing. An editor or Finish Reading sheet that is open on the same book keeps what it shows; Save writes that, over the agent's change. A field being edited in place in the detail does the same. A book an agent deletes while it is selected leaves the detail empty, as a deletion from another device does.

### Language

Everything an agent receives is in the app's language: the descriptions of what it can do, results, status names ("Want to Read" / "Möchte ich lesen"), dates, and errors. With the app in German, the agent gets German texts. Book data is never translated.

### When the agent can't reach the library

- **Buchhalter is not open:** "Buchhalter isn’t open. Open Buchhalter and try again." / "Buchhalter ist nicht geöffnet. Öffne Buchhalter und versuche es noch einmal."
- **The server is off:** "Buchhalter’s MCP server is off. Turn on “MCP Server enabled” in Buchhalter’s Settings → MCP Server." / "Der MCP-Server von Buchhalter ist aus. Schalte „MCP-Server aktiviert“ in den Einstellungen von Buchhalter unter MCP-Server ein."
- **Buchhalter quits during a request:** the request ends with the first message; a change that was already saved stays.

### Future features

The server always covers the whole app: a new feature that adds something the user can do in the window also adds it for agents, in the same change. A feature is not done while an agent cannot use it.

## Goals

- Settings has an MCP Server tab; the checkbox is off on a new Mac and stays as set after a relaunch.
- With the checkbox off, Claude Code gets "Buchhalter doesn’t let agents use the library…" when asked about the library.
- With Buchhalter closed, Claude Code gets "Buchhalter isn’t open…".
- After pasting the copied Claude Code line into the Terminal, Claude Code lists the books in Reading; the same works for Claude Desktop and Codex with their lines.
- The status shows "On" and Connected "1" while Claude Code is connected, the sidebar "MCP Server enabled (1)", and the last change after it adds a book.
- The sidebar shows "MCP Server enabled" while the server is on, and a click on it opens Settings → MCP Server.
- Asked "add Der Zauberberg by Thomas Mann and look it up", the agent adds the book with the data, cover and synopsis Complete would give, and it appears in All Books on the Mac and, after a sync, on the iPhone.
- Asked to finish a book with 4.5 stars, the agent sets Finished with today's date and 4½ stars; the book moves from Reading to Read.
- Asked to delete a book, the agent asks first; after the yes the book is gone, and ⌘Z in the window does not bring it back.
- Adding a book whose ISBN is already in the library names the existing book and adds nothing.
- An agent's change does not appear in Edit → Undo, and the user's own last step stays undoable after it.
- An agent can do each of the actions listed under "What an agent can do", and nothing in Settings.
- With the app in German, the agent's results and errors are in German, and the MCP Server tab and the sidebar line are in German.

## Non-goals

- No server on the iPhone or iPad.
- No ChatGPT: it connects only to MCP servers on the internet.
- No access from other computers or over the network, and no key or password.
- No changes to Settings by agents: not the book sources, the Google Books key or the server itself. The key is never sent to an agent.
- No barcode scanning by agents.
- No confirmation in Buchhalter's window, no progress, and no list of the agents' changes beyond the last one.
- No undo of agents' changes in Buchhalter.
- `buchhalter-cli` does not get the server.
