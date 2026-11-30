# UI

Each feature's design in the [design canvas](https://claude.ai/artifact/KWjhfRAqkfyM8d4sYB3ggT) decides the screens. Overview: [architecture.md](architecture.md).

The visual language: a deep green accent (#1F6F5C), serif (New York) titles, a fixed palette of 11 generated cover colours.

## The app's own controls

- `StatusSegments` looks like a segmented control, but clicking the selected segment clears it: a system segmented `Picker` cannot deselect, and the status is optional.
- `SecondaryButtonStyle` for the detail's secondary buttons: a primary-colour label on a neutral fill. On macOS 27 a bordered button draws its label in the tint, dark green on dark grey in dark mode. Only the prominent action uses the accent.
- Pop-up and link buttons draw in the tint too, so the sort popover uses the system colours (`.tint(nil)`).
- The sort popover (Mac) and sheet (iOS, from Sort Books… in the Sort and View menu) sort the open list only; its note names the list. Each list and collection keeps its own sort, a new collection starts with Author, then Year Published.
- `DateField`: a button with the day that opens a graphical calendar in a popover, which closes on a pick. The system date field's calendar stays open.
- `OptionalDatePicker` for dates that may be missing (Started and Finished on in the editor, the dates in Edit Reading): the same button, or "Optional" in grey without a date. The calendar offers Today when no day is set (picking the already selected day changes nothing) and Remove Date when one is. No checkbox.
- `StarRatingControl` sets half stars: a first click on a star gives it whole, a second makes it half (`StarClick`). Arrow keys and VoiceOver step in halves.
- `NotesEditor` for a reading's notes (the Reading tab, Edit Reading): a `TextEditor` has no text baseline, so it sets its `.firstTextBaseline` guide to the text view's top inset (Mac 0, iOS 8 pt) plus the body font's ascender, and the label lines up with the first line.

## Sheets

- Sheet forms use a `Grid` whose label column grows to the widest label; German labels run longer than the design's 70 pt.
- The editor is 650 × 700 pt on the Mac, the same for every tab and every state of Complete: a sheet that resizes shows a black strip at its top while the window catches up. The Book tab scrolls when offer notes make it taller. The header's message strip has a minimum height of two lines on the Mac and three on iOS (46 and 62 pt), so the tabs under it stay put. On iOS it is a `NavigationStack` with Cancel and Add or Save in the toolbar, and a keyboard that can be dismissed.
- Add and Edit Book have three parts (`EditorTab`), shown as `EditorTabs` under the header on every device: Book (the book fields, Collections, Date Added, in a scroll view), Reading (`ReadingEditor`: the status, then Started, Finished on, Rating and Notes as the status takes them, or a grey hint for Want to Read and no status) and Synopsis (`SynopsisEditor`: a text area, the source line, Remove Synopsis, the offer). The sheet opens on Book. On the Mac Notes fills the rest of Reading; on iOS the tabs are full width and 32 pt high, Reading scrolls and Notes is 220 pt. A green dot on Synopsis shows a synopsis Complete filled or offers; a red dot on Reading shows a finish date before the start date. The dots sit in the segment's padding, so neither label nor tabs move when one appears. `ActiveSheet.editSynopsis` opens the editor on Synopsis. Choosing Reading sets Started to today in the sheet, not in `ReadingEditor`, because a scan round presets the status without showing it.
- The editor's header holds Complete (`LookupHeader`, see [lookup.md](lookup.md)), one button that shows Stop with a spinner while a lookup runs; both labels are laid out, one hidden, so its width never changes. Under it: an explanation, a status line, an amber or red hint, or a green banner with Undo. Filled fields get a light green fill (`lookupFilled`), differing fields a note (`LookupOfferNote`).
- Finished on is optional like Started. Leaving or saving the ISBN field rewrites a valid ISBN as hyphenated ISBN-13.

## Book list

- A row (`BookRow`) shows the cover, the title, the authors, then the year published and the status line ("1924 · Finished 14 Aug 2021", `BookFormatting.rowDetailLine`). Among an author's books the year is on the second line already, so the third shows the status alone.

## Book detail

- Buttons follow the current reading: Start Reading and Edit for Want to Read (`Library.startReading`: Reading, started today, one undo step), Finish Reading…, Abandon… and Edit while reading, Read Again and Edit otherwise. The same status actions are in the book's context menu and the Mac's Book menu.
- Fields edit in place (`InlineFields.swift`): a click turns a field into a text field, Return or clicking elsewhere saves, Escape cancels. A value the library refuses keeps the field open with a red outline. Languages are menus, Date Added a calendar. The Original Language menus, here and in the editor, leave out the book's language (`LanguageOptions.codes(excluding:)`), because the store drops an original equal to the language; the editor also clears the original when the language is set to it. Each change is one "Edit Book" undo step through `Library.updateDetails`.
- Empty fields always show their placeholders, so the header never shifts under the pointer; the original language is left out when empty (set in Edit Book).
- `SynopsisSection` sits between the header and Collections: the text in the serif face, cut after four lines with More and Less (measured against a hidden full copy), and the "From …" line. No section without a synopsis. On the Mac a click edits it in place: a `TextEditor` as tall as its text (a hidden copy sizes it), Return or a click elsewhere saves through `updateDetails` ("Edit Book"), ⌥Return or ⇧Return is a new line, Escape cancels, and a change of book saves to the book that was edited. An invisible focusable view behind the detail takes focus on a click into empty space, because macOS keeps a text view focused otherwise. On iOS a long press offers Copy, Edit… and Remove Synopsis.
- The cover takes a dropped or pasted image (Mac), the Photos picker or the camera (iOS, `PhotoCapture`), and offers Find Cover when it has none.
- The editor's cover row (`CoverPicker`): on the Mac a drop area with Choose File… and Remove Image; on iOS the cover is a menu (`PhoneCoverMenu`) with Choose Photo…, Take Photo… and Remove Image. Its `.firstTextBaseline` guide is the body font's ascender, so the Cover label lines up with the cover's top.

## Mac

- One main window (one `Window` scene, so one undo stack; closing it quits). List mode: a three-column `NavigationSplitView` with the sidebar (the Library rows in the user's order, then the collections), the list and the detail. Grid mode: the sidebar and the grid; opening a book pushes its detail with a back button.
- Authors: three columns on every device. The middle column lists the authors (a selection, `WindowModel.authorPath.first`); the detail column is a `NavigationStack` whose root is the selected author's books ("No Author Selected" before one is chosen), and a book pushes its detail. On the Mac a "‹ Books" button over the detail goes back (the system one would sit by the authors' title); iOS uses its own back button. The search field filters the authors only. The toolbar has no Sort and no List/Grid switch; `+` from an author's books fills in the author. Edit Sorted As… on an author is `EditSortNameSheet`.
- The Book menu and ⌘N, ⇧⌘N, ⌘F and ⌘⌫ cover the common actions.
- `Settings` scene (⌘,): two tabs, Book Lookup and iCloud, 620 pt wide. The panes and the key help sheet are shared views under `Views/Settings`. The sources are a bordered `List` with checkboxes and drag handles.
- The sidebar's bottom shows `SidebarSyncLine` during a first transfer or a problem; a click opens the iCloud tab. Below New Collection, `SidebarCompletionLine` shows a Complete Books run (progress bar, waiting, paused, or the result until Done); a click opens `CompletionPopover` with the counts, Pause / Resume / Stop, and at the end the Needs a choice (Choose… opens Edit Book with Complete started, `ActiveSheet.editBookChoosing`) and Not found (Edit…) lists. Saving a book from there drops it from its list. The MCP server line sits below.
- Complete Books… is in the context menu of the Library rows and collections (`CompleteBooksMenuItem`) and, named after the open list or author, in the File menu (`CompleteBooksMenuState`). It is off while a run exists. `CompleteBooksSheet` (500 pt) holds the parts and keep or replace. Start is off without a source, books or a checked part.
- **Saved per Mac in UserDefaults:** `scanCamera`, `scanInARow`, `lookupSources`, `googleBooksKeyState` (no secret), `selectedList`, `selectedBook`, `openBook`, `openAuthor`, `sidebarWidth`, `listWidth`, `settingsTab`, and the sync keys (`legacyCopyDate`, `syncNoticeShown`, `iCloudLastSynced`, `iCloudFirstTransfer`). The order of the Library rows is in the store, so it syncs.
- **Window frame and columns:** SwiftUI restores the frame only through state restoration (skipped when "Close windows when quitting an application" is on), places new windows on the main display, and lays the columns out at their ideal widths. `restoresWindowFrame(named:)` saves AppKit's frame descriptor (which names the display) under `WindowFrame main` and the column widths, and applies them when the window first becomes key.

## iPhone and iPad

- One `RootView` for every device. The iOS parts come from three modifiers in `PhoneRootChrome.swift` (`phoneSidebarChrome`, `phoneListChrome`, `phoneWindowChrome`): the gear for the settings sheet, the sidebar's Edit button, a bottom bar (New Collection; on the iPhone also Scan and Add), the list toolbar (search, the Sort and View menu, Scan on the iPad, Add) and the list's sort sheet, the full-screen scanner, and hidden ⌘N, ⇧⌘N and ⌘⌫ for a hardware keyboard.
- Rows swipe right for the next step (Start Reading, Finish Reading…) and left for Delete, which asks first. Undo is the system's (shake, three-finger swipe). Context menus are long-press menus.
- Settings is a sheet (`PhoneSettingsView`) with the shared panes stacked: the sources as rows with a switch and drag handles, the key section, iCloud.
- Inside the split view's columns iOS reports a compact width even on an iPad, so iPad checks use `UIDevice.current.userInterfaceIdiom`.
- **iPhone:** portrait only. The split view collapses to Library → list → detail. Small-screen layouts are size-class branches, not copies: the detail stacks the cover over the header, the grid uses columns from 90 pt.
- **Authors:** the Mac's three columns. Collapsed on the iPhone: Library → Authors → author → book. The iPad in portrait slides the overlay away when an author is chosen, as for a tapped book. The author list is plain with the system section index (`sectionIndexLabel`, `listSectionIndexVisibility`).
- **iPad:** landscape keeps sidebar, list and detail open (`.balanced`). Portrait uses `.prominentDetail`: it starts with the list over the detail. Picking a list keeps the sidebar and the book list open in list mode (hiding only the sidebar makes the split view jump the book list to the left edge while the sidebar slides) and slides the sidebar away in grid mode; tapping a book slides the overlays away and shows the detail alone. `RootView` sets the column visibility from `onGeometryChange`, so rotating to landscape opens all columns again.

## Decisions

- **Authors' stack in the detail column.** A `NavigationStack` in the content column of a three-column split view navigates back wrongly on the iPhone (Apple Developer Forums 792882, 727778); one in the detail column is the arrangement Apple's documentation describes.
- **One `RootView` for every device.** The split view collapses on the iPhone into the design's Library → list → detail flow, and the iPad gets the Mac's columns. iOS adds its bars and gestures through modifiers in `iOS/`, so the Mac's view code stays as it is.
