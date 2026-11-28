import Foundation
import Testing
@testable import BuchhalterCore

@MainActor
struct ReadingOperationsTests {
    @Test func finishNeedsOnlyADate() throws {
        let t = try TestLibrary()
        let book = try t.add("A", status: .reading, started: date(2026, 10, 3))
        try t.library.finishReading(book, on: date(2026, 11, 1), rating: nil, notes: nil)
        #expect(book.status == .finished)
        #expect(book.currentReading?.endedAt == date(2026, 11, 1))
        #expect(book.currentReading?.stars == nil)
    }

    @Test func finishRefusesBeforeStartAndWrongState() throws {
        let t = try TestLibrary()
        let book = try t.add("A", status: .reading, started: date(2026, 10, 3))
        #expect(throws: LibraryError.self) {
            try t.library.finishReading(book, on: date(2026, 10, 1), rating: nil, notes: nil)
        }
        #expect(throws: LibraryError.self) {
            try t.library.finishReading(book, on: date(2026, 10, 5), rating: 9, notes: nil)
        }
        #expect(book.status == .reading)
        let want = try t.add("B", status: .wantToRead)
        #expect(throws: LibraryError.self) {
            try t.library.finishReading(want, on: date(2026, 10, 5), rating: nil, notes: nil)
        }
    }

    @Test func abandonWithAndWithoutADate() throws {
        let t = try TestLibrary()
        let a = try t.add("A", status: .reading, started: date(2026, 10, 3))
        let b = try t.add("B", status: .reading, started: date(2026, 10, 3))
        try t.library.abandonReading(a, on: date(2026, 11, 5), notes: "Boring")
        try t.library.abandonReading(b, on: nil, notes: nil)
        #expect(a.status == .abandoned && a.currentReading?.endedAt == date(2026, 11, 5))
        #expect(a.currentReading?.notes == "Boring")
        #expect(b.status == .abandoned && b.currentReading?.endedAt == nil)
    }

    @Test func readAgainCreatesASecondReadingNotASecondBook() throws {
        let t = try TestLibrary()
        let book = try t.add("A", status: .read, started: date(2019, 1, 12), finished: date(2019, 3, 2))
        #expect(throws: Never.self) { try t.library.readAgain(book) }
        #expect(book.status == .reading)
        #expect(book.readings?.count == 2)
        #expect(t.library.fetchBooks().count == 1)
        #expect(book.readingsNewestFirst.map(\.status) == [.reading, .finished])
        #expect(throws: LibraryError.self) { try t.library.readAgain(book) }
    }

    @Test func startReadingMovesWantToReadToReadingToday() throws {
        let t = try TestLibrary()
        let book = try t.add("A", status: .wantToRead)
        try t.library.startReading(book, today: date(2026, 11, 17))
        #expect(book.status == .reading)
        #expect(book.currentReading?.startedAt == Calendar.current.startOfDay(for: date(2026, 11, 17)))
        #expect(book.readings?.count == 1)
    }

    @Test func startReadingRefusesEveryOtherStatus() throws {
        let t = try TestLibrary()
        let reading = try t.add("A", status: .reading, started: date(2026, 10, 3))
        let read = try t.add("B", status: .read, started: date(2019, 1, 12), finished: date(2019, 3, 2))
        let none = try t.add("C", status: nil)
        let abandoned = try t.add("D", status: .reading, started: date(2026, 10, 3))
        try t.library.abandonReading(abandoned, on: nil, notes: nil)
        for book in [reading, read, none, abandoned] {
            #expect(throws: LibraryError.self) { try t.library.startReading(book) }
        }
        #expect(reading.currentReading?.startedAt == date(2026, 10, 3))
    }

    @Test func applyStatusRules() throws {
        let t = try TestLibrary()
        let book = try t.add("A", status: .wantToRead)
        var draft = BookDraft(book: book)
        draft.status = .reading
        draft.startedAt = date(2026, 1, 1)
        try t.library.updateBook(book, with: draft)
        #expect(book.readings?.count == 1 && book.status == .reading)
        draft.status = .read
        try t.library.updateBook(book, with: draft)
        draft = BookDraft(book: book)
        draft.status = .reading
        draft.startedAt = date(2026, 6, 1)
        try t.library.updateBook(book, with: draft)
        #expect(book.readings?.count == 2)
        #expect(book.status == .reading)
        #expect(book.readingsNewestFirst.first?.startedAt == date(2026, 6, 1))
    }

    @Test func notesAreSavedWhileReading() throws {
        let t = try TestLibrary()
        let book = try t.add("A", status: .wantToRead)
        var draft = BookDraft(book: book)
        draft.status = .reading
        draft.notes = "  Slow start  "
        try t.library.updateBook(book, with: draft)
        #expect(book.currentReading?.notes == "Slow start")
        // Finishing in the editor keeps them.
        draft = BookDraft(book: book)
        draft.status = .read
        try t.library.updateBook(book, with: draft)
        #expect(book.currentReading?.notes == "Slow start")
        #expect(book.readings?.count == 1)
    }

    @Test func aNewReadingDoesNotCopyTheFinishedOnesNotes() throws {
        let t = try TestLibrary()
        let book = try t.add("A", status: .read, started: date(2026, 1, 1), finished: date(2026, 2, 1), notes: "Great")
        let finished = try #require(book.currentReading)
        var draft = BookDraft(book: book)
        draft.status = .reading
        try t.library.updateBook(book, with: draft)
        #expect(book.currentReading?.notes == nil)
        #expect(finished.notes == "Great")

        let other = try t.add("B", status: .read, finished: date(2026, 2, 1), notes: "Great")
        draft = BookDraft(book: other)
        draft.status = .reading
        draft.notes = "Second time"
        try t.library.updateBook(other, with: draft)
        #expect(other.currentReading?.notes == "Second time")
    }

    @Test func wantToReadLeavesNotesAlone() throws {
        let t = try TestLibrary()
        let book = try t.add("A", status: .reading, started: date(2026, 1, 1))
        let reading = try #require(book.currentReading)
        try t.library.updateReading(reading, startedAt: reading.startedAt, endedAt: nil, rating: nil, notes: "Kept")
        var draft = BookDraft(book: book)
        draft.status = .wantToRead
        draft.notes = ""
        try t.library.updateBook(book, with: draft)
        #expect(reading.status == .wantToRead && reading.notes == "Kept")
    }

    @Test func wantToReadIsNotListedAsAReading() throws {
        let t = try TestLibrary()
        let book = try t.add("A", status: .wantToRead)
        #expect(book.readingsNewestFirst.isEmpty)
    }

    @Test func updateAndDeleteReadingIncludingTheLastOne() throws {
        let t = try TestLibrary()
        let book = try t.add("A", status: .read, started: date(2019, 1, 12), finished: date(2019, 3, 2), rating: 3)
        let reading = try #require(book.currentReading)
        try t.library.updateReading(reading, startedAt: date(2019, 1, 1), endedAt: date(2019, 4, 1), rating: 5, notes: "Re-read")
        #expect(reading.stars == 5 && reading.endedAt == date(2019, 4, 1) && reading.notes == "Re-read")
        #expect(throws: LibraryError.self) {
            try t.library.updateReading(reading, startedAt: date(2019, 5, 1), endedAt: date(2019, 4, 1), rating: 5, notes: nil)
        }
        #expect(throws: LibraryError.self) {
            try t.library.updateReading(reading, startedAt: nil, endedAt: nil, rating: 0, notes: nil)
        }
        try t.library.deleteReading(reading)
        #expect(book.status == nil)
        #expect(t.library.fetchBooks().count == 1)
    }

    @Test func currentReadingIsTheLatestCreatedNotTheLatestStarted() throws {
        let t = try TestLibrary()
        let book = try t.add("A", status: .read, started: date(2019, 1, 1), finished: date(2019, 2, 1))
        try t.library.readAgain(book)
        let older = try #require(book.readingsNewestFirst.last)
        try t.library.updateReading(older, startedAt: date(2030, 1, 1), endedAt: date(2030, 2, 1), rating: nil, notes: nil)
        #expect(book.status == .reading)
    }
}

@MainActor
struct HalfStarTests {
    @Test func halfStepsAreAcceptedOthersRefused() throws {
        let t = try TestLibrary()
        let book = try t.add("A", status: .read, finished: date(2026, 2, 1), rating: 3.5)
        #expect(book.displayRating == 3.5)
        let reading = try #require(book.currentReading)
        try t.library.updateReading(reading, startedAt: nil, endedAt: date(2026, 2, 1), rating: 0.5, notes: nil)
        #expect(reading.stars == 0.5)
        for bad in [0.0, 0.3, 4.75, 5.5, -1] {
            #expect(throws: LibraryError.self, "\(bad)") {
                try t.library.updateReading(reading, startedAt: nil, endedAt: date(2026, 2, 1), rating: bad, notes: nil)
            }
        }
        #expect(reading.stars == 0.5)
    }

    @Test func halfStarsSurviveUndo() throws {
        let t = try TestLibrary(undo: true)
        let book = try t.add("A", status: .reading, started: date(2026, 1, 1))
        try t.library.finishReading(book, on: date(2026, 2, 1), rating: 4.5, notes: nil)
        try t.library.updateReading(try #require(book.currentReading), startedAt: date(2026, 1, 1), endedAt: date(2026, 2, 1), rating: 2.5, notes: nil)
        t.undo?.undo()
        #expect(book.currentReading?.stars == 4.5)
        t.undo?.redo()
        #expect(book.currentReading?.stars == 2.5)
    }
}

struct StarClickTests {
    @Test func firstClickWholeSecondHalfThirdWhole() {
        var rating: Double? = nil
        rating = StarClick.rating(afterClicking: 4, current: rating)
        #expect(rating == 4)
        rating = StarClick.rating(afterClicking: 4, current: rating)
        #expect(rating == 3.5)
        rating = StarClick.rating(afterClicking: 4, current: rating)
        #expect(rating == 4)
        #expect(StarClick.rating(afterClicking: 2, current: 3.5) == 2)
        #expect(StarClick.rating(afterClicking: 1, current: 1) == 0.5)
    }
}
