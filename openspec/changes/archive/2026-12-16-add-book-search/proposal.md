# Proposal

## Why

Adding a book starts with an empty form: the user types the title and the author or the ISBN and then runs Complete. Searching first is shorter, and shows the editions to choose from before anything is typed into fields.

Design: [Buchhalter design](https://claude.ai/artifact/KWjhfRAqkfyM8d4sYB3ggT), section "Book Search".

## What Changes

- Adding a book (+, ⌘N, "Add Book…" / „Buch hinzufügen…“, the empty library's button) opens a search dialog instead of the empty form.
- One search field takes a title, an author, a publisher or an ISBN in any notation. The user checks which sources are searched.
- The results are one section per source, each newest first: title, authors, publisher, year, ISBN, language and, when known, the original language.
- Picking a row opens Add Book filled with that edition, cover and synopsis included. Cancel there returns to the results.
- "Enter Manually" / „Manuell eingeben“ opens the empty form.
- The USB scanner tip in the scan dialog names the search field.
- The agents' `look_up_book` also takes free text.

## Capabilities

### New Capabilities
- `book-search`: finding the book to add in the book sources, and handing the picked edition to Add Book.

### Modified Capabilities

None. `openspec/specs/` is still empty.

## Impact

- Core lookup: a free-text query, a search over several sources at once.
- App: a new search sheet on Mac and iOS; how Add Book is presented and pre-filled.
- Agent tools: `look_up_book` gains `query`.
- New texts in English and German. No schema change, no new dependency.
- Docs: `docs/dev/lookup.md`, `ui.md`, `agents.md`.
