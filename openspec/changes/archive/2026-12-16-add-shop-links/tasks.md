# Tasks

## 1. Core

- [x] 1.1 Get one search result address per shop from the user; verify each holds the search text in one replaceable place
- [x] 1.2 Add `Logic/Shops.swift` (value, defaults, storage encoding, validation, link for a book) with tests: ISBN, title and author, no author, `&` and umlauts, invalid addresses, damaged and empty values; verify with `swift test`
- [x] 1.3 Add the `shops` row operations (read, save, restore) with tests: no row gives defaults, newest row wins, duplicate merge, no undo step; update `sync.md` and `architecture.md`; verify with `swift test`

## 2. Agents

- [x] 2.1 Add `list_shops`, `set_shops` and `shop_links` in `get_book`, with tests and `agents.md`; verify with `swift test`

## 3. Views

- [x] 3.1 Add the Shops section to the book detail; verify `make app` and `make ios-sim` build
- [x] 3.2 Add the shared Shops pane, the Mac tab and the iOS section, with the restore confirmation and the empty state; verify both builds
- [x] 3.3 Run `make strings`, add the German texts from the spec, update `ui.md`; verify the catalog test passes with `swift test`

## 4. Hand test

- [x] 4.1 The user tests the apps on their devices
