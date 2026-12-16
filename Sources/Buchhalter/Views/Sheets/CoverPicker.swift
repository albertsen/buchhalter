import SwiftUI
import UniformTypeIdentifiers
#if os(macOS)
import AppKit
#else
import UIKit
#endif
import BuchhalterCore

/// The editor's Find Cover: the cover alone, without Complete. The sheet holds
/// it, so a search goes on while another tab is open. It only fills the draft;
/// Save keeps the cover.
@Observable
final class CoverSearch {
    enum Failure: Equatable {
        case noCover(suggestsGoogleBooks: Bool)
        case noSourceReached
    }

    private(set) var isRunning = false
    private(set) var failure: Failure?
    @ObservationIgnored private var task: Task<Void, Never>?

    func start(
        _ queries: [LookupQuery], language: String?, lookup: BookLookup, suggestsGoogleBooks: Bool,
        found: @escaping (Data) -> Void
    ) {
        stop()
        guard !queries.isEmpty else { return }
        isRunning = true
        task = Task {
            do {
                let data = try await lookup.findCover(queries, preferredLanguage: language)
                guard !Task.isCancelled else { return }
                if let data { found(data) } else { failure = .noCover(suggestsGoogleBooks: suggestsGoogleBooks) }
            } catch is LookupError {
                guard !Task.isCancelled else { return }
                failure = .noSourceReached
            } catch {
                // Cancelled: nothing changes.
            }
            isRunning = false
        }
    }

    func stop() {
        task?.cancel()
        task = nil
        isRunning = false
        failure = nil
    }

    /// The message goes away when what it is about changes.
    func clearFailure() {
        failure = nil
    }
}

/// The cover row of the editor: preview, a drop area (drop, paste or
/// Choose File…, Find Cover) and Remove Image on the Mac; on iOS the cover itself
/// opens Choose Photo…, Take Photo…, Find Cover and Remove Image. Find Cover is
/// offered while there is no cover.
struct CoverPicker: View {
    @Environment(\.bookLookup) private var bookLookup
    @Environment(\.locale) private var locale
    @Environment(BookSources.self) private var sources
    @Binding var coverData: Data?
    var title: String
    var author: String
    /// What Find Cover searches with; empty without an ISBN or a title and author.
    var queries: [LookupQuery]
    var language: String?
    var search: CoverSearch
    /// True while the cover is the one Complete filled in: a green outline.
    var highlighted = false
    /// "Use DNB cover", offered when the book has a cover of its own.
    var offer: (label: String, action: () -> Void)?
    @State private var previewID = UUID()
    @State private var isImporting = false
    @State private var isTargeted = false
    @State private var failed = false
    @FocusState private var focused: Bool

    var body: some View {
        let baseline = Self.firstBaseline
        return HStack(alignment: .top, spacing: 14) {
            #if os(iOS)
            PhoneCoverMenu(
                hasCover: coverData != nil, canFind: canFind,
                onImage: { handle($0) }, onFind: { findCover() }, onRemove: { coverData = nil }
            ) {
                framedPreview
            }
            #else
            framedPreview.accessibilityHidden(true)
            #endif
            VStack(alignment: .leading, spacing: 8) {
                #if os(macOS)
                VStack(spacing: 6) {
                    Text("Drop an image here or paste it")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                    HStack {
                        Button("Choose File…") { isImporting = true }
                        if coverData != nil {
                            Button("Remove Image") { coverData = nil }
                        } else {
                            Button("Find Cover") { findCover() }
                                .disabled(!canFind)
                                // The tooltip works on a disabled button.
                                .help(sources.hasActiveSource ? "" : String(localized: "Turn on a source in Settings"))
                        }
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 62)
                .padding(8)
                .background {
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(
                            isTargeted || focused ? Theme.accent : Color.secondary.opacity(0.5),
                            style: StrokeStyle(lineWidth: isTargeted || focused ? 2 : 1, dash: [4, 3])
                        )
                }
                .focusable()
                .focused($focused)
                .onPasteImage { handle($0) }
                .dropDestination(for: DroppedImage.self) { items, _ in
                    guard let data = items.first?.data else { return false }
                    handle(data)
                    return true
                } isTargeted: { isTargeted = $0 }
                #endif
                if let offer {
                    Button(action: offer.action) { Text(verbatim: offer.label) }
                        .linkButtonStyle()
                        .font(.system(size: 11))
                }
                if failed {
                    Text("This image can't be used.")
                        .font(.caption)
                        .foregroundStyle(Theme.error)
                }
                searchFailure
            }
        }
        .fileImporter(isPresented: $isImporting, allowedContentTypes: [.image]) { result in
            guard case .success(let url) = result else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            if let data = try? Data(contentsOf: url) { handle(data) } else { failed = true }
        }
        .onChange(of: queries) { search.clearFailure() }
        .onChange(of: coverData) { search.clearFailure() }
        // The row's label lines up with the top of the cover, which has no text baseline.
        .alignmentGuide(.firstTextBaseline) { _ in baseline }
    }

    private var canFind: Bool { !queries.isEmpty && sources.hasActiveSource && !search.isRunning }

    /// A cover chosen by hand while the search runs wins.
    private func findCover() {
        failed = false
        search.start(
            queries, language: language, lookup: bookLookup, suggestsGoogleBooks: sources.suggestsGoogleBooks
        ) { data in
            if coverData == nil { coverData = data }
        }
    }

    /// Inline, not an alert: the window's alerts can't show over the editor.
    @ViewBuilder
    private var searchFailure: some View {
        switch search.failure {
        case .noCover(let suggestsGoogleBooks):
            Text(verbatim: LookupMessages(locale: locale).noCoverMessage(suggestingGoogleBooks: suggestsGoogleBooks))
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        case .noSourceReached:
            Text("Can't reach any book source")
                .font(.caption)
                .foregroundStyle(Theme.error)
        case nil:
            EmptyView()
        }
    }

    /// The body font's ascender: the baseline of a label whose top is the cover's top.
    private static var firstBaseline: CGFloat {
        #if os(macOS)
        NSFont.preferredFont(forTextStyle: .body).ascender
        #else
        UIFont.preferredFont(forTextStyle: .body).ascender
        #endif
    }

    private var framedPreview: some View {
        preview
            .frame(width: 60, height: 90)
            .clipShape(RoundedRectangle(cornerRadius: 3))
            .overlay {
                if search.isRunning {
                    ZStack {
                        RoundedRectangle(cornerRadius: 3).fill(.black.opacity(0.45))
                        ProgressView().controlSize(.small).tint(.white)
                    }
                    .accessibilityLabel("Finding Cover…")
                }
                // A 2 pt outline with a 2 pt gap, like the design.
                if highlighted {
                    RoundedRectangle(cornerRadius: 5).strokeBorder(Theme.filledBorder, lineWidth: 2).padding(-4)
                }
            }
    }

    @ViewBuilder
    private var preview: some View {
        if let coverData, let image = ThumbnailCache.image(from: coverData, longestSide: 90) {
            Image(decorative: image, scale: 1).resizable().scaledToFill()
        } else {
            GeneratedCoverView(id: previewID, title: title.isEmpty ? " " : title, author: author, size: CGSize(width: 60, height: 90))
        }
    }

    private func handle(_ data: Data) {
        Task {
            do {
                coverData = try await CoverImage.normalize(data)
                failed = false
            } catch {
                failed = true
            }
        }
    }
}
