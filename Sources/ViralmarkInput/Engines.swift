import Foundation
import ViralmarkCore

/// The prediction engines for both languages, the settings, and saving what was learned. One
/// instance is shared by every text field.
final class Engines {
    static let shared = Engines()

    private(set) var settings = ViralmarkSettings.load()
    private var predictors: [Language: Predictor] = [:]
    private var pendingSave: [Language: DispatchWorkItem] = [:]
    private var stats = UsageStats.load()
    private var pendingStatsSave: DispatchWorkItem?

    private var dataFolder: URL {
        (Bundle.main.resourceURL ?? URL(fileURLWithPath: ".")).appendingPathComponent("Data", isDirectory: true)
    }

    func predictor(for language: Language) -> Predictor {
        if let p = predictors[language] { return p }
        let folder = dataFolder.appendingPathComponent(language.rawValue, isDirectory: true)
        let words: WordTrie
        do {
            words = try WordData.loadWords(from: folder.appendingPathComponent("words.tsv"), language: language)
        } catch {
            NSLog("Viralmark: could not read the \(language.rawValue) word list: \(error)")
            words = WordTrie(lowercasesKeys: language == .english)
        }
        let pairs = try? WordData.loadPairs(from: folder.appendingPathComponent("pairs.tsv"), language: language)
        // Two-word context ("I want" -> to): the same format, with "first second" as the key.
        let triples = try? WordData.loadPairs(from: folder.appendingPathComponent("triples.tsv"), language: language)
        let personal = PersonalWords.load(from: ViralmarkPaths.personalWords(language),
                                          lowercasesKeys: language == .english)
        let p = Predictor(language: language, words: words, pairs: pairs, triples: triples, personal: personal)
        apply(settings, to: p)
        predictors[language] = p
        return p
    }

    private func apply(_ settings: ViralmarkSettings, to predictor: Predictor) {
        predictor.autocorrectEnabled = settings.autocorrect(for: predictor.language)
        predictor.learningEnabled = settings.learnWords
    }

    /// Saves learned words a few seconds after the last change, so typing never waits for the disk.
    func didLearn(_ language: Language) {
        pendingSave[language]?.cancel()
        let item = DispatchWorkItem { [weak self] in self?.save(language) }
        pendingSave[language] = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 5, execute: item)
    }

    func saveAll() {
        for language in Language.allCases where predictors[language] != nil {
            pendingSave[language]?.cancel()
            save(language)
        }
        if pendingStatsSave != nil { saveStats() }
    }

    /// Adds to today's usage counts (saved a few seconds later, with nothing but numbers).
    func count(_ change: (inout DayStats) -> Void) {
        if pendingStatsSave == nil {
            // Pick up a reset done in the app since the last save.
            stats = UsageStats.load()
        }
        stats.update(change)
        pendingStatsSave?.cancel()
        let item = DispatchWorkItem { [weak self] in self?.saveStats() }
        pendingStatsSave = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 5, execute: item)
    }

    private func saveStats() {
        pendingStatsSave = nil
        do {
            try stats.save()
        } catch {
            NSLog("Viralmark: could not save usage counts: \(error)")
        }
    }

    private func save(_ language: Language) {
        pendingSave[language] = nil
        guard let p = predictors[language] else { return }
        do {
            try p.personal.save(to: ViralmarkPaths.personalWords(language))
        } catch {
            NSLog("Viralmark: could not save learned words: \(error)")
        }
    }

    /// The Viralmark app posts this after changing settings or clearing learned words.
    func startWatchingSettings() {
        DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name(ViralmarkSettings.changedNotification), object: nil, queue: .main
        ) { [weak self] _ in
            self?.reload()
        }
    }

    private func reload() {
        // Drop unsaved learning: the app may have just cleared the learned words on disk.
        for item in pendingSave.values { item.cancel() }
        pendingSave = [:]
        settings = ViralmarkSettings.load()
        predictors = [:]
        // The app may have reset the counts.
        pendingStatsSave?.cancel()
        pendingStatsSave = nil
        stats = UsageStats.load()
    }
}
