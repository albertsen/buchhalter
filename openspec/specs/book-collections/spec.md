# book-collections Specification

## Purpose

Lets the user group books into their own collections, nest collections inside one another, and see the books of a collection together with those of the collections inside it.

## Requirements

### Requirement: Collections nest to any depth
A collection SHALL be at the top level or inside exactly one other collection, to any depth. Collections that existed before nesting SHALL be at the top level, in their order.

#### Scenario: Three levels
- **WHEN** "Short Stories" is inside "Russian", which is inside "Classics"
- **THEN** each is shown inside its parent

### Requirement: A collection shows the books below it
A collection's list and count SHALL include its own books and those of every collection inside it, each book once. Complete Books on a collection SHALL cover the same books. Each collection SHALL keep its own sort and view.

#### Scenario: Book in parent and child
- **WHEN** a book is in "Classics" and in "Classics › Russian"
- **THEN** "Classics" lists and counts it once

#### Scenario: Book only deeper down
- **WHEN** a book is only in "Short Stories", two levels below "Classics"
- **THEN** "Classics" lists it

### Requirement: Creating a collection
"New Collection" / „Neue Sammlung“ SHALL create a top-level collection. A collection's context menu SHALL offer "New Collection Inside…" / „Neue Sammlung darin…“, which creates one inside it.

#### Scenario: Inside on the Mac
- **WHEN** the user chooses "New Collection Inside…" on "Classics"
- **THEN** "Classics" opens and a name field appears as its last child

### Requirement: Moving a collection
A collection's context menu SHALL offer "Move To" / „Verschieben nach“ with "Top Level" / „Oberste Ebene“ and every collection it can move into, by path, the current place checked. It SHALL NOT offer the collection itself or one inside it. The moved collection keeps its books and collections and goes to the end of its new place.

#### Scenario: Move into another
- **WHEN** the user moves "Russian" to "Owned"
- **THEN** "Owned" contains "Russian" with "Short Stories", and its count includes their books

#### Scenario: Name taken
- **WHEN** the user moves a "French" into "Classics", which already has one
- **THEN** nothing moves and "“Classics” already has a collection named “French”." / „„Klassiker“ enthält schon eine Sammlung namens „Französisch“.“ is shown

#### Scenario: Name taken at the top level
- **WHEN** the user moves "Classics › French" to the top level, where a "French" exists
- **THEN** nothing moves and "There is already a collection named “French” at the top level." / „Auf der obersten Ebene gibt es schon eine Sammlung namens „Französisch“.“ is shown

### Requirement: Dragging on the Mac
On the Mac, dragging a collection onto another SHALL move it inside; dragging it onto the "Collections" / „Sammlungen“ heading SHALL move it to the top level; dragging it between rows SHALL place it there. Dropping a book on a collection SHALL add it to that collection.

#### Scenario: Onto itself
- **WHEN** the user drops a collection on itself or on one inside it
- **THEN** nothing changes

### Requirement: Names are unique among siblings
Two collections with the same parent SHALL NOT have the same name, ignoring case and accents. Collections with different parents MAY.

#### Scenario: Same name elsewhere
- **WHEN** "2026" exists inside "Read" and the user creates "2026" inside "Gifts"
- **THEN** it is created

#### Scenario: Same name beside it
- **WHEN** the user creates "french" inside "Classics", which has "French"
- **THEN** "A collection with this name already exists." / „Eine Sammlung mit diesem Namen gibt es schon.“ is shown

### Requirement: Deleting a collection
Deleting a collection SHALL delete every collection inside it. If any of them holds a book, the app SHALL ask whether to keep the books, delete those in no other collection, or delete all of them. One undo SHALL restore collections and books with their places, sort, view, readings and covers.

#### Scenario: Books in other collections too
- **WHEN** the user deletes a collection with 5 books, 2 of them also in another collection
- **THEN** the app offers "Keep the Books" / „Bücher behalten“, "Delete 3 Books Only in Here" / „3 nur hier liegende Bücher löschen“, "Delete All 5 Books" / „Alle 5 Bücher löschen“ and Cancel, and says "2 of the books are also in other collections." / „2 der Bücher sind auch in anderen Sammlungen.“

#### Scenario: All books only here
- **WHEN** none of the 5 books is in another collection
- **THEN** the app offers "Keep the Books", "Delete 5 Books Too" / „Auch 5 Bücher löschen“ and Cancel

#### Scenario: Empty, with collections inside
- **WHEN** the user chooses "Delete Collection…" on "Classics", which has four collections below it and no books
- **THEN** the app asks "Delete “Classics” and the 4 collections in it?" / „„Klassiker“ und die 4 Sammlungen darin löschen?“ with "The books stay in your library." / „Die Bücher bleiben in deiner Bibliothek.“ and the button "Delete Collections" / „Sammlungen löschen“

#### Scenario: Empty, without
- **WHEN** the collection has no books and none inside
- **THEN** the question and button are as before

### Requirement: Removing a book
"Remove from “…”" / „Aus „…“ entfernen“ SHALL be offered only for a book added to the open collection itself.

#### Scenario: Book from below
- **WHEN** the user views "Classics" and opens the menu of a book that is only in "Russian"
- **THEN** there is no remove item

### Requirement: Nested collections are named by their path
Book menus, the book editor's collection picker, chips and "Move To" SHALL name a nested collection by its path with " › ", listed in tree order.

#### Scenario: Chip
- **WHEN** a book is in "Russian" inside "Classics"
- **THEN** its chip reads "Classics › Russian"

### Requirement: The Mac sidebar folds out
The Mac sidebar SHALL show the system's disclosure triangle on a collection with collections inside, indent each level, and remember on that Mac which are open. A click on the triangle or a double click on the row SHALL fold it out or in.

#### Scenario: Double click
- **WHEN** the user double clicks "Classics", which is folded in
- **THEN** the collections inside it show

#### Scenario: Relaunch
- **WHEN** the user opens "Classics" and relaunches
- **THEN** it is still open

### Requirement: iPhone and iPad drill down
On iPhone and iPad the Library screen and sidebar SHALL list only top-level collections, without triangles. A collection with collections inside SHALL show a ">" after its count of all books, those inside included. An open collection SHALL show its direct collections under "Collections" / „Sammlungen“, above its books under "Books" / „Bücher“. Tapping one opens it; back returns to its parent. A long press offers the collection's menu.

#### Scenario: Drill down
- **WHEN** the user taps "Classics", then "Russian"
- **THEN** "Russian" shows with its count and "Classics", and back returns to "Classics"

#### Scenario: No collections inside
- **WHEN** an open collection has none inside
- **THEN** it shows its books only, without the two headings

#### Scenario: Searching
- **WHEN** the user searches in a collection
- **THEN** only matching books are shown, including those from below

### Requirement: Agents work with nested collections
Agents SHALL see each collection's parent and path, create a collection inside another, move it to a parent or the top level, reorder it among its siblings, and delete it keeping or deleting its books, under the rules above.

#### Scenario: Remove a book that is only below
- **WHEN** an agent removes from "Classics" a book that is only in "Russian"
- **THEN** nothing changes and the answer says the book is not in "Classics" itself

### Requirement: Devices converge
After a sync, every device SHALL show the same tree without asking. Collections with the same parent and name SHALL become one, with all their books and collections. If two devices moved collections into each other, the oldest of them SHALL go to the top level.

#### Scenario: Created twice
- **WHEN** two devices each create "Russian" inside "Classics"
- **THEN** one "Russian" remains with both sets of books

#### Scenario: Deleted and added to
- **WHEN** one device deletes "Classics" while another creates a collection inside it
- **THEN** the new collection appears at the top level
