# Complete Books — Plan

## Current State (audited 2026-11-28)

- Each service maps every non-200 answer to `LookupError.unreachable`, except Google Books, where `GoogleBooksService.failure` makes 401, 403 and 429 `.keyRejected`. `BookSources.record` turns `.keyRejected` into a red key line. `HTTPClient.get` returns only `(Data, Int)`, so `Retry-After` is never seen.
- Nothing paces requests. `BookSources` holds one service per source, shared by the editor, `BookFinder` and the agents (`AgentServer` builds `AgentTools` with `sources.lookup`).
- The editor's Complete flow (search, then cover and synopsis in parallel, then `LookupResult.merge`) lives in `LookupModel` in the app target, not in the core.
- A `Library` built with `undoManager: nil` saves through `change` without registering undo, which is how `AgentTools` writes. The run uses the same.
- Sidebar context menus exist only on collections (`CollectionRow`).

## Research

- Open Library, Developer Center (openlibrary.org/developers/api, read 2026-11-28): 1 request per second without a contact in the User-Agent, 3 with one. The Covers API has its own rate-limit section, with numbers not confirmed.
- Google Books: a 429 for the daily quota carries "Queries per day" in `error.message` (reason `rateLimitExceeded`). The per-minute limit gives a 429 with "per minute per user" (Google developer forums; undocumented in the Books reference). The default quota is 1,000 a day.
- RFC 9110 §10.2.3: `Retry-After` is seconds or an HTTP-date.
- Apple, `ProcessInfo.beginActivity(options:reason:)`: `.userInitiated` keeps App Nap from throttling a hidden app; the Mac may still sleep.

## Decisions

1. **Pacing at the HTTP layer, for every lookup.** A new `PacedHTTPClient` (an actor wrapping a client) spaces request starts at least 1 s apart per source. `BookSources` gives each of its three services its own instance, so the editor, the agents and a run share one pace per source. Pacing only inside the run would let the editor or an agent exceed a limit mid-run.
2. **Two new errors.**
   - `LookupError.rateLimited(LookupSource, retryAfter: Duration?)`: any 429, and Google's per-minute 429.
   - `LookupError.quotaExhausted(LookupSource)`: Google's 429 whose message contains "per day", or a 403 with reason `dailyLimitExceeded` or `quotaExceeded`.
   - `HTTPClient` gains `fetch(_:headers:timeout:) -> HTTPResponse` (data, status, `retryAfter`). The protocol extension gives it a default that calls `get` with `retryAfter` nil, so fakes compile unchanged. Only the three `search` calls switch to `fetch`.
   - `BookLookup.run` treats both errors like `.unreachable`: it emits `.failed` and asks the next source, as the editor already does.
   - `BookSources.record` ignores both, so the key line stays green. This also changes Complete in the editor: Google's quota no longer turns the key red.
3. **The run lives in the core.** `CompletionRunner` (`@MainActor`, `@Observable` through SwiftData's Observation) owns the loop, the state and the waits. The app and `AgentTools` hold the same instance. Clock, sleep and persistence are injected, so tests run without waiting. In the app, the rate-limit rules would go untested.
4. **One book (`CompletionStep`, core):**
   - Skip without asking any source in keep mode when no checked part is missing. Missing book data means year, pages, language, publisher or ISBN is empty; subtitle and original language are often rightly empty and don't count.
   - Query from `LookupQuery(draft:)`; nil means Not found.
   - `run`: none means Not found. Several means Needs a choice, with the number of editions.
   - Single: cover and synopsis in parallel, only for the checked parts, as `LookupModel.fill` does. Then `LookupResult.merge`.
   - Keep mode writes `filled ∩ checked`. Replace mode writes `(filled ∪ offered) ∩ checked`, minus title and authors.
   - It collects the events: any `.rateLimited` or `.quotaExhausted` during the book throws to the runner, which redoes the book. A source skipped for its limit must not decide the book.
5. **Writing:** a new `Library.applyLookupFields(_:from:to:)` writes only the given `LookupField`s (cover and synopsis with their source included) in one `change("Complete Books")` on the runner's undo-free `Library`. Going through `updateBook` would also round-trip status and collections.
6. **Waits (runner):**
   - Rate limited: sleep `retryAfter` or 60 s, then redo the book.
   - Quota exhausted: record `googleUnavailableDay` (today, local calendar) and rebuild the lookup without Google for the rest of that day. When Google was the only source, sleep until local midnight.
   - Every source unreachable: "offline", retry the book every 30 s. No Network framework, so the core stays Foundation-only.
   - The runner asks `BookSources` for a fresh `BookLookup` before each book, so Settings changes count from the next book.
7. **Persistence:** `CompletionRun` (Codable) holds the list's name, the ordered book ids, the next index, the options, the counts, the two result lists (id, title, editions), the paused, stopped and finished flags, and `googleUnavailableDay`. It is written atomically to `complete-books.json` in `LibraryLocation.folder()` after every book and every state change. At launch the app loads it: running continues, paused stays paused, finished shows the result. Done deletes the file.
8. **The start:** `ActiveSheet.completeBooks(CompletionTarget)`, where the target is a `LibraryListID` or `.author(UUID)`. The book ids and their order come from the same core functions as the list on screen (`LibraryLists`, `BookSorter`, `AuthorIndex`). The estimate comes from the core: 3 s per book, and at most 4 Google requests per book (2 searches, plus up to 2 in the synopsis search).
9. **Background:** the app's `AppDelegate` creates the runner at launch with the main container, and holds `beginActivity(.userInitiated)` while a run is going (not paused, not finished).
10. **Choose… / Edit…:** `ActiveSheet.editBookChoosing(UUID)` opens Edit Book and starts Complete on appear (the scan path's `didAutoComplete`), so the edition picker shows. `BookEditorSheet.save` tells the runner (`\.completionRunner` environment, nil on iOS) that the book was resolved, and the runner drops it from both lists.
11. **Agents:** three tools.
    - `complete_books` (change, internet): list or collection id, or author id; `parts`; `mode` keep or replace.
    - `get_completion` (read): state, progress, counts, the two lists.
    - `control_completion` (change): action pause, resume, stop or done.
    - `AgentTools` gets the runner through its init.

## Components

- `Sources/BuchhalterCore/Lookup/HTTPClient.swift`: `HTTPResponse`, `fetch` with its default; `URLSessionHTTPClient.fetch` parses `Retry-After`.
- `Sources/BuchhalterCore/Lookup/PacedHTTPClient.swift` (new): Decision 1.
- `Sources/BuchhalterCore/Lookup/LookupTypes.swift`, `DNBService.swift`, `OpenLibraryService.swift`, `GoogleBooksService.swift`, `BookLookup.swift`: Decision 2.
- `Sources/BuchhalterCore/Completion/` (new folder): `CompletionRun.swift` (state, options, target, persistence), `CompletionStep.swift` (Decision 4), `CompletionRunner.swift` (Decisions 3, 6, 7), `CompletionMessages.swift` (every sentence, the estimate, the counts).
- `Sources/BuchhalterCore/Store/BookOperations.swift`: `applyLookupFields`.
- `Sources/BuchhalterCore/Agent/AgentToolCatalog.swift`, `AgentTools.swift`: Decision 11.
- `Sources/Buchhalter/App/BookSources.swift`: paced clients; ignore the two new errors.
- `Sources/Buchhalter/App/WindowModel.swift`: the two `ActiveSheet` cases.
- `Sources/Buchhalter/Views/Sheets/CompleteBooksSheet.swift` (new): the start sheet.
- `Sources/Buchhalter/Views/Sidebar/SidebarCompletionLine.swift` (new): the line and its popover, from `\.completionRunner`; above the MCP line in `SidebarView`.
- `Sources/Buchhalter/Views/Sidebar/SidebarView.swift`, `CollectionRow.swift`: the context menu item (Mac).
- `Sources/Buchhalter/Mac/LibraryCommands.swift`: the Library menu item, named after the open list or author.
- `Sources/Buchhalter/Mac/AppDelegate.swift`, `BuchhalterMacApp.swift`, `AgentServer.swift`: create, inject and share the runner; the activity.
- `Sources/Buchhalter/Views/RootView.swift`, `Views/Sheets/BookEditorSheet.swift`: the sheets; resolve on save; complete on appear.
- `Resources/Localizable.xcstrings`.
- Docs: lookup.md, ui.md, architecture.md.

## Testing

- `PacedHTTPClientTests`: two requests through one client start at least the interval apart, using an injected clock. Separate clients don't wait for each other.
- `HTTPResponseTests`: `Retry-After` as seconds and as an HTTP-date.
- `GoogleBooksTests`: 429 with "Queries per day" gives `quotaExhausted`, a per-minute 429 gives `rateLimited`, 401 stays `keyRejected`. `BookLookup` skips a rate-limited source.
- `CompletionStepTests` (fake services):
  - Keep mode fills only empty checked fields.
  - Replace mode takes the source's year and publisher but not the title.
  - Covers alone change only the cover.
  - Nothing missing asks no source.
  - Several editions give Needs a choice without changes.
  - No query gives Not found.
- `CompletionRunnerTests` (fake sleep and clock):
  - A run goes through a list in order and counts.
  - A deleted book is left out.
  - A rate limit sleeps `retryAfter`, or 60 s, and redoes the book.
  - The quota drops Google until the next day.
  - All sources unreachable retries after 30 s.
  - Pause, resume, and Stop keeping what was written.
  - A run saved mid-way and reloaded continues at the next book.
  - Resolving a book removes it from the lists.
- `AgentToolsTests`: start a run on a collection, read it, stop it; a second start gives the already-running error.
- `LocalizationCatalogTests` covers the new keys.

## Risks

- A cover or synopsis download that hits a 429 returns nil like any failure, so a book can be filled without its cover. The 1 s pace makes this rare. It isn't retried.
- The runner and the window share the main context; each write is short and on the main actor. A book open in Edit Book when the run reaches it is written by both, and the sheet's later Save wins.
