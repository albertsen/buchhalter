# book-links Specification

## Purpose

Takes the user from a book to that book on websites of their choice, and lets them keep the list of those links.

## Requirements

### Requirement: A book's page shows the links
A book's page SHALL show a section "Links" / „Links“ between Collections and Readings, with one entry per usable link, named after the link, in the list's order. A link is usable when it has a name and a valid address. Choosing a link SHALL open the link's address in the device's browser. The book stays unchanged.

#### Scenario: Open a link
- **WHEN** the user chooses "Hugendubel" on a book's page
- **THEN** the browser opens Hugendubel's address with the book's search text

#### Scenario: No usable link
- **WHEN** the list is empty or no link in it is usable
- **THEN** the book's page has no Links section

### Requirement: The search text identifies the book
The app SHALL replace every `{search}` in a link's address with the book's ISBN-13 digits. A book without a valid ISBN SHALL be searched by its title and first author, or its title alone when it has no author. The text is encoded so that spaces, umlauts and characters such as `&` or `#` arrive as part of the search.

#### Scenario: Book with an ISBN
- **WHEN** the book has the ISBN 978-3-596-29431-2
- **THEN** `{search}` becomes 9783596294312

#### Scenario: Book without an ISBN
- **WHEN** the book "Krieg & Frieden" by Leo Tolstoi has no ISBN
- **THEN** the link is searched for "Krieg & Frieden Leo Tolstoi" as one search text

### Requirement: Four links from the start
Until the user changes the list, it SHALL hold Amazon, bücher.de, Hugendubel and Bücher Hacker, in this order, each with its search address.

#### Scenario: First use
- **WHEN** the user has never changed the link list
- **THEN** the four links show on every book and in Settings, on every device, each once

### Requirement: The link list is edited in Settings
Settings SHALL have a tab "Links" / „Links“ on the Mac and a section of that name on iPhone and iPad. There the user SHALL add ("Add Link" / „Link hinzufügen“), remove ("Remove Link" / „Link entfernen“), reorder, and edit each link's "Name" / „Name“ and "Address" / „Adresse“. Changes apply at once. The pane says: "{search} is replaced with the book's ISBN, or without one with its title and first author." / „{search} wird durch die ISBN des Buchs ersetzt, ohne ISBN durch Titel und ersten Autor.“

#### Scenario: Reorder
- **WHEN** the user drags Hugendubel to the top
- **THEN** Hugendubel is the first link on every book

#### Scenario: Add a link
- **WHEN** the user adds a link and enters a name and an address with `{search}`
- **THEN** its link appears on every book

#### Scenario: Empty list
- **WHEN** the user removes the last link
- **THEN** Settings shows "No Links" / „Keine Links“, and the list stays empty after a relaunch

### Requirement: Invalid addresses are explained
An address SHALL be valid when it starts with `https://` or `http://`, contains `{search}` and forms a web address. The pane SHALL keep an invalid address as typed and say what is wrong with it.

#### Scenario: Placeholder missing
- **WHEN** the user enters the address `https://www.thalia.de/`
- **THEN** the pane says "The address needs {search}. Until then the link is not shown on books." / „Der Adresse fehlt {search}. Bis dahin wird der Link bei Büchern nicht angezeigt.“ and no book shows the link

#### Scenario: Start missing
- **WHEN** the address does not start with `https://` or `http://`
- **THEN** the pane says "The address must start with https:// or http://." / „Die Adresse muss mit https:// oder http:// beginnen.“

#### Scenario: Not a web address
- **WHEN** the address has both and still forms no web address
- **THEN** the pane says "This is not a web address." / „Das ist keine Webadresse.“

### Requirement: The default links can be restored
"Restore Default Links" / „Standard-Links wiederherstellen“ SHALL replace the list with the four default links after the user confirms "Restore the default links?" / „Standard-Links wiederherstellen?“ with "Restore" / „Wiederherstellen“.

#### Scenario: Restore
- **WHEN** the user confirms Restore
- **THEN** the list holds exactly the four default links in their default order

#### Scenario: Cancel
- **WHEN** the user chooses Cancel / „Abbrechen“
- **THEN** the list stays as it was

### Requirement: The link list syncs
The link list SHALL sync between the user's devices through iCloud as one list. When two devices change it before syncing, the later change wins as a whole.

#### Scenario: Change on the Mac
- **WHEN** the user renames a link on the Mac and the devices sync
- **THEN** the iPhone shows the new name

### Requirement: Agents use the link list
An agent SHALL get a book's links with the book, read the link list, and replace it or restore the defaults. Changing the list counts as deleting, so the agent asks the user first.

#### Scenario: Agent reads a book
- **WHEN** an agent asks for a book
- **THEN** the answer holds each usable link's name and finished address
