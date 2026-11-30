# Book Note — Plan

## Current State (audited 2026-11-28)

- `SchemaV3` is current. A new attribute needs `SchemaV4` (a full copy of the six models, as V3 copied V2), a lightweight stage in `LibraryMigrationPlan`, the typealiases in `ModelTypes.swift` moved to V4, and a CloudKit schema deploy before a V4 build reaches the library (sync.md, "CloudKit schema").
- Undo writes from value snapshots: a new field needs its place in `LibrarySnapshot`'s book record, in `capture`, in `apply` and in the diff, or undo silently skips it. The undo tests don't check fields one by one.
- `SynopsisSection` already does what the note needs except links: cut after four lines with a hidden full copy measuring, More/Less, Mac in-place editing (`updateDetails`, "Edit Book"), iOS long-press menu.
- `EditorTab` has `.book`, `.reading`, `.synopsis`. `EditorTabs` draws them on both platforms; `ActiveSheet.editSynopsis` opens the editor on a tab.
- The catalog has "Note" → "Notiz", "More", "Less", "Copy", "Edit…".

## Research

- Foundation's `NSDataDetector(types: .link)` finds web addresses with and without a scheme and gives each a URL (`www.` ones as `http://`). It is in Foundation, so link finding stays in the core.
- SwiftUI `Text` opens `.link` runs of an `AttributedString` through `openURL` on both platforms. An `onTapGesture` on the same `Text` swallows link clicks; `simultaneousGesture` lets both fire (Stack Overflow 69938011, Apple Developer Forums 652258). The `openURL` action runs on a link click, so a custom `OpenURLAction` can mark that the click was a link.

## Decisions

1. **`SchemaV4` adds `Book.note: String?`, lightweight from V3.** Irreversible once deployed to CloudKit Production. The alternative, putting the note in an existing field (the origin note), would mix user text with lookup ids.
2. **Deploy before the first V4 build reaches the library.** After the code is done, `make cloudkit-schema`, the initializer run and "Deploy Schema Changes…" (user, in the CloudKit Console) come before the user tests on the real library. An older build ignores `CD_note` and keeps it when it edits a book, as with the synopsis.
3. **Links in the core:** `NoteText.attributed(_:)` returns an `AttributedString` with `.link` on each http(s) or www address (`www.` mapped to https), found with `NSDataDetector` and filtered by scheme, so `mailto:` and phone numbers stay text. Tested without a display.
4. **The section reuses the synopsis machinery.** `SynopsisSection`'s cut, measuring, More/Less and editor move into a shared `ExpandableTextSection` configured with the title, font (serif for the synopsis, body for the note), the text, how it renders (plain or with links), its save closure and its iOS menu. Two copies would drift.
5. **Mac: click to edit, links still open.** The note `Text` gets `.simultaneousGesture(TapGesture())` instead of `onTapGesture`, and an `OpenURLAction` that records the time of the link click and returns `.systemAction`. The tap handler starts editing on the next run loop turn only when no link click was recorded within 0.3 s. If the forums' behaviour doesn't hold on macOS 27, the fallback is a double-click to edit.
6. **Writing:** the editor writes `draft.note` through `apply` (trimmed, empty is nil). In-place edits go through `updateDetails` ("Edit Book"). Remove Note (iOS) is `Library.setNote(nil, for:)`, one step "Remove Note". `LookupMerge` and Complete Books never read or write the note.
7. **Menus:** "Add Note…" / "Edit Note…" in `BookContextMenu` (both platforms) and `BookCommands` (Mac), opening `ActiveSheet.editNote(UUID)` = Edit Book on `.note`.
8. **Agents:** `get_book` gives `note`; `add_book` and `update_book` take `note` (empty text clears it), through `applyBookFields`.

## Components

- `Sources/BuchhalterCore/Model/SchemaV4.swift` (new), `ModelTypes.swift`, `LibraryMigrationPlan.swift`: Decision 1; SchemaV3's comment loses "current".
- `Sources/BuchhalterCore/Store/LibrarySnapshot.swift`: `note` in the record, capture, apply, diff.
- `Sources/BuchhalterCore/Logic/BookDraft.swift`: `note`, loaded in `init(book:)`.
- `Sources/BuchhalterCore/Store/BookOperations.swift`: `apply` writes the note; `setNote`.
- `Sources/BuchhalterCore/Logic/NoteText.swift` (new): Decision 3.
- `Sources/BuchhalterCore/Agent/AgentEncoding.swift`, `AgentTools.swift`, `AgentToolCatalog.swift`: Decision 8.
- `Sources/Buchhalter/Views/Sheets/SynopsisEditor.swift`: `EditorTab.note`, the Note segment.
- `Sources/Buchhalter/Views/Sheets/BookEditorSheet.swift`: the Note pane (a `TextEditor` filling it, like Synopsis).
- `Sources/Buchhalter/Views/Detail/ExpandableTextSection.swift` (new), `SynopsisSection.swift`, `NoteSection.swift` (new), `BookDetailView.swift`: Decisions 4, 5; the note above the synopsis.
- `Sources/Buchhalter/Views/Books/BookContextMenu.swift`, `Sources/Buchhalter/Mac/BookCommands.swift`, `Sources/Buchhalter/App/WindowModel.swift`, `Sources/Buchhalter/Views/RootView.swift`: Decision 7.
- `Resources/Localizable.xcstrings`; docs: architecture.md (Data model, `SchemaV4`, V3 → V4), sync.md (the `CD_note` deploy date), ui.md (the Note tab, the section, the menus).

## Testing

- `NoteTextTests`: an https and a www address become links (www as https), text around them stays, a mail address stays text, a note without links is one plain run.
- `BookNoteTests`:
  - A V3 store opens as V4 with the note nil.
  - The editor's note round-trips trimmed, and empty is nil.
  - `setNote(nil)` undoes and redoes as "Remove Note".
  - An in-place edit undoes as "Edit Book".
  - Complete Books and `LookupResult.merge` leave the note alone.
- `AgentToolsTests`: `update_book` with a note sets it, `""` clears it, `get_book` shows it.
- `LocalizationCatalogTests` covers the new keys.
- **Stop point after the build:** `make cloudkit-schema`, then `build/BuchhalterSchema.app/Contents/MacOS/Buchhalter -initializeCloudKitSchema YES` (prints `cloudkit-schema: ok`), then the user deploys in the CloudKit Console. Only then "The apps are ready for testing."

## Risks

- A V4 build syncing before the deploy gets its book records refused by CloudKit Production until the field exists. Decision 2's order prevents it.
- Moving `SynopsisSection` into the shared view can break its More/Less measuring or the Mac editing. Both sections use the same code afterwards, so the user's check of either covers both.
