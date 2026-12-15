import AppKit
import Foundation
import Observation
import ViralmarkCore

enum AppSection: String, CaseIterable, Hashable {
    case setup, dashboard, settings, tryIt, about

    var title: String {
        switch self {
        case .setup: return "Set Up"
        case .dashboard: return "Dashboard"
        case .settings: return "Settings"
        case .tryIt: return "Try It"
        case .about: return "About"
        }
    }

    var symbol: String {
        switch self {
        case .setup: return "keyboard"
        case .dashboard: return "chart.bar.xaxis"
        case .settings: return "slider.horizontal.3"
        case .tryIt: return "character.cursor.ibeam"
        case .about: return "info.circle"
        }
    }
}

@MainActor
@Observable
final class AppModel {
    static let shared = AppModel()

    struct Notice: Equatable {
        let text: String
        let isError: Bool
    }

    var section: AppSection = .setup
    var notice: Notice?
    private(set) var status = Installer.Status()
    private(set) var learnedCounts: [Language: Int] = [:]

    var settings = ViralmarkSettings.load() {
        didSet {
            guard settings != oldValue else { return }
            do {
                try settings.save()
                Self.tellInputMethod()
            } catch {
                notice = Notice(text: "Could not save settings: \(error.localizedDescription)", isError: true)
            }
        }
    }

    private init() {
        refresh()
        // Languages can be added or removed in System Settings while Viralmark is open.
        NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification,
                                               object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { AppModel.shared.refresh() }
        }
    }

    func refresh() {
        status = Installer.status()
        settings = ViralmarkSettings.load()
        for language in Language.allCases {
            let model = PersonalWords.load(from: ViralmarkPaths.personalWords(language),
                                           lowercasesKeys: language == .english)
            learnedCounts[language] = model.words.count
        }
    }

    func install() {
        do {
            try Installer.install()
            let wasUpdate = status.isInstalled
            refresh()
            notice = Notice(text: wasUpdate
                ? "Viralmark is updated."
                : "Viralmark is installed. Pick “Viralmark English” or “Viralmark தமிழ்” from the keyboard menu in the menu bar.",
                isError: false)
        } catch {
            refresh()
            notice = Notice(text: error.localizedDescription, isError: true)
        }
    }

    func remove() {
        do {
            try Installer.remove()
            refresh()
            notice = Notice(text: "Viralmark is removed. Your settings and learned words are kept in case you install it again.", isError: false)
        } catch {
            notice = Notice(text: "Could not remove Viralmark: \(error.localizedDescription)", isError: true)
        }
    }

    func setEnabled(_ language: Language, _ on: Bool) {
        Installer.setEnabled(language, on)
        refresh()
        if on, !status.enabled.contains(language) {
            notice = Notice(text: "macOS didn't add \(Self.name(language)) to the keyboard menu. In Keyboard settings, "
                            + "press Edit next to Input Sources, then + and add \(Self.name(language)).", isError: true)
        }
    }

    /// Switches the keyboard to one of Viralmark's languages, adding it to the keyboard menu first
    /// if needed.
    func switchTo(_ language: Language) {
        refresh()
        if !status.enabled.contains(language) { setEnabled(language, true) }
        Installer.select(language)
    }

    static func name(_ language: Language) -> String {
        language == .english ? "Viralmark English" : "Viralmark தமிழ்"
    }

    /// Forgets everything learned for one language.
    func clearLearned(_ language: Language) {
        do {
            let url = ViralmarkPaths.personalWords(language)
            if FileManager.default.fileExists(atPath: url.path) {
                try FileManager.default.removeItem(at: url)
            }
            Self.tellInputMethod()
            refresh()
            notice = Notice(text: "Forgot the \(language == .english ? "English" : "Tamil") words Viralmark learned.", isError: false)
        } catch {
            notice = Notice(text: "Could not clear learned words: \(error.localizedDescription)", isError: true)
        }
    }

    static func tellInputMethod() {
        DistributedNotificationCenter.default().postNotificationName(
            Notification.Name(ViralmarkSettings.changedNotification), object: nil, userInfo: nil, deliverImmediately: true)
    }
}
