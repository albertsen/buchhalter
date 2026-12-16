import SwiftUI
import BuchhalterCore

/// Add Book's first step: search the book sources, pick an edition and Add
/// Book opens over this sheet, filled with it; or enter the book by hand.
/// Cancelling Add Book comes back to the results.
struct BookSearchSheet: View {
    @Environment(\.library) private var library
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @Environment(\.colorScheme) private var colorScheme
    @Environment(BookSources.self) private var sources

    var model: WindowModel
    var books: [Book]
    var collections: [Collection]
    /// Set when the search was opened from an author's books.
    var initialAuthor: AuthorDraft?
    var onAdded: (UUID) -> Void
    var onShowBook: (UUID) -> Void

    /// The sources last checked here, "dnb,openLibrary"; nil until the first change.
    @AppStorage("searchSources") private var savedSources: String?
    @AppStorage("searchOrder") private var order = BookSearchOrder.source
    @State private var text: String
    @State private var search = BookSearchModel()
    @State private var selection: LookupRecord.ID?
    @State private var editor: EditorRequest?
    /// How Add Book, open over the search, ended.
    @State private var outcome = Outcome.cancelled
    @FocusState private var focus: Field?

    private enum Field { case query, results }

    private enum Outcome: Equatable {
        case cancelled, added(UUID), showBook(UUID)
    }

    private struct EditorRequest: Identifiable {
        let id = UUID()
        /// Nil: enter the book by hand.
        var picked: PickedEdition?
        var isbn: String?
    }

    init(
        model: WindowModel, books: [Book], collections: [Collection], initialAuthor: AuthorDraft? = nil,
        onAdded: @escaping (UUID) -> Void, onShowBook: @escaping (UUID) -> Void
    ) {
        self.model = model
        self.books = books
        self.collections = collections
        self.initialAuthor = initialAuthor
        self.onAdded = onAdded
        self.onShowBook = onShowBook
        _text = State(initialValue: initialAuthor?.name ?? "")
    }

    // MARK: Derived

    private var chosen: Set<LookupSource> {
        sources.list.searchSelection(saved: savedSources, hasGoogleKey: sources.hasGoogleKey)
    }

    private var query: LookupQuery? { LookupQuery.search(text) }
    private var canSearch: Bool { query != nil && !chosen.isEmpty }
    /// The results as listed: filtered by the checkboxes and sorted.
    private var shownRecords: [LookupRecord] {
        guard case .results(let results) = search.phase else { return [] }
        return results.shown(chosen, order: order).records
    }
    private var selected: LookupRecord? { shownRecords.first { $0.id == selection } }
    private var showsGoogle: Bool { shownRecords.contains { $0.source == .googleBooks } }

    // MARK: Body

    var body: some View {
        content
            .onAppear { focus = .query }
            .onDisappear { search.stop() }
            .onChange(of: search.phase) { _, phase in
                guard case .results = phase, let first = shownRecords.first else { return }
                selection = first.id
                #if os(macOS)
                // Return then adds the selected row.
                focus = .results
                #endif
            }
            // A hidden row cannot stay selected.
            .onChange(of: chosen) {
                if selected == nil { selection = shownRecords.first?.id }
            }
            .sheet(item: $editor, onDismiss: editorClosed) { request in editorSheet(request) }
    }

    #if os(iOS)
    private var content: some View {
        NavigationStack {
            statusArea
                .navigationTitle("Add Book")
                .navigationBarTitleDisplayMode(.inline)
                .phoneSearchChrome(
                    text: $text, onSearch: runSearch, onClose: { dismiss() }, onEnterManually: enterManually
                ) {
                    Section("Search in") {
                        ForEach(sources.list.entries) { entry in
                            sourceToggle(entry.source)
                        }
                    }
                    Picker("Sort", selection: $order) {
                        Text("By source").tag(BookSearchOrder.source)
                        Text("Newest first").tag(BookSearchOrder.newest)
                    }
                    .pickerStyle(.inline)
                }
        }
    }
    #else
    // One size for every state: a sheet that resizes shows a black strip at its top.
    private var content: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Add Book").font(.system(size: 17, weight: .bold))
                Spacer()
                if showsGoogle { PoweredByGoogleMark() }
            }
            // The mark comes and goes; the line's height doesn't.
            .frame(height: 24)
            .padding(.horizontal, 24)
            .padding(.top, 20)
            .padding(.bottom, 12)
            HStack(spacing: 8) {
                searchField
                Button("Search") { runSearch() }
                    .disabled(!canSearch)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 10)
            sourceToggles.padding(.horizontal, 24).padding(.bottom, 10)
            statusArea
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(Color.secondary.opacity(0.3)) }
                .padding(.horizontal, 12)
            HStack(spacing: 8) {
                Button("Enter Manually") { enterManually() }
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Add…") { if let selected { pick(selected) } }
                    // While the field has the cursor, Return searches.
                    .keyboardShortcut(focus == .query ? nil : KeyboardShortcut.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .disabled(selected == nil)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 14)
        }
        .frame(width: 650, height: 640)
    }
    #endif

    // MARK: Search

    #if os(macOS)
    private var searchField: some View {
        TextField("Title, author or ISBN", text: $text)
            .textFieldStyle(.roundedBorder)
            .autocorrectionDisabled()
            .focused($focus, equals: .query)
            // Also the Return a USB barcode scanner sends.
            .onSubmit { runSearch() }
    }

    private var sourceToggles: some View {
        FlowLayout(spacing: 12) {
            Text("Search in")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            ForEach(sources.list.entries) { entry in
                sourceToggle(entry.source)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    #endif

    private func sourceToggle(_ source: LookupSource) -> some View {
        let needsKey = source == .googleBooks && !sources.hasGoogleKey
        let isOn = Binding(
            get: { chosen.contains(source) },
            set: { on in
                var next = chosen
                if on { next.insert(source) } else { next.remove(source) }
                savedSources = sources.list.ordered(next).map(\.rawValue).joined(separator: ",")
            }
        )
        #if os(macOS)
        return HStack(spacing: 6) {
            Toggle(isOn: isOn) { Text(verbatim: source.displayName) }
                .toggleStyle(.checkbox)
                .disabled(needsKey)
            if needsKey {
                Text("add a key in Settings")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
        }
        .font(.system(size: 12))
        #else
        // A menu item: the second text is its subtitle.
        return Toggle(isOn: isOn) {
            Text(verbatim: source.displayName)
            if needsKey { Text("add a key in Settings") }
        }
        .disabled(needsKey)
        // So several sources can be switched at once.
        .menuActionDismissBehavior(.disabled)
        #endif
    }

    private func runSearch() {
        guard canSearch, let query else { return }
        selection = nil
        search.search(query, using: sources.lookup(for: chosen))
    }

    // MARK: States

    @ViewBuilder
    private var statusArea: some View {
        Group {
            switch search.phase {
            case .idle:
                if chosen.isEmpty {
                    message("Choose a source", "Turn on at least one source to search.")
                } else {
                    #if os(macOS)
                    message("Find the book to add", "Type a title, an author, a publisher or an ISBN, then press Return.")
                    #else
                    message("Find the book to add", "Type a title, an author, a publisher or an ISBN.")
                    #endif
                }
            case .searching(let asked):
                searching(asked)
            case .unreachable:
                message("Can't reach any book source", "Check the internet connection.")
            case .results(let results):
                found(results)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        #if os(macOS)
        .background(Color(nsColor: .textBackgroundColor))
        #endif
    }

    @ViewBuilder
    private func found(_ results: BookSearchResults) -> some View {
        let shown = results.shown(chosen, order: order)
        let unsearched = results.unsearched(sources.list.ordered(chosen))
        if chosen.isEmpty {
            message("Choose a source", "Turn on at least one source to search.")
        } else if !shown.records.isEmpty {
            resultList(shown, unsearched: unsearched)
        } else if unsearched.isEmpty {
            VStack(spacing: 0) {
                message("No books found", "Try fewer words, another source, or enter the book yourself.")
            }
            // Over the message, so a note doesn't move it.
            .overlay(alignment: .bottom) { notes(shown.failed, unsearched: unsearched).padding(.bottom, 12) }
        } else {
            notes(shown.failed, unsearched: unsearched)
        }
    }

    private func message(_ title: LocalizedStringKey, _ text: LocalizedStringKey) -> some View {
        #if os(macOS)
        VStack(spacing: 8) {
            Text(title).font(.system(size: 14, weight: .semibold))
            Text(text)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        #else
        ContentUnavailableView(title, systemImage: "magnifyingglass", description: Text(text))
        #endif
    }

    private func searching(_ asked: [LookupSource]) -> some View {
        let names = asked.map(\.displayName).formatted(.list(type: .and).locale(locale))
        return VStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text("Searching…").font(.system(size: 14, weight: .semibold))
            Text("Asking \(names).")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("Stop") {
                search.stop()
                focus = .query
            }
        }
        .padding(.horizontal, 32)
    }

    /// What the list is missing: sources that failed, or were checked after the search.
    private func notes(_ failed: [LookupSource], unsearched: [LookupSource]) -> some View {
        VStack(spacing: 2) {
            ForEach(failed, id: \.self) { source in
                Text("\(source.displayName) couldn’t be reached.")
            }
            ForEach(unsearched, id: \.self) { source in
                Text("Search again to include \(source.displayName).")
            }
        }
        .font(.system(size: 12))
        .foregroundStyle(.secondary)
    }

    // MARK: Results

    private func resultList(_ results: BookSearchResults, unsearched: [LookupSource]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            #if os(macOS)
            HStack {
                Text("\(results.records.count) editions")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                Spacer()
                Picker("Sort", selection: $order) {
                    Text("By source").tag(BookSearchOrder.source)
                    Text("Newest first").tag(BookSearchOrder.newest)
                }
                .pickerStyle(.menu)
                .fixedSize()
                .font(.system(size: 12))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            List(selection: $selection) {
                entries(results) { record in
                    row(record, isSelected: selection == record.id).tag(record.id)
                }
            }
            .focused($focus, equals: .results)
            .contextMenu(forSelectionType: LookupRecord.ID.self) { _ in
            } primaryAction: { ids in
                if let record = results.records.first(where: { ids.contains($0.id) }) { pick(record) }
            }
            .accessibilityLabel("Results")
            #else
            List {
                entries(results) { record in
                    Button { pick(record) } label: { row(record, isSelected: false) }
                        .buttonStyle(.plain)
                }
            }
            .listStyle(.plain)
            .scrollDismissesKeyboard(.immediately)
            #endif
            // Below the list: a note takes from its end and moves no row.
            if !results.failed.isEmpty || !unsearched.isEmpty {
                Divider()
                notes(results.failed, unsearched: unsearched)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
        }
    }

    /// By source: a section each, in the user's order. Newest first: one list.
    @ViewBuilder
    private func entries(
        _ results: BookSearchResults, @ViewBuilder row: @escaping (LookupRecord) -> some View
    ) -> some View {
        switch order {
        case .source:
            ForEach(results.groups) { group in
                Section {
                    ForEach(group.records) { record in row(record) }
                } header: {
                    sourceHeader(group.source)
                }
            }
        case .newest:
            #if os(iOS)
            // Google's mark, which the sections show otherwise.
            if showsGoogle { PoweredByGoogleMark() }
            #endif
            ForEach(results.records) { record in row(record) }
        }
    }

    private func sourceHeader(_ source: LookupSource) -> some View {
        HStack {
            Text(verbatim: source.displayName)
            #if os(iOS)
            if source == .googleBooks {
                Spacer()
                PoweredByGoogleMark()
            }
            #endif
        }
    }

    private func row(_ record: LookupRecord, isSelected: Bool) -> some View {
        let formatting = BookFormatting(locale: locale)
        let secondary: AnyShapeStyle = isSelected ? AnyShapeStyle(.white.opacity(0.9)) : AnyShapeStyle(.secondary)
        let authors = record.authors.map(\.name).formatted(.list(type: .and).locale(locale))
        let lines = [authors, formatting.searchPublication(record), formatting.searchLanguages(record)]
        return HStack(alignment: .top, spacing: 12) {
            RecordCover(record: record, data: search.thumbnails[record.id])
            VStack(alignment: .leading, spacing: 2) {
                Text(record.title)
                    .font(Theme.serif(14))
                    .lineLimit(2)
                ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                    if !line.isEmpty {
                        Text(line).font(.system(size: 12)).foregroundStyle(secondary).lineLimit(2)
                    }
                }
                #if os(iOS)
                if let page = record.webPage { googleLink(page, isSelected: false) }
                #endif
            }
            Spacer(minLength: 0)
            // Google asks for a prominent link to the book's page on every result.
            if let page = record.webPage {
                #if os(macOS)
                googleLink(page, isSelected: isSelected)
                #endif
            } else if order == .newest {
                // Without sections the row names its source.
                Text(verbatim: record.source.displayName)
                    .font(.system(size: 11))
                    .foregroundStyle(secondary)
                    .multilineTextAlignment(.trailing)
                    // Wide enough for "Nationalbibliothek" on one line.
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: 110, alignment: .trailing)
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .task(id: record.id) { await search.loadThumbnail(for: record) }
    }

    private func googleLink(_ page: URL, isSelected: Bool) -> some View {
        Link(destination: page) { Text(verbatim: "Google Books").underline() }
            .font(.system(size: 11))
            .foregroundStyle(isSelected ? AnyShapeStyle(.white) : AnyShapeStyle(linkColor))
            .buttonStyle(.borderless)
    }

    /// The deep green accent is unreadable on a dark list.
    private var linkColor: Color { colorScheme == .dark ? .primary : Theme.accent }

    // MARK: Add Book over the search

    private func pick(_ record: LookupRecord) {
        guard let lookup = search.lookup else { return }
        selection = record.id
        editor = EditorRequest(picked: PickedEdition(record: record, lookup: lookup))
    }

    /// Only a valid ISBN is worth carrying over; words say nothing about which field they are.
    private func enterManually() {
        search.stop()
        var isbn: String?
        if case .isbn(let value, _)? = query { isbn = value.hyphenated }
        editor = EditorRequest(isbn: isbn)
    }

    private func editorSheet(_ request: EditorRequest) -> some View {
        BookEditorSheet(
            model: model, editing: nil, books: books, collections: collections,
            onAdded: { id in outcome = .added(id) }, onShowBook: { id in outcome = .showBook(id) },
            initialAuthor: initialAuthor, picked: request.picked, initialISBN: request.isbn
        )
        .environment(\.library, library)
    }

    /// Add Book closed: a saved book or Show Book ends the search, Cancel returns to it.
    private func editorClosed() {
        let result = outcome
        outcome = .cancelled
        switch result {
        case .added(let id):
            dismiss()
            onAdded(id)
        case .showBook(let id):
            dismiss()
            onShowBook(id)
        case .cancelled:
            break
        }
    }
}
