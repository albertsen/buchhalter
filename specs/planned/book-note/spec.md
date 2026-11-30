# Book Note

Every book gets one note of its own, not tied to a reading: why you want to read it, who recommended it, links to reviews. It is edited in a new tab of Edit Book and shown in the book's detail, where web addresses are clickable.

Design: https://claude.ai/artifact/KWjhfRAqkfyM8d4sYB3ggT (section "Book Note")

## Problem

1. The only place for free text is a reading's Notes, which belong to one read-through. A book on Want to Read has no reading with notes, and a note about the book itself ("Anna recommended it", a review's address) does not belong to any reading.
2. A link pasted into a reading's notes is plain text: it has to be copied into a browser.

## Experience

### The Note tab

Add Book and Edit Book get a tab after Book: `Book` · `Note` · `Reading` · `Synopsis` / `Buch` · `Notiz` · `Lektüre` · `Inhalt`, on the Mac and on iOS (where the four tabs share the width).

- The tab is one plain text area that fills it, like the Synopsis tab. No hint line.
- The note is kept as typed, line breaks included, with blank space trimmed at the start and the end. An empty note is no note.
- Save saves it with the rest of the book; Cancel drops it. Complete never touches the note.
- The tab has no dot: nothing but the user fills it.

### In the book's detail

A section `Note` / `Notiz` sits between the header and the synopsis. A book without a note shows no section.

- The text is in the normal (sans-serif) font, line breaks kept. After four lines it is cut, with `More` / `Mehr`; the whole note shows with `Less` / `Weniger` under it, as for the synopsis.
- Every web address in it (starting with `https://`, `http://` or `www.`) is a link in the accent colour. A click (Mac) or a tap (iOS) opens it in the browser; `www.` addresses open with https. The pointer turns into a hand over a link on the Mac.
- **Mac:** a click on the text, not on a link, edits it in place, as the synopsis does: Return or a click elsewhere saves, ⌥Return or ⇧Return is a new line, Escape cancels. Clearing the text removes the section. Each change is one undo step, "Edit Book" / „Buch bearbeiten“.
- **iOS:** a long press on the text offers `Copy` / `Kopieren`, `Edit…` / `Bearbeiten…` (Edit Book on the Note tab) and `Remove Note` / `Notiz entfernen`. Remove asks nothing; it is one undo step, "Remove Note" / „Notiz entfernen“, and shaking brings it back.

### Adding a note

A book without a note has `Add Note…` / `Notiz hinzufügen…` in its context menu (right-click on the Mac, long press on iOS) and in the Mac's Book menu. It opens Edit Book on the Note tab. A book with a note has `Edit Note…` / `Notiz bearbeiten…` in the same places.

### Sync and agents

The note syncs to every device like the book's other fields. Agents read it with the book and can set or clear it when they add or change a book.

## Goals

- Edit Book shows the tabs Book, Note, Reading and Synopsis on the Mac and on iOS.
- A note typed in the Note tab and saved shows in the detail between the header and the synopsis.
- A note with an `https://` address shows it as a link, and a click opens the page in the browser; a `www.` address opens too.
- A note longer than four lines is cut with More, and More shows the whole note with Less.
- On the Mac, clicking the note's text edits it in place, Return saves, Escape cancels, and ⌘Z undoes the change.
- On the iPhone, a long press on the note offers Copy, Edit… and Remove Note.
- A book without a note shows no Note section and offers Add Note… in its context menu.
- A note written on the Mac shows on the iPhone after sync.
- An agent's get_book shows the note, and update_book with a note changes it.
- All texts of the feature appear in German with the app in German.

## Non-goals

- No formatting (bold, lists) and no link titles: the note is plain text with clickable addresses.
- Email addresses and phone numbers are not made clickable.
- The search field does not search the note.
- The reading's own Notes stay as they are.
- No note in the book lists or the grid.
