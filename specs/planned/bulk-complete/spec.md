# Complete Books

Complete Books runs Complete over a whole list or collection in the background on the Mac. It goes at a pace the book sources allow, and picks up where it left off after a pause or a quit.

Design: https://claude.ai/artifact/KWjhfRAqkfyM8d4sYB3ggT (section "Complete Books")

## Problem

1. Filling in books that were added by hand or imported means opening each one in Edit Book and clicking Complete: one book at a time, for dozens or hundreds of books.
2. `buchhalter-cli find-covers` fills covers only. It runs from the Terminal with Buchhalter closed, and works on the library from before sync.
3. Asking the sources for many books in a row can hit their limits: Open Library allows 1 request per second without a contact in the request, and Google Books has a daily quota per key, about 1,000 requests. Nothing in Buchhalter paces requests today.

## Experience

### Starting a run

`Complete Books…` / `Bücher vervollständigen…` is in the right-click menu of every Library row (Reading, Want to Read, Read, All Books) and every collection in the sidebar. The File menu has `Complete Books in “Read in 2026”…` / `Bücher in „Gelesen 2026“ vervollständigen…` for the open list, under Scan Barcode…. With Authors open, it works on the open author's books ("Complete Books by Thomas Mann…" / „Bücher von Thomas Mann vervollständigen…"); with no author open it is off.

The item is off while a run goes on, with the tooltip "Books are already being completed." / „Es werden bereits Bücher vervollständigt.“ The run works on the books in the list when Start is clicked. Books added to the list later are not part of it.

The feature is on the Mac only. The books it fills sync to the iPhone and iPad as usual.

### The start sheet

Titled "Complete Books" / „Bücher vervollständigen“, with the list's name and its number of books under it ("Read in 2026 · 23 books" / „Gelesen 2026 · 23 Bücher“).

- **Look up** / **Nachschlagen:** three checkboxes, all on: `Book data` / `Buchdaten` (title, subtitle, authors, year, pages, languages, publisher, ISBN), `Covers` / `Cover`, `Synopses` / `Inhaltsangaben`. With none checked, Start is off.
- **Values a book already has** / **Vorhandene Werte:**
  - `Keep them, fill only empty fields` / `Behalten, nur leere Felder füllen` (the default).
  - `Replace them with the source’s values` / `Durch die Werte der Quelle ersetzen`. This replaces the subtitle, year, pages, languages, publisher, ISBN, cover and synopsis with what the source has. A value the source doesn't have stays. Title and authors are never replaced.
  - Under both: "Status, dates, rating, notes and collections are never changed." / „Status, Daten, Bewertung, Notizen und Sammlungen werden nie geändert.“
- `Cancel` / `Abbrechen` and `Start` / `Starten`. With no source on, Start is off with "Turn on a source in Settings", as for Complete. With no books in the list, Start is off.

### One book

The run takes the books in the list's order, one at a time, and asks the sources as Complete does: by ISBN, then by title and authors, the first source that finds the book supplies it. Each book's changes are saved when the book is done. Each book ends as one of:

- **Filled in** / **Ergänzt:** at least one field, the cover or the synopsis changed.
- **Nothing missing** / **Nichts fehlte:** with "Keep them", a book that already has everything checked is skipped without asking any source. A book the source found but had nothing new for counts here too.
- **Needs a choice** / **Auswahl nötig:** the sources found several editions. The book is not changed.
- **Not found** / **Nicht gefunden:** no source found the book, or it has neither an ISBN nor a title and an author to search by.

A book the user edits during the run is completed as it is when its turn comes. A book deleted before its turn is left out of the counts.

### Rate limits

- Requests to each source are spaced so the run stays under its limits (for Open Library, at most 1 per second).
- When a source answers that it is asked too often, the run waits as long as the source says, or 1 minute when it says nothing. Then it goes on with the same book. The popover says "Open Library asked to slow down. Continuing in 40 seconds." / „Open Library bittet um eine Pause. Weiter in 40 Sekunden.“ with the source's name, and the sidebar line reads "Completing books · waiting" / „Bücher werden vervollständigt · wartet“.
- When Google Books' daily quota is used up, the run goes on with the other sources: "Google Books’ daily limit is used up. Continuing with the other sources; Google Books comes back tomorrow." / „Das Tageslimit von Google Books ist aufgebraucht. Es geht mit den anderen Quellen weiter; Google Books ist morgen wieder dabei.“ From the next day on Google Books is asked again. When Google Books is the only source on, the run waits until the next day. The Settings line for the key does not turn red for this.
- When no source can be reached (offline): "No connection to the book sources. Continuing when the Mac is online." / „Keine Verbindung zu den Buchquellen. Es geht weiter, sobald der Mac online ist.“ The book that failed is tried again.
- A source switched off or on in Settings during a run counts from the next book.

### Progress

While a run goes on, the bottom of the sidebar shows "Completing books · 12 of 23" / „Bücher werden vervollständigt · 12 von 23“ with a progress bar, above the MCP server line when that shows. A click opens a popover:

- "Completing “Read in 2026”" / „„Gelesen 2026“ wird vervollständigt“, the progress bar, "12 of 23 · Now: Buddenbrooks" / „12 von 23 · Jetzt: Buddenbrooks“.
- The four counts so far, and the time left ("About 1 minute left" / „Noch etwa 1 Minute“).
- `Pause` / `Pausieren` and `Stop` / `Stoppen`. Paused, the bar turns grey, the line reads "Completing books · paused" / „Bücher werden vervollständigt · pausiert“, and the buttons are `Resume` / `Fortsetzen` and `Stop`.

Stop asks nothing. What was filled stays, and the run ends as below with "Stopped · 12 of 23" / „Gestoppt · 12 von 23“.

### After a quit

A run that was going on when Buchhalter quit, crashed or the Mac restarted goes on by itself at the next launch, with the first book not yet done and the same choices. A paused run stays paused across launches. Counts and lists carry over.

### The end

The sidebar line reads "Completed 23 books · 2 need a choice" / „23 Bücher vervollständigt · 2 brauchen eine Auswahl“, or "Completed 23 books · nothing was missing" / „23 Bücher vervollständigt · nichts fehlte“. It stays, also across launches, until Done. The popover shows:

- "Completed “Read in 2026”" / „„Gelesen 2026“ vervollständigt“, the number of books and when it ended, and the four counts.
- **Needs a choice:** each book with its number of editions and `Choose…` / `Auswählen…`, which opens Edit Book with the edition picker.
- **Not found:** each book with `Edit…` / `Bearbeiten…`, which opens Edit Book.
- A book saved in Edit Book from there leaves its list.
- `Done` / `Fertig` removes the line and the results. A new run can start right away.

### No undo

A run is not an undo step and cannot be undone. Edits the user makes in between keep their own undo steps.

### Agents

The MCP server can start a run on a list or collection, with the same choices as the sheet. It can also read the progress, the counts and the two lists, and pause, resume or stop the run. Starting a run while one goes on gives "Books are already being completed."

## Goals

- Right-clicking a collection shows Complete Books…; the sheet names it and its number of books.
- With "Keep them" and only Covers checked, a run over a list fills missing covers and changes nothing else.
- With "Replace them", a book's year and publisher take the source's values; its title, authors, status, rating and notes stay.
- A book with several editions ends on Needs a choice unchanged, and Choose… opens Edit Book with the edition picker.
- The sidebar line shows the progress while you keep working in the window, and the popover shows the current book and the counts.
- Pause holds the run, Resume continues with the next book, and Stop keeps what was filled.
- Quitting Buchhalter during a run and opening it again continues with the next book, not the first.
- A run over 100 books sends Open Library at most 1 request per second.
- When Google Books' quota is used up, the run goes on with the other sources and the key's Settings line stays green.
- Offline, the run waits and continues when the Mac is online again.
- Done removes the sidebar line.
- An agent can start a run on a collection and read its results.
- All texts of the feature appear in German with the app in German.

## Non-goals

- No run on the iPhone or iPad, and no selection of several books in a list.
- No undo for a run.
- No macOS notification when a run ends.
- No review of differing values: "Keep them" leaves them, "Replace them" takes them.
- Title and authors are never replaced.
- No change to `buchhalter-cli find-covers`.
- No contact in the requests to raise Open Library's limit.
