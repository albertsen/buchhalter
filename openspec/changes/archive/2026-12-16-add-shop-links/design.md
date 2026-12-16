# Design

## Context

- A new synced value without a schema change already exists: the sidebar order is a `ListSettings` row with `key` `sidebarOrder`, its value in `sortLevelsRaw`, newest `updatedAt` wins (`Store/ListSettingsOperations.swift`, `docs/dev/sync.md`). `mergeSyncDuplicates` already merges rows by key.
- A new attribute or record type would need `SchemaV6` and a CloudKit deploy that cannot be undone (`architecture.md`, CloudKit rules).
- The detail is `Views/Detail/BookDetailView.swift`, a column of sections. Mac Settings is a `TabView` (`Mac/SettingsView.swift`); iOS stacks the shared panes in a `ScrollView` (`iOS/Buchhalter/PhoneSettingsView.swift`).

## Goals / Non-Goals

**Goals:** links built in the core and unit tested; no migration of the library.

**Non-Goals:** prices, availability or shop logos; checking that an address works; links in the list, grid or context menus; undo for the shop list.

## Decisions

### The list is one `ListSettings` row
`key` `shops`, `sortLevelsRaw` a JSON array of `{id, name, address}` in order. Chosen by the user over a `Shop` record type, which would keep edits to different shops from two devices but needs the deploy and a merge of seeded defaults.

- No row, or a value that does not decode: the four defaults. Nothing is written until the user changes the list, so no device seeds rows and nothing can appear twice.
- `[]`: no shops.
- Restore writes the defaults into the row, so the change syncs like any other.
- Changes are saved without an undo step, like the sort and the sidebar order. Restore therefore asks first.
- Older app versions leave the row alone: `adoptGlobalSort` touches only the key `sort`.

### `Logic/Shops.swift` builds the links
Pure code: the `Shop` value, the defaults, encoding, validation and `url(for: book)`. The text is percent-encoded with only the unreserved characters left as they are, because `urlQueryAllowed` keeps `&`, `+` and `=`. That also holds for a `{search}` in the path. Validation substitutes a sample text and requires `URL` to give an `http` or `https` address with a host.

### Views
- The detail reads the rows with `@Query` and shows a `FlowLayout` of `Link`s. `Link` uses `openURL`, so no platform code.
- `Views/Settings/ShopsSettingsPane.swift` is shared. Mac: list, +/−, Name and Address fields under it, committed on Return and on focus loss. The hint keeps a two-line height, so nothing moves when it turns into an error.
- iOS: rows with `onDelete` and `onMove` in a `List` of fixed height, as the sources list; a tap opens the shop's page.

### Agents
`list_shops` (read) and `set_shops` (delete kind, because it can remove shops): the whole list, or `restore_defaults`. One tool for add, remove, rename and reorder. `get_book` adds `shop_links`.

## Risks / Trade-offs

- [Two devices edit before syncing, one edit is lost] → accepted by the user.
- [A shop changes its search address] → the user edits it in Settings. A changed default in a later version reaches only users who never changed the list.
- [iOS may not reorder by long press outside edit mode; developer forum reports differ, and always-on edit mode is reported to break swipe actions and buttons ([thread](https://developer.apple.com/forums/thread/656733))] → if the hand test shows it, add an Edit button that toggles edit mode, as the sidebar has.
