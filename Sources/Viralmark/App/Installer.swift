import AppKit
import Carbon
import Foundation
import ViralmarkCore

/// Installs the Viralmark input method for the current user and turns it on.
///
/// The input method (ViralmarkInput.app) ships inside Viralmark.app. Installing copies it to
/// ~/Library/Input Methods, registers it with macOS, and adds its English and Tamil modes to the
/// keyboard menu. No administrator password is needed.
enum Installer {
    struct Status: Equatable {
        var isInstalled = false
        var installedVersion: String?
        var bundledVersion: String?
        var enabled: Set<Language> = []

        var needsUpdate: Bool {
            isInstalled && installedVersion != nil && bundledVersion != nil && installedVersion != bundledVersion
        }
    }

    enum Failure: LocalizedError {
        case missingBundle
        case notRegistered

        var errorDescription: String? {
            switch self {
            case .missingBundle:
                return "The input method is missing from this copy of Viralmark. Download Viralmark again."
            case .notRegistered:
                return "macOS did not pick up the input method yet. Log out and back in, then open Viralmark again."
            }
        }
    }

    static var bundledInputMethod: URL? {
        let url = Bundle.main.resourceURL?.appendingPathComponent(ViralmarkPaths.inputMethodBundleName)
        return url.flatMap { FileManager.default.fileExists(atPath: $0.path) ? $0 : nil }
    }

    /// Read from Info.plist each time: Bundle(url:) keeps the first copy it read, so after an
    /// update it would still report the old version.
    static func version(of bundle: URL) -> String? {
        let plist = bundle.appendingPathComponent("Contents/Info.plist")
        return NSDictionary(contentsOf: plist)?["CFBundleShortVersionString"] as? String
    }

    static func status() -> Status {
        var s = Status()
        let installed = ViralmarkPaths.installedInputMethod
        s.isInstalled = FileManager.default.fileExists(atPath: installed.path)
        s.installedVersion = s.isInstalled ? version(of: installed) : nil
        s.bundledVersion = bundledInputMethod.flatMap(version(of:))
        // macOS 26 can report a mode as on after TISEnableInputSource when it never reached the
        // keyboard menu. The keyboard menu's own list is the truth, so read that when it exists.
        let menu = enabledModeIDs()
        for language in Language.allCases {
            if let menu {
                if menu.contains(ViralmarkPaths.modeID(language)) { s.enabled.insert(language) }
            } else if let source = source(for: language), isEnabled(source) {
                s.enabled.insert(language)
            }
        }
        return s
    }

    /// Copies the input method into place (replacing an older one), registers it and turns on
    /// both modes.
    static func install() throws {
        guard let bundled = bundledInputMethod else { throw Failure.missingBundle }
        let fm = FileManager.default
        try fm.createDirectory(at: ViralmarkPaths.inputMethods, withIntermediateDirectories: true)
        let target = ViralmarkPaths.installedInputMethod
        // Which languages are in the keyboard menu now, to keep them there after an update.
        let menu = enabledModeIDs() ?? []
        let wasEnabled = Set(Language.allCases.filter { menu.contains(ViralmarkPaths.modeID($0)) })
        stopRunningInputMethod()

        // Copy next to the old one, then swap the two in one step. If the old one were deleted
        // first, macOS would notice it gone and take Viralmark out of the keyboard menu, and the
        // languages would have to be added again after every update.
        let staging = ViralmarkPaths.support.appendingPathComponent("Updating", isDirectory: true)
        try? fm.removeItem(at: staging)
        try fm.createDirectory(at: staging, withIntermediateDirectories: true)
        let staged = staging.appendingPathComponent(ViralmarkPaths.inputMethodBundleName)
        try fm.copyItem(at: bundled, to: staged)
        // The copy inherits the download's quarantine flag from this app. The user already chose
        // to open Viralmark, so the input method inside it is cleared too.
        removeQuarantine(staged)
        if fm.fileExists(atPath: target.path) {
            _ = try fm.replaceItemAt(target, withItemAt: staged, backupItemName: nil, options: [])
        } else {
            try fm.moveItem(at: staged, to: target)
        }
        try? fm.removeItem(at: staging)

        let status = TISRegisterInputSource(target as CFURL)
        if status != noErr { NSLog("Viralmark: TISRegisterInputSource returned \(status)") }
        var found = false
        for language in Language.allCases {
            guard let source = source(for: language) else { continue }
            found = true
            // A first install turns both languages on; an update keeps the user's choice.
            if wasEnabled.isEmpty || wasEnabled.contains(language) {
                TISEnableInputSource(source)
            }
        }
        if !found { throw Failure.notRegistered }
    }

    /// Turns the modes off, quits the input method and moves it to the Trash. Learned words and
    /// settings stay, in case the user installs again.
    static func remove() throws {
        for language in Language.allCases {
            if let source = source(for: language) { TISDisableInputSource(source) }
        }
        stopRunningInputMethod()
        let target = ViralmarkPaths.installedInputMethod
        if FileManager.default.fileExists(atPath: target.path) {
            try FileManager.default.trashItem(at: target, resultingItemURL: nil)
        }
    }

    static func setEnabled(_ language: Language, _ on: Bool) {
        guard let source = source(for: language) else { return }
        if on { TISEnableInputSource(source) } else { TISDisableInputSource(source) }
    }

    /// The input sources in the keyboard menu: what TIS lists when asked for enabled sources only.
    /// (The kTISPropertyInputSourceIsEnabled property of a source can disagree with the menu on
    /// macOS 26, and the com.apple.HIToolbox preferences file is not kept up to date, so neither
    /// is used.)
    static func enabledModeIDs() -> Set<String>? {
        guard let list = TISCreateInputSourceList(nil, false)?.takeRetainedValue() as? [TISInputSource] else {
            return nil
        }
        var ids = Set<String>()
        for source in list {
            guard let raw = TISGetInputSourceProperty(source, kTISPropertyInputSourceID) else { continue }
            ids.insert(Unmanaged<CFString>.fromOpaque(raw).takeUnretainedValue() as String)
        }
        return ids
    }

    static func select(_ language: Language) {
        guard let source = source(for: language) else { return }
        TISSelectInputSource(source)
    }

    /// Opens System Settings → Keyboard, where input sources are managed.
    static func openKeyboardSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: Helpers

    private static func source(for language: Language) -> TISInputSource? {
        let filter = [kTISPropertyInputSourceID as String: ViralmarkPaths.modeID(language)] as CFDictionary
        guard let list = TISCreateInputSourceList(filter, true)?.takeRetainedValue() as? [TISInputSource] else {
            return nil
        }
        return list.first
    }

    private static func isEnabled(_ source: TISInputSource) -> Bool {
        guard let raw = TISGetInputSourceProperty(source, kTISPropertyInputSourceIsEnabled) else { return false }
        let value = Unmanaged<CFBoolean>.fromOpaque(raw).takeUnretainedValue()
        return CFBooleanGetValue(value)
    }

    private static func stopRunningInputMethod() {
        for app in NSRunningApplication.runningApplications(withBundleIdentifier: ViralmarkPaths.inputMethodBundleID) {
            app.terminate()
            // Give it a moment to save learned words, then insist.
            let deadline = Date().addingTimeInterval(2)
            while !app.isTerminated && Date() < deadline { RunLoop.current.run(until: Date().addingTimeInterval(0.1)) }
            if !app.isTerminated { app.forceTerminate() }
        }
    }

    private static func removeQuarantine(_ url: URL) {
        let fm = FileManager.default
        var paths = [url.path]
        if let e = fm.enumerator(atPath: url.path) {
            while let item = e.nextObject() as? String { paths.append(url.appendingPathComponent(item).path) }
        }
        for path in paths { removexattr(path, "com.apple.quarantine", XATTR_NOFOLLOW) }
    }
}
