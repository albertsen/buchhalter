import SwiftUI
import BuchhalterCore

/// Complete Books' start sheet: what to look up, and whether a book's values
/// are kept or replaced. Start hands the run to the app's runner and closes;
/// the sidebar line takes over.
struct CompleteBooksSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @Environment(\.completionRunner) private var runner
    @Environment(BookSources.self) private var sources
    var target: CompletionTarget
    var model: WindowModel

    @State private var options = CompletionOptions()
    @State private var books: (name: String, ids: [UUID])?

    private var messages: CompletionMessages { CompletionMessages(locale: locale) }
    private var activeSources: [LookupSource] { sources.lookup.sources }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Complete Books").font(.system(size: 17, weight: .semibold))
                if let books {
                    Text(verbatim: messages.listLine(name: books.name, count: books.ids.count))
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 20)
            .padding(.bottom, 12)

            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Look up").font(.system(size: 12, weight: .semibold))
                    Toggle(isOn: $options.bookData) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Book data")
                            Text("Title, subtitle, authors, year, pages, languages, publisher, ISBN")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                    }
                    Toggle("Covers", isOn: $options.covers)
                    Toggle("Synopses", isOn: $options.synopses)
                }
                .checkboxToggleStyle()

                VStack(alignment: .leading, spacing: 6) {
                    Text("Values a book already has").font(.system(size: 12, weight: .semibold))
                    Picker("Values a book already has", selection: $options.replace) {
                        Text("Keep them, fill only empty fields").tag(false)
                        Text("Replace them with the source’s values").tag(true)
                    }
                    #if os(macOS)
                    .pickerStyle(.radioGroup)
                    #else
                    .pickerStyle(.inline)
                    #endif
                    .labelsHidden()
                    Text("Status, dates, rating, notes and collections are never changed.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 16)

            Divider()
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Start") { start() }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .disabled(!canStart)
                    .help(activeSources.isEmpty ? Text("Turn on a source in Settings") : Text(verbatim: ""))
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
        }
        .sheetWidth(500)
        .onAppear { books = runner?.books(for: target) }
    }

    private var canStart: Bool {
        guard let books, runner?.run == nil else { return false }
        return !books.ids.isEmpty && !options.isEmpty && !activeSources.isEmpty
    }

    private func start() {
        guard let runner else { return }
        model.attempt { try runner.start(target, options: options) }
        dismiss()
    }
}
