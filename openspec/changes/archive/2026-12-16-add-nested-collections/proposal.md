# Proposal

## Why

Collections are one flat list. A user who groups by theme, language and year gets a long sidebar with no way to say that "Russian" belongs to "Classics", and no way to see all Classics at once.

Design: [Buchhalter design](https://claude.ai/artifact/KWjhfRAqkfyM8d4sYB3ggT), section "Nested Collections".

## What Changes

- A collection can hold collections, to any depth. Existing collections stay at the top level.
- A collection shows and counts its own books and those of every collection inside it, each book once.
- New: "New Collection Inside…" / „Neue Sammlung darin…“ and "Move To" / „Verschieben nach“ with "Top Level" / „Oberste Ebene“. On the Mac a collection can also be dragged onto another.
- The Mac sidebar folds collections out. iPhone and iPad list the top level and drill down.
- Menus and chips name a nested collection by its path, "Classics › Russian".
- Names are unique among the collections with one parent, no longer in the whole library.
- Deleting a collection deletes the collections inside it, and asks whether its books stay.
- "Remove from …" appears only for books added to that collection itself.
- The agents' collection tools know parents.

## Capabilities

### New Capabilities
- `book-collections`: the user's collections, how they nest, and which books each one shows.

### Modified Capabilities

None. `book-search` does not change.

## Impact

- **Schema change** (`SchemaV5`) and a CloudKit Production schema deploy, which cannot be undone.
- Core: collection operations, list contents and counts, undo, sync duplicate merge.
- App: Mac sidebar, iOS collection screens, menus, chips, the book editor.
- Agent tools: `list_lists`, `create_collection`, `move_collection`, `delete_collection`, `remove_from_collection`.
- Docs: `AGENTS.md`, `docs/dev/architecture.md`, `ui.md`, `sync.md`, `agents.md`.
