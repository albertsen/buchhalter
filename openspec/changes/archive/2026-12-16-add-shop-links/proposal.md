# Proposal

## Why

To buy a book or check its price, the user copies its title or ISBN into a shop's search by hand. A link on the book's page does that in one click.

Design: [Buchhalter design](https://claude.ai/artifact/KWjhfRAqkfyM8d4sYB3ggT), section "Shop Links".

## What Changes

- A book's page gets a "Shops" / „Shops“ section between Collections and Readings. Each shop's name is a link that opens the shop in the browser, searching for the book by ISBN, or without one by title and first author.
- Four shops are there from the start: Amazon, bücher.de, Hugendubel, Bücher Hacker.
- Settings gets a "Shops" / „Shops“ tab on the Mac and a section on iOS: add, remove, rename and reorder shops, edit each address with the placeholder `{search}`, restore the four defaults.
- The list syncs between the devices through iCloud.
- Agents get the shop links with a book, and can read and set the shop list.

## Capabilities

### New Capabilities
- `shop-links`: links from a book to online shops, and the user's list of shops.

### Modified Capabilities

None.

## Impact

- Core: the shop list, the link for a book, the operations that change the list.
- App: a section in the book detail, a settings pane on Mac and iOS.
- Agent tools: `list_shops`, `set_shops`; `get_book` gains `shop_links`.
- New texts in English and German. No schema change, no CloudKit deploy, no new dependency.
- Docs: `docs/dev/ui.md`, `sync.md`, `architecture.md`, `agents.md`.
