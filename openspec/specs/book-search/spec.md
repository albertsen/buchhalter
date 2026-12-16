# book-search Specification

## Purpose

Lets the user find the book to add by searching the book sources, pick one edition and take it into Add Book, or skip the search and type the book in.

## Requirements

### Requirement: Adding a book starts with a search
Every way of adding a book by hand SHALL open the search dialog titled "Add Book" / „Buch hinzufügen“. Barcode scanning SHALL stay as it is, including "type the ISBN instead", which opens the form with the cursor in the ISBN field.

#### Scenario: Plus button
- **WHEN** the user clicks +, presses ⌘N, chooses "Add Book…" or uses the empty library's button
- **THEN** the search dialog opens with the cursor in the field "Title, author or ISBN" / „Titel, Autor oder ISBN“

#### Scenario: From an author's books
- **WHEN** the user adds a book while an author's books are open
- **THEN** the search field starts with the author's name

### Requirement: One field searches any words or an ISBN
The dialog SHALL have one search field. Text that is a valid ISBN, with or without hyphens, spaces or an "ISBN" prefix, as ISBN-10 or ISBN-13, SHALL be searched as that ISBN. Any other text SHALL be searched as words.

#### Scenario: ISBN with hyphens
- **WHEN** the user searches "978-3-453-42157-5"
- **THEN** the sources are asked for that ISBN

#### Scenario: Words
- **WHEN** the user searches "ishiguro remains"
- **THEN** the sources are asked for books matching both words, whatever field they are in

#### Scenario: Empty field
- **WHEN** the field is empty
- **THEN** "Search" / „Suchen“ is disabled

### Requirement: The user chooses the sources
Under "Search in" / „Suchen in“ the dialog SHALL show a checkbox per book source, in the order from Settings. On iPhone and iPad the sources are checkmarks in the menu "Sources and Sorting" / „Quellen und Sortierung“, which also holds the sorting, and the search field is the system's, in the bottom bar with "Enter Manually" beside it. The first time, the sources that are on in Settings are checked; after that the last choice on the device. The choice SHALL NOT change the Settings.

#### Scenario: Google Books without a key
- **WHEN** no Google Books key is saved
- **THEN** Google Books is disabled with "add a key in Settings" / „Schlüssel in den Einstellungen eintragen“

#### Scenario: Nothing checked
- **WHEN** no source is checked
- **THEN** Search is disabled and the dialog says "Choose a source" / „Quelle wählen“

### Requirement: Results are grouped by source
The dialog SHALL ask all checked sources and by default show their editions in one section per source, the sections in the order from Settings, without merging the results of different sources. Each section SHALL be headed by its source's name. Each row SHALL show a small cover, title, authors, publisher, year, ISBN and language, and "Original: …" for a translation whose original language is known.

#### Scenario: The same ISBN from two sources
- **WHEN** two sources return the same ISBN
- **THEN** it is listed in each source's section, with that source's data

#### Scenario: Translation
- **WHEN** a German translation of an English book is found with its original language
- **THEN** the row reads "German · Original: English" / „Deutsch · Original: Englisch“

#### Scenario: Google Books results
- **WHEN** the list holds a Google Books result
- **THEN** "powered by Google" shows by the list and that row has a "Google Books" link to the book's page

### Requirement: Matching titles come first
Within a source's section and in the mixed list, editions titled with the searched words SHALL come first: every word in the title or an author's name, at least one in the title. Then the others; each group newest first, editions without a year last.

#### Scenario: The title looked for
- **WHEN** the user searches "exit party mandel" and a newer book only mentions those words
- **THEN** "Exit Party" comes before it

### Requirement: Results can be sorted and filtered
A "Sort" / „Sortieren“ menu SHALL offer "By source" / „Nach Quelle“ and "Newest first" / „Neueste zuerst“, the second as one list in which each row names its source. The choice SHALL be kept on the device. The source checkboxes SHALL also filter the results already found, without searching again.

#### Scenario: Newest first
- **WHEN** the user chooses "Newest first"
- **THEN** the results of all sources are one list by year, newest first

#### Scenario: Unchecking a source
- **WHEN** the user unchecks a source while its results show
- **THEN** they are hidden at once, and checking it again shows them without a search

#### Scenario: A source checked after the search
- **WHEN** the user checks a source that the search did not ask
- **THEN** the dialog says "Search again to include %@." / „Suche erneut, um %@ einzubeziehen.“

### Requirement: The search says how it went
While it runs, the dialog SHALL show "Searching…" / „Suche läuft…“ with the sources asked and a Stop button. Afterwards it SHALL show the list with the count, or why there is none.

#### Scenario: Nothing found
- **WHEN** the sources answer with no books
- **THEN** it shows "No books found" / „Keine Bücher gefunden“ and "Try fewer words, another source, or enter the book yourself." / „Versuche weniger Wörter, eine andere Quelle oder gib das Buch selbst ein.“

#### Scenario: One source fails
- **WHEN** one of several sources cannot be reached
- **THEN** the others' results show with "%@ couldn’t be reached." / „%@ war nicht erreichbar.“

#### Scenario: All sources fail
- **WHEN** none of the checked sources can be reached
- **THEN** it shows "Can't reach any book source" / „Keine Buchquelle erreichbar“

#### Scenario: Stop
- **WHEN** the user clicks Stop
- **THEN** the search ends and the dialog is as before the search

### Requirement: A picked edition fills Add Book
Picking an edition ("Add…" / „Hinzufügen…“, Return or a double-click on the Mac, a tap on iOS) SHALL open Add Book over the search, filled with the edition's data, its cover and a synopsis as after Complete. The status SHALL be Want to Read and the book is saved only by "Add Book".

#### Scenario: An edition without a language
- **WHEN** the user picks an edition for which the source names no language
- **THEN** the language in Add Book is "None" / „Keine“

#### Scenario: The edition's language wins
- **WHEN** the user picks an English edition while their books are mostly German
- **THEN** the language in Add Book is English

#### Scenario: Cancel
- **WHEN** the user cancels Add Book
- **THEN** the search dialog shows again with its results

#### Scenario: Saved
- **WHEN** the user clicks "Add Book"
- **THEN** both dialogs close and the new book is shown

#### Scenario: Already in the library
- **WHEN** the picked ISBN is already in the library
- **THEN** Add Book shows its duplicate banner as today

### Requirement: The search can be skipped
"Enter Manually" / „Manuell eingeben“ SHALL open the empty Add Book over the search. A valid ISBN in the search field goes into its ISBN field, and from an author's books the author is filled in; other typed text is not carried over.

#### Scenario: Manual entry
- **WHEN** the user clicks "Enter Manually" with "ishiguro" in the field
- **THEN** Add Book opens empty

### Requirement: A USB scanner searches
The search field SHALL take what a USB barcode scanner types, and the scanner's Return runs the search.

#### Scenario: Scan into the search
- **WHEN** a USB scanner types an ISBN and Return into the open dialog
- **THEN** that ISBN is searched

### Requirement: Agents search with free text
`look_up_book` SHALL accept `query`, search the sources that are on for it as the dialog does and return all their editions, grouped by source, each usable with `fill_from_lookup`.

#### Scenario: Free text
- **WHEN** an agent calls `look_up_book` with `query` "ishiguro remains"
- **THEN** it gets the editions of all sources that are on, source by source, each newest first
