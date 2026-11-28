import SwiftUI
import BuchhalterCore

/// Complete Books in the sidebar: the line with its progress bar while a run
/// goes on, its result until Done, and a click opens the popover with the
/// details. Only the Mac has a runner, so iOS never shows it.
struct SidebarCompletionLine: View {
    @Environment(\.completionRunner) private var runner
    @Environment(\.locale) private var locale
    var model: WindowModel
    @State private var showsDetails = false

    var body: some View {
        if let runner, let run = runner.run {
            let messages = CompletionMessages(locale: locale)
            Button {
                showsDetails = true
            } label: {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 6) {
                        symbol(run, runner: runner)
                        Text(verbatim: messages.sidebarLine(run, notice: runner.notice))
                            .font(.system(size: 11))
                            .foregroundStyle(run.isFinished ? .secondary : .primary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                    }
                    if !run.isFinished {
                        ProgressView(value: Double(run.next), total: Double(max(run.total, 1)))
                            .progressViewStyle(.linear)
                            .controlSize(.small)
                            .tint(run.paused ? .secondary : Theme.accent)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(Text("Shows the progress of Complete Books"))
            .popover(isPresented: $showsDetails, arrowEdge: .trailing) {
                CompletionPopover(runner: runner, model: model, close: { showsDetails = false })
            }
        }
    }

    @ViewBuilder
    private func symbol(_ run: CompletionRun, runner: CompletionRunner) -> some View {
        if run.isFinished {
            Image(systemName: run.stopped ? "stop.circle" : "checkmark.circle")
                .font(.system(size: 11))
                .foregroundStyle(Theme.accent)
                .accessibilityHidden(true)
        } else if run.paused {
            Image(systemName: "pause.circle")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
        } else {
            ProgressView().controlSize(.mini)
        }
    }
}

/// The details of a run: progress, waits, the counts, and at the end the books
/// that need an edition choice or were not found.
struct CompletionPopover: View {
    @Environment(\.locale) private var locale
    var runner: CompletionRunner
    var model: WindowModel
    var close: () -> Void

    var body: some View {
        if let run = runner.run {
            let messages = CompletionMessages(locale: locale)
            VStack(alignment: .leading, spacing: 10) {
                Text(verbatim: messages.title(run)).font(.system(size: 13, weight: .semibold))
                if run.isFinished {
                    Text(verbatim: messages.ended(run)).font(.system(size: 12)).foregroundStyle(.secondary)
                } else {
                    ProgressView(value: Double(run.next), total: Double(max(run.total, 1)))
                        .tint(run.paused ? .secondary : Theme.accent)
                    Text(verbatim: messages.progress(run, current: runner.currentTitle))
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                    if let notice = runner.notice {
                        // Counts the wait down.
                        TimelineView(.periodic(from: .now, by: 1)) { context in
                            Text(verbatim: messages.notice(notice, now: context.date))
                                .font(.system(size: 12))
                                .foregroundStyle(.orange)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    if runner.googleQuotaUsedUp {
                        Text(verbatim: messages.googleQuota)
                            .font(.system(size: 12))
                            .foregroundStyle(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                counts(run)
                if !run.isFinished, !run.paused {
                    Text(verbatim: messages.timeLeft(seconds: runner.secondsLeft))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                if run.isFinished {
                    lists(run)
                }
                buttons(run)
            }
            .padding(16)
            .frame(width: 320, alignment: .leading)
        }
    }

    private func counts(_ run: CompletionRun) -> some View {
        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 10, verticalSpacing: 3) {
            countRow("Filled in", run.filled)
            countRow("Nothing missing", run.nothingMissing)
            countRow("Not found", run.notFound.count)
            countRow("Needs a choice", run.needsChoice.count)
        }
        .font(.system(size: 12))
    }

    private func countRow(_ label: LocalizedStringKey, _ value: Int) -> some View {
        GridRow {
            Text(label).foregroundStyle(.secondary).gridColumnAlignment(.trailing)
            Text(value, format: .number).monospacedDigit()
        }
    }

    @ViewBuilder
    private func lists(_ run: CompletionRun) -> some View {
        if !run.needsChoice.isEmpty || !run.notFound.isEmpty {
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    if !run.needsChoice.isEmpty {
                        Text("Needs a choice").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                        ForEach(run.needsChoice) { item in
                            itemRow(item, detail: item.editions.map { editionsText($0) }, action: "Choose…") {
                                close()
                                model.sheet = .editBookChoosing(item.bookID)
                            }
                        }
                    }
                    if !run.notFound.isEmpty {
                        Text("Not found").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                            .padding(.top, run.needsChoice.isEmpty ? 0 : 6)
                        ForEach(run.notFound) { item in
                            itemRow(item, detail: nil, action: "Edit…") {
                                close()
                                model.sheet = .editBook(item.bookID)
                            }
                        }
                    }
                }
            }
            .frame(maxHeight: 260)
        }
    }

    private func editionsText(_ count: Int) -> String {
        String(localized: "\(count) editions", locale: locale)
    }

    private func itemRow(_ item: CompletionItem, detail: String?, action: LocalizedStringKey, perform: @escaping () -> Void) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: item.title).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                if let detail { Text(verbatim: detail).font(.system(size: 11)).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 0)
            Button(action, action: perform).controlSize(.small)
        }
        .padding(.vertical, 3)
    }

    @ViewBuilder
    private func buttons(_ run: CompletionRun) -> some View {
        HStack {
            Spacer()
            if run.isFinished {
                Button("Done") {
                    close()
                    runner.done()
                }
                .keyboardShortcut(.defaultAction)
            } else {
                if run.paused {
                    Button("Resume") { runner.resume() }.buttonStyle(.borderedProminent)
                } else {
                    Button("Pause") { runner.pause() }
                }
                Button("Stop") { runner.stop() }
            }
        }
        .controlSize(.small)
    }
}

/// "Complete Books…" in a Library row's or collection's context menu. Off
/// while a run exists, with the reason as its tooltip.
struct CompleteBooksMenuItem: View {
    @Environment(\.completionRunner) private var runner
    var model: WindowModel
    var target: CompletionTarget

    var body: some View {
        if let runner {
            Button("Complete Books…") { model.sheet = .completeBooks(target) }
                .disabled(runner.run != nil)
                .help(runner.run != nil ? Text("Books are already being completed.") : Text(verbatim: ""))
        }
    }
}
