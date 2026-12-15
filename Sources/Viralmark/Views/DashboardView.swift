import AppKit
import Charts
import Combine
import SwiftUI
import ViralmarkCore

/// How Viralmark has been used: words typed, suggestions taken, autocorrects, letters saved, and
/// what it has learned. Everything here is read from this Mac only.
struct DashboardView: View {
    @State private var stats = UsageStats()
    @State private var range: Period = .week
    @State private var topWords: [Language: [WordCount]] = [:]
    @State private var choices: [Choice] = []
    @State private var confirmingReset = false

    enum Period: Int, CaseIterable, Identifiable {
        case week = 7, month = 30, quarter = 90
        var id: Int { rawValue }
        var title: String {
            switch self {
            case .week: return "7 days"
            case .month: return "30 days"
            case .quarter: return "90 days"
            }
        }
    }

    private var total: DayStats { stats.total(lastDays: range.rawValue) }
    private var today: DayStats { stats.total(lastDays: 1) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .top) {
                    PageHeader(title: "Dashboard",
                               subtitle: "How Viralmark helps you type. Only counts are kept, on this Mac; never what you type.")
                    Spacer()
                    Picker("Period", selection: $range) {
                        ForEach(Period.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 240)
                }

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 12) {
                    Tile(title: "Words typed", value: total.words.formatted(),
                         detail: "\(today.words.formatted()) today")
                    Tile(title: "Letters saved", value: total.lettersSaved.formatted(),
                         detail: savedShare)
                    Tile(title: "Suggestions used", value: (total.picked + total.predictionsUsed).formatted(),
                         detail: "\(total.predictionsUsed.formatted()) next-word")
                    Tile(title: "Autocorrects", value: total.autocorrections.formatted(),
                         detail: keptShare)
                }

                Card {
                    Text("Words per day").font(.headline)
                    let days = stats.lastDays(range.rawValue).map { Day(date: $0.date, stats: $0.stats) }
                    if days.allSatisfy({ $0.stats.words == 0 }) {
                        Text("Nothing yet. Pick Viralmark English or Viralmark தமிழ் from the keyboard menu and start typing.")
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, minHeight: 120)
                    } else {
                        Chart {
                            ForEach(days, id: \.date) { day in
                                BarMark(x: .value("Day", day.date, unit: .day),
                                        y: .value("Words", day.stats.englishWords))
                                    .foregroundStyle(by: .value("Language", "English"))
                                BarMark(x: .value("Day", day.date, unit: .day),
                                        y: .value("Words", day.stats.tamilWords))
                                    .foregroundStyle(by: .value("Language", "Tamil"))
                            }
                        }
                        .chartForegroundStyleScale(["English": Color.accentColor, "Tamil": Color.orange])
                        .frame(height: 180)
                    }
                }

                HStack(alignment: .top, spacing: 12) {
                    Card {
                        Text("Your most used words").font(.headline)
                        wordList(.english, title: "English")
                        wordList(.tamil, title: "Tamil")
                    }
                    Card {
                        Text("Your choices").font(.headline)
                        Text("When you pick a suggestion, Viralmark offers it first the next time you type the same letters.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        if choices.isEmpty {
                            Text("None yet.").foregroundStyle(.secondary)
                        } else {
                            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 4) {
                                ForEach(choices.prefix(8), id: \.typed) { c in
                                    GridRow {
                                        Text(c.typed).font(.body.monospaced()).foregroundStyle(.secondary)
                                        Image(systemName: "arrow.right").foregroundStyle(.tertiary)
                                        Text(c.word)
                                    }
                                }
                            }
                        }
                    }
                }

                HStack {
                    Text("All time: \(stats.allTime.words.formatted()) words, \(stats.allTime.lettersSaved.formatted()) letters saved.")
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Reset Statistics…") { confirmingReset = true }
                }
            }
            .padding(28)
        }
        .onAppear(perform: load)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in load() }
        .onReceive(Timer.publish(every: 10, on: .main, in: .common).autoconnect()) { _ in load() }
        .confirmationDialog("Reset the statistics?", isPresented: $confirmingReset) {
            Button("Reset Statistics", role: .destructive, action: reset)
        } message: {
            Text("The counts start again from zero. Learned words and your choices are kept.")
        }
    }

    private var savedShare: String {
        let all = total.lettersTyped + total.lettersSaved
        guard all > 0 else { return "of the letters in your words" }
        return "\(Int((Double(total.lettersSaved) / Double(all) * 100).rounded()))% of the letters in your words"
    }

    private var keptShare: String {
        guard total.autocorrections > 0 else { return "none undone" }
        let kept = max(0, total.autocorrections - total.undone)
        return "\(Int((Double(kept) / Double(total.autocorrections) * 100).rounded()))% kept"
    }

    @ViewBuilder
    private func wordList(_ language: Language, title: String) -> some View {
        let list = topWords[language] ?? []
        Text(title).font(.subheadline.weight(.semibold)).padding(.top, 4)
        if list.isEmpty {
            Text("None yet.").foregroundStyle(.secondary)
        } else {
            Text(list.prefix(10).map { "\($0.word) (\($0.count))" }.joined(separator: ", "))
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        }
    }

    private func load() {
        stats = UsageStats.load()
        var words: [Language: [WordCount]] = [:]
        var picks: [Choice] = []
        for language in Language.allCases {
            let personal = PersonalWords.load(from: ViralmarkPaths.personalWords(language),
                                              lowercasesKeys: language == .english)
            words[language] = personal.words
                .sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
                .prefix(10)
                .map { WordCount(word: $0.key, count: $0.value) }
            for (typed, options) in personal.choices {
                // Only the letters that are usually changed into something else are interesting.
                guard let best = personal.choice(for: typed), best.lowercased() != typed.lowercased() else { continue }
                let count = options[best] ?? 0
                if count >= 2 { picks.append(Choice(typed: typed, word: best, count: count)) }
            }
        }
        topWords = words
        choices = picks.sorted { $0.count != $1.count ? $0.count > $1.count : $0.typed < $1.typed }
    }

    private func reset() {
        do {
            try UsageStats().save()
            AppModel.tellInputMethod()
            load()
        } catch {
            AppModel.shared.notice = AppModel.Notice(text: "Could not reset the statistics: \(error.localizedDescription)",
                                                     isError: true)
        }
    }
}

private struct Day {
    let date: Date
    let stats: DayStats
}

private struct WordCount {
    let word: String
    let count: UInt32
}

private struct Choice {
    let typed: String
    let word: String
    let count: UInt32
}

/// A number with a title and a line under it.
private struct Tile: View {
    let title: String
    let value: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.callout).foregroundStyle(.secondary)
            Text(value).font(.system(size: 28, weight: .semibold, design: .rounded))
            Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(2)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.primary.opacity(0.08)))
    }
}
