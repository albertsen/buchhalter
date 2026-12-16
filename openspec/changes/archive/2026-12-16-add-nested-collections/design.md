# Design

## Context

- `SchemaV4.Collection` is flat: name, `sortIndex`, many-to-many `books`, cascading `settings`. Synced with CloudKit Production. (`Model/SchemaV4.swift`)
- Names are unique library-wide, and `mergeSyncDuplicates` merges by folded name alone. (`CollectionOperations.swift`, `SyncDuplicateOperations.swift`)
- List contents and counts come from `LibraryLists`, over `book.collections`. Complete Books and `list_books` use the same.
- Undo is `LibrarySnapshot`; every new field goes into `CollectionRecord` and `apply`. (`docs/dev/architecture.md`)
- iOS shares `SidebarView` and `RootView`. The Authors list already drills down with a `NavigationStack` in the detail column, because one in the content column navigates back wrongly on the iPhone. (`RootView.swift`)

## Goals / Non-Goals

**Goals:** tree logic in `BuchhalterCore` with tests; no new dependency; no data loss from concurrent edits on devices that run this version.

**Non-Goals:** drag to nest on iPhone and iPad (Move To covers it); a book in a collection "by inheritance" being stored anywhere; protecting against devices that still run an older build.

## Decisions

**Relationship, not a `parentID` attribute.** `SchemaV5.Collection` adds optional `parent` and `children`, delete rule `.nullify` on both. Lightweight stage V4 → V5. This follows the other relationships and CloudKit's rules (optional, inverse, no `.deny`).

**Delete the subtree in code.** `deleteCollection` deletes the descendants itself, in one `change`. Alternative, `.cascade`: developer forum reports of cascade not firing with a declared inverse under CloudKit ([740649](https://developer.apple.com/forums/thread/740649)), and it would take a child another device just added. With nullify that child surfaces at the top level.

**Books on delete** are chosen per delete (`CollectionBooks`): keep, those in no collection outside the subtree, or all. Same `change`, with their covers tracked for undo.

**`CollectionTree` in the core.** A value built from the fetched collections: children by `sortIndex` (then `createdAt`, id), descendants, path, visible rows. Every walk keeps a visited set, so a cycle that arrived by sync cannot hang the app. `sortIndex` orders siblings; existing values stay valid.

**Contents are computed.** `LibraryLists.contains` walks each of a book's collections up through `parent`; `counts` collects the set of ancestors per book. Signatures stay.

**Undo.** `CollectionRecord` gets `parentID`; `apply` sets parents after all collections exist.

**Sync repair**, in `mergeSyncDuplicates`, in this order: (1) in each cycle, the collection with the earliest `createdAt`, then smallest id, loses its parent; (2) merge by (parent, folded name), the survivor taking books and children, level by level from the top so merged parents merge their children.

**Mac sidebar: one flat list of visible rows**, each with a fixed triangle slot and indentation, instead of `OutlineGroup` or nested `DisclosureGroup`: the design reserves the slot on leaves and the drop rules need every row's place. Open collections are kept per device in `UserDefaults`.

**Mac drag:** rows are `draggable`; rows take `dropDestination` (nest); the `ForEach` takes the insertion form `dropDestination(for:action:(items, index))` (macOS 27 SDK, `SwiftUI.swiftinterface`) for placing, replacing `onMove` for collections. Insert before row *i* means: sibling before that row; at the end means: last at the top level. Collection and book drags share one `Transferable` payload type, so one row does not need two drop handlers. The new `reorderable()` / `reorderContainer` API was not chosen: neither its declaration nor [WWDC26 271](https://developer.apple.com/videos/play/wwdc2026/271/) offers a drop onto a row.

**iOS reorder** stays `onMove`, among siblings. The top level reorders in Edit mode. A collection's screen has no Edit button: its collections rely on press-and-drag in list mode and do not reorder in grid mode.

**iOS drill-down:** the selected list stays `LibraryListID.collection(id)`; drilling changes it. Back goes to the parent, taken from the tree, so restored state and a sync need no stored path. The sidebar highlights the top-level ancestor. How to present this (a `NavigationStack` whose path is the ancestor chain) follows the Authors pattern: the stack goes in the detail column in grid mode, and on the iPhone.

**Agents.** `create_collection` takes `parent_id`. `move_collection` takes `parent_id` (empty for the top level) and `position` among siblings, at least one of them. `list_lists` gives `parent_id` and `path`, in tree order.

## Risks / Trade-offs

- [A device on the old build merges same-named collections across parents, and syncs that. Not reversible] → Update the Mac, iPhone and iPad before using one name under two parents. It also shows the tree flat.
- [Drag to nest and drag to place interfere on one `List`; no Apple sample does both] → Build it first in the app group and check it at the screen; Move To works without it. If it fails, ask the user.
- [iPhone back navigation in a split view has broken before] → Same hand test; keep the stack in the column the Authors pattern uses.
- [Deep trees truncate names in a narrow sidebar] → Truncate at the end; the toolbar shows the full name.

## Migration Plan

1. V4 → V5 runs on first launch, lightweight.
2. **Irreversible:** before a V5 build opens the real library, `make cloudkit-schema`, then the user deploys "Deploy Schema Changes…" to Production (`CD_parent` on `CD_Collection`). A V4 build ignores the field.
3. No rollback: a V4 build cannot open a V5 store. The fix is a newer build.
