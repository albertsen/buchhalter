import Foundation

public enum LibraryError: LocalizedError {
    case emptyTitle
    case invalidISBN
    case invalidRating
    case invalidYear
    case invalidPages
    case emptyCollectionName
    case duplicateCollectionName
    case collectionNameTaken(String, in: String)
    case collectionNameTakenAtTopLevel(String)
    case collectionInsideItself
    case finishBeforeStart
    case noOpenReading
    case readingAlreadyOpen
    case notWantToRead
    case saveFailed(any Error)

    public var errorDescription: String? {
        switch self {
        case .emptyTitle: String(localized: "A book needs a title.")
        case .invalidISBN: String(localized: "This ISBN is not valid. Check the last digit.")
        case .invalidYear: String(localized: "The year is a number from 1 to 9999.")
        case .invalidPages: String(localized: "The page count is a number from 1 to 99999.")
        case .invalidRating: String(localized: "A rating is half a star to 5 stars.")
        case .emptyCollectionName: String(localized: "A collection needs a name.")
        case .duplicateCollectionName: String(localized: "A collection with this name already exists.")
        case .collectionNameTaken(let name, let parent):
            String(localized: "“\(parent)” already has a collection named “\(name)”.")
        case .collectionNameTakenAtTopLevel(let name):
            String(localized: "There is already a collection named “\(name)” at the top level.")
        case .collectionInsideItself: String(localized: "A collection can’t go inside itself.")
        case .finishBeforeStart: String(localized: "The finish date can't be before the start date.")
        case .noOpenReading: String(localized: "This book is not being read.")
        case .readingAlreadyOpen: String(localized: "This book already has an open reading.")
        case .notWantToRead: String(localized: "Only a book you want to read can be started.")
        case .saveFailed(let error):
            String(localized: "The library could not be saved: \(error.localizedDescription)")
        }
    }
}
