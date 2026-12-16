# Tasks

## 1. Schema

- [x] 1.1 Add `SchemaV5` (`Collection.parent`, `children`), the lightweight stage, the typealiases; verify with a migration test from a V4 store: collections keep books, order and settings and are top level
- [x] 1.2 Update the data model in `AGENTS.md` / `docs/dev/architecture.md` and `sync.md`; verify `swift test` passes

## 2. Core

- [x] 2.1 Add `CollectionTree` (order, descendants, path, visible rows, cycle-safe); verify with unit tests including a cycle
- [x] 2.2 Operations: create inside, move and place, sibling name rule with the two move messages, subtree delete; verify with tests including refusing a move into a descendant
- [x] 2.3 Contents and counts include descendants, once; verify with tests
- [x] 2.4 Undo records `parentID`; verify that undoing a subtree delete and a move restores everything, also after reopening the store
- [x] 2.5 Sync repair: cycles, then merge by parent and name; verify with tests for each sync scenario and that two merge orders end alike

## 3. Agents

- [x] 3.1 Change `AgentToolCatalog`, `AgentTools` and the encoding (parent, path, `parent_id`, `position`, delete count, remove-from-parent message), texts in both languages; verify with `AgentToolsTests` and update `docs/dev/agents.md`

## 4. App

- [x] 4.1 Mac sidebar: tree rows, open state, context menu (New Collection Inside…, Move To), inline name field at the child place; verify `make app`
- [x] 4.2 Mac drag: nest, place, top level, books; verify `make app`
- [ ] 4.3 iPhone and iPad: top-level list, sub-collections above books, drill down and back, long-press menu, reorder; verify `make ios-sim` and a simulator run with `-debugSeed YES` seeded with nested collections
- [x] 4.4 Paths in book menus, the Mac Book menu, chips and the editor picker; remove item only for direct members; delete question with the count; verify both builds
- [x] 4.5 All texts in English and German with plurals; verify `make strings` leaves nothing new; update `docs/dev/ui.md`

## 5. Release and hand test

- [x] 5.1 Build `make cloudkit-schema` and initialize; the user deploys the schema to Production; verify the user confirms, before any V5 build reaches the library
- [x] 5.2 The user tests on the Mac, iPhone and iPad
