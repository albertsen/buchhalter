# Edit Book Sections — Plan

## Current State (audited 2026-11-27)

- `BookDraft(book:)` loads `notes` only for a finished reading, and `Library`'s draft apply (`ReadingOperations.swift`, case `.read`) is the only place that writes them. So today, finishing a book in Edit Book overwrites notes written in Edit Reading while it was being read (the draft's empty notes become nil).
- The agent's `set_status` and `update_book` go through `BookDraft` and `applyStatus`, which already take `notes` for any status. They will save notes for Reading once the core does; no new tool is needed.
- `EditorTab` (`.details`, `.synopsis`) and `EditorTabs` live in `SynopsisEditor.swift`. `RootView` passes `initialTab` (`.synopsis` for `editSynopsis`, `.details` otherwise). iOS pushes the synopsis page through `navigationDestination(isPresented:)` bound to `tab`.
- The form is one `Grid` with `GridRow(alignment: .firstTextBaseline)`. The Notes `TextEditor` has no text baseline SwiftUI can use, which is why its label lands next to the top edge instead of the first line.
- `StarRatingView` (display only) exists for the iOS row's stars. `BookFormatting.statusLine(_:)` gives the lists' "Started …", "Finished …", "Abandoned …" texts from a `Reading`.
- The catalog has "Book" → "Buch", "Read" → "Gelesen", "None" → "Keine", and the date-order error. The key "Reading" is the status ("Lese ich"), so the tab needs its own key.

## Research

- Apple, `VerticalAlignment.firstTextBaseline` (developer.apple.com/documentation/swiftui/verticalalignment/firsttextbaseline): a view without text aligns as if by its bottom. A container's guide comes from its children. `alignmentGuide(_:computeValue:)` overrides it ("Aligning views within a stack"). So the editor needs an explicit guide; padding the label is not enough, because the label's offset differs between the platforms and the text sizes.
- Apple Developer Forums 655893: a `TextEditor`'s text sits at its top leading corner, behind the text view's container inset. On iOS, `UITextView` defaults to a top inset of 8 pt. On macOS, SwiftUI's `NSTextView` has no top inset.

## Decisions

1. **`EditorTab` becomes `.book`, `.reading`, `.synopsis`, shown as `EditorTabs` on both platforms** (changed after testing: the user wanted separate sections on the iPhone too, instead of rows that push pages).
2. **The reading controls move into a new `ReadingEditor` view,** shared by the Mac tab and the iOS page, as `SynopsisEditor` is. It binds to the sheet's draft. The `.reading` → Started-today rule stays in the sheet's `onChange`: a scan round presets the status without the Reading tab ever showing.
3. **The Mac sheet is a fixed 650 × 700 pt** (changed after testing: resizing drew a black strip), the Book pane in a scroll view. Inside, the rows sit in a `Grid` and Notes takes the rest: its editor has `frame(minHeight: 70, maxHeight: .infinity)`. If the `Grid` does not hand the extra height to that row, the fallback is to put the rows above Notes in the `Grid` and Notes in a second `Grid` row group below it, with the same label column width passed through a preference. On iOS the page scrolls and Notes is 220 pt tall.
4. **Notes alignment through a shared `NotesEditor`.** It sets `.alignmentGuide(.firstTextBaseline)` to its own padding plus the platform's text inset (iOS 8, Mac 0) plus the body font's ascender (`NSFont`/`UIFont` `preferredFont(forTextStyle: .body).ascender`). The label stays in a `.firstTextBaseline` row. It is used by `ReadingEditor` and `EditReadingSheet`. The alternative, a top-aligned row with a padded label, has to be tuned per platform and per text size by hand.
5. **Notes belong to Reading too (core).**
   - `BookDraft(book:)` loads `notes` for `.reading`.
   - The apply writes trimmed notes to a Reading reading it changes.
   - When the save starts a new reading because the current one is finished or abandoned, the new reading gets the draft's notes only if they differ from the current reading's notes. Otherwise switching a finished book to Reading would copy the old notes onto the new reading.
   - Want to Read leaves the notes as they are, as today.
6. **(Dropped with the iOS rows.) The iOS row's text comes from the core:** `BookFormatting.draftStatusLine(_ draft:, current: Reading?) -> String?`.
   - Want to Read gives "Want to Read". Reading gives "Started …". Read gives "Finished …", or "Read" without a date.
   - No status with an abandoned current reading gives `statusLine(current)`. Anything else gives nil, which the row shows as "None".
   - The row adds `StarRatingView` for a Read draft with a rating, so half stars show as on the detail.
7. **Red dot:** `EditorTabs` gets `marksReadingError` (true when `draft.issues` contains `.finishBeforeStart`). The iOS row gets the same red dot. Its accessibility label reuses the date-order error text, so no new string is needed.
8. **Texts:** the tab, row and page title use the semantic key `editorTab.reading` (default "Reading", German "Lektüre"). New: the hint line, in English and German as in the spec. "Book", "Read", "None" and the status texts are reused.

## Components

- `Sources/BuchhalterCore/Logic/BookDraft.swift`: notes for `.reading` in `init(book:)`.
- `Sources/BuchhalterCore/Store/ReadingOperations.swift`: notes in the `.reading` case of the draft apply (Decision 5).
- `Sources/BuchhalterCore/Logic/BookFormatting.swift`: `draftStatusLine` (Decision 6).
- `Sources/Buchhalter/Views/Sheets/SynopsisEditor.swift`: `EditorTab` cases; `EditorTabs` with three segments, the Synopsis green dot and the Reading red dot.
- `Sources/Buchhalter/Views/Sheets/ReadingEditor.swift` (new): status segments, then the rows by status, the hint for Want to Read or no status, and `NotesEditor`. Mac: a pane. iOS: a page titled `editorTab.reading`.
- `Sources/Buchhalter/Views/Common/NotesEditor.swift` (new): Decision 4.
- `Sources/Buchhalter/Views/Sheets/BookEditorSheet.swift`:
  - `form` keeps the book fields, the divider, Collections and Date Added. `statusRows` moves to `ReadingEditor`.
  - Mac: the three-way pane switch.
  - iOS: the Reading row before the Synopsis row, and the pages (Decision 1).
  - `initialTab` defaults to `.book`.
- `Sources/Buchhalter/Views/Sheets/EditReadingSheet.swift`: `NotesEditor` for Notes.
- `Sources/Buchhalter/Views/RootView.swift`: `.details` → `.book`.
- `Resources/Localizable.xcstrings`: `make strings`, then the German for the new keys.
- `docs/dev/ui.md`, Sheets: three tabs and what each holds; the iOS Reading row and page; `NotesEditor` among the app's own controls.

## Testing

- `BookDraftTests`: a Reading book's draft carries its notes.
- `ReadingOperationsTests`:
  - Notes saved with status Reading land on the current reading.
  - Finishing a Reading book in the editor keeps its notes.
  - Switching a finished book with notes to Reading starts a new reading without them; typed notes go onto the new one.
  - Want to Read leaves notes alone.
- `BookFormattingTests`: `draftStatusLine` for each status, Read without a date, an abandoned current reading, and nil for a book without readings, in English and German.
- `LocalizationCatalogTests` covers the new keys.
- Builds: `make app` and `make ios-sim`. In the simulator, `-debugSeed YES -debugScreen addBook` to check the iOS row, the page and the Notes alignment on a screenshot. The user checks the Mac at the screen.

## Risks

- `TextEditor`'s inset can differ from Decision 4's numbers. The simulator screenshot checks iOS before handover. The Mac needs the user's eye, so Edit Reading and the Reading tab use the same view and are both fixed or both off.
- On iOS, the Reading page and the Synopsis page edit the same `@State` draft through bindings. Pushing a page with a copy of the draft would lose its changes on Back.
