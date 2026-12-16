# Tasks

## 1. Core: query and search

- [x] 1.1 Add `LookupQuery.text` and `LookupQuery.search(_:)`, and its requests in the three services and `LookupMatching`; verify with URL and parsing tests (ISBN notations, words, DNB cleaning and sort) and one real DNB answer
- [x] 1.2 Add `BookLookup.search(_:)` over all sources, grouped by source; verify with fake services: every source listed, one source failing, all failing, newest first
- [x] 1.3 Add the initial source selection and the row texts in `BookFormatting`; verify with tests in English and German

## 2. Core: agents

- [x] 2.1 Give `look_up_book` a `query` argument; verify with `AgentToolsTests` and describe it in `docs/dev/agents.md`

## 3. App

- [x] 3.1 Add `BookSources.lookup(for:)`, `BookSearchModel` and `BookSearchSheet` with every state of the design; verify with `make app` and `make ios-sim`
- [x] 3.2 Present the search for Add Book (empty, or with the author's name), and let `BookEditorSheet` take a picked edition or a typed ISBN; verify both builds
- [x] 3.3 Update the USB scanner tip, add all texts in English and German; verify `make strings` leaves nothing new and `swift test` passes
- [x] 3.4 Update `docs/dev/lookup.md` and `ui.md`; verify every new type they name exists

## 4. Hand test

- [x] 4.1 The user tests the search on Mac and iOS
