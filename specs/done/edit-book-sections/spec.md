# Edit Book Sections

Add Book and Edit Book move the reading (status, dates, rating, notes) out of the book fields into a section of its own, on the Mac and on iOS, and the Notes label lines up with its text.

Design: https://claude.ai/artifact/KWjhfRAqkfyM8d4sYB3ggT (section "Edit Book sections")

## Problem

1. The Details tab holds every book field and the reading below them: Status, Started, Finished on, Rating, Notes, Collections and Date Added. With a finished book that is 15 rows on the Mac, and on the iPhone the reading sits at the end of a long scroll.
2. The Notes label sits directly under the Rating label, next to the top edge of the text area, not next to its first line. In German "Bewertung" and "Notizen" read as one block. Edit Reading has the same problem.

## Experience

### Three tabs on the Mac

Under the hint line, Add Book and Edit Book show three tabs instead of two: `Book` · `Reading` · `Synopsis` / `Buch` · `Lektüre` · `Inhalt`. Details is renamed Book, because the reading is a detail too. "Lektüre" is the word the detail's Readings section and Edit Reading already use.

- The sheet always opens on Book, in Add Book, Edit Book, the scan flow and "Type ISBN Instead". Edit Synopsis… from the detail still opens on Synopsis.
- The sheet has one size, 650 × 700 pt, for every tab and every state of Complete. It fits the Book tab with Complete's banner and the duplicate banner; when offer notes make the Book tab taller, it scrolls. Reading and Synopsis fill the same space. The header keeps room for a two-line message, so the tabs stay in place while Complete's messages change. Complete is one button: while a lookup runs it shows a spinner and `Stop` / `Stopp` at the same width, and clicking it stops the lookup.
- The tab a user leaves keeps what they typed; Cancel drops everything, Save saves everything, from any tab.
- Each tab has its own label column, as wide as its widest label.

### The Book tab

The book fields as today, from Title through Cover, then a divider, `Collections` and `Date Added`. Collections and Date Added stay here because they belong to the book, not to one reading. The duplicate banner and everything Complete fills stay on this tab.

### The Reading tab

`Status` with Want to Read, Reading and Read, as today; clicking the selected one still clears it. What follows depends on the status:

- **Reading:** `Started`, then `Notes`.
- **Read:** `Started`, `Finished on`, `Rating` with `Clear`, then `Notes`.
- **Want to Read, or no status:** a grey line under the status: "Dates, a rating and notes come with Reading and Read." / „Daten, Bewertung und Notizen gibt es bei „Lese ich" und „Gelesen"." The rest of the tab stays empty. No status means the book has no reading, or its current reading is abandoned; no segment is selected, as today.

Notes now also appear while the status is Reading; today they appear only for Read. Choosing Reading still sets Started to today when it is empty. Switching between statuses keeps the dates, rating and notes in the sheet; what is saved follows the status, as today.

The Notes text area fills the rest of the tab below the rows above it. Its label lines up with the first line of text inside the area.

When the finish date is before the start date, the red line "The finish date can't be before the start date." / „Das Enddatum darf nicht vor dem Startdatum liegen." shows under the dates and Save is off, as today.

### Dots on the tabs

- Synopsis: a green dot when Complete filled the synopsis or offers another one, as today.
- Reading: a red dot while the finish date is before the start date, so that the reason for the disabled Save is visible from Book and Synopsis.

Complete never fills reading fields, so Reading gets no green dot.

### iPhone and iPad

The sheet has the same three tabs as the Mac, full width under the header, a finger high (32 pt). They stay in place; the selected tab's content scrolls under them.

- Book: the book fields as on the Mac, then Collections and Date Added. The Reading and Synopsis rows are gone.
- The cover has no buttons beside it. Tapping it opens a menu: `Choose Photo…` / `Foto auswählen…`, `Take Photo…` / `Foto aufnehmen…` (with a camera) and `Remove Image` / `Bild entfernen` (with a cover).
- The Cover label lines up with the top of the cover, on iOS and on the Mac.
- Reading: the same controls and states as the Mac's Reading tab; Notes is a 220 pt text area.
- Synopsis: the text area, the source line and Remove Synopsis, as on the Mac. The ⋯ menu is gone.
- The green and red dots sit beside the tab labels, as on the Mac.
- Cancel and Save in the navigation bar work from any tab.
- The iPad shows the same sheet.

### Edit Reading

The Notes label lines up with the first line of text in its text area, as in the Reading tab. Nothing else changes.

## Goals

- Edit Book on the Mac shows the tabs Book, Reading and Synopsis, and opens on Book.
- The Book tab of a finished book ends with Cover, Collections and Date Added; it shows no Status, dates, Rating or Notes.
- The Reading tab of a finished book shows Status, Started, Finished on, Rating and Notes.
- Switching between the three tabs, and Complete filling the sheet, never change the sheet's size, no black strip appears at its top, and the tabs do not move while Complete runs.
- Choosing Reading on the Reading tab shows Started (today, when it was empty) and Notes.
- Choosing Want to Read, or clearing the status, shows only the grey line under the status.
- A finish date before the start date shows the red line and turns Save off; switching to Book shows a red dot on Reading.
- The Notes label lines up with the first line of the notes, in Edit Book and in Edit Reading.
- Notes typed while the status is Reading are saved and show in the book's Readings section.
- On the iPhone and the iPad, Edit Book shows the tabs Book, Reading and Synopsis under the header; a change on Reading is saved with Save and dropped with Cancel.
- On the iPhone, tapping the cover in Edit Book offers Choose Photo…, Take Photo… and Remove Image; no buttons sit beside it.
- With the app in German the tabs read Buch, Lektüre, Inhalt and the grey line is German.

## Non-goals

- No new fields, and no change to what saving does with the status, dates, rating and notes.
- No keyboard shortcuts for the tabs.
- No change to the book detail, its Readings section or the status actions (Start Reading, Finish Reading…, Abandon…).
- Edit Reading changes only the Notes alignment.
- No way to set Abandoned from the Reading tab; an abandoned reading is left alone, as today.
