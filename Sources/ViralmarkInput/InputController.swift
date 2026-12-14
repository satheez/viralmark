import Carbon
import Cocoa
import InputMethodKit
import ViralmarkCore

/// Handles typing in one text field.
///
/// While you type a word, the letters are held as "marked text" (underlined, the way Chinese and
/// Japanese input works) and suggestions are shown. Space, punctuation or Return finish the word:
/// the best suggestion is typed (autocorrect), and the next word is suggested. Backspace right
/// after an autocorrect puts back what you typed.
///
/// Keys:
///   Space        type the highlighted suggestion and a space
///   Tab          take the highlighted suggestion (or the grey inline word)
///   Control-1…5  take that suggestion from the bar
///   Esc          hide suggestions and keep exactly what you typed
@objc(ViralmarkInputController)
final class ViralmarkInputController: IMKInputController {
    private var language: Language = .english
    /// The raw keys of the word being typed (roman letters for Tamil).
    private var typed = ""
    /// The previous word, for next-word suggestions. Cleared at the end of a sentence.
    private var previousWord: String?
    private var suggestions: [Suggestion] = []
    private var highlighted = 0
    /// Set by Esc: finish this word exactly as typed.
    private var keepAsTyped = false
    /// The last autocorrect, so Backspace can undo it: (what was typed, what was inserted).
    private var lastCorrection: (typed: String, inserted: String)?
    /// The next-word suggestions are on screen (nothing being typed).
    private var showingPredictions = false

    private var engines: Engines { .shared }
    private var predictor: Predictor { engines.predictor(for: language) }
    private var settings: ViralmarkSettings { engines.settings }

    // MARK: Mode and lifecycle

    override func setValue(_ value: Any!, forTag tag: Int, client sender: Any!) {
        if tag == kTextServiceInputModePropertyTag, let mode = value as? String {
            let newLanguage = ViralmarkPaths.language(forModeID: mode)
            if newLanguage != language {
                commitTyped(sender)
                language = newLanguage
                previousWord = nil
            }
        }
        super.setValue(value, forTag: tag, client: sender)
    }

    override func activateServer(_ sender: Any!) {
        super.activateServer(sender)
        SuggestionPanel.shared.onPick = { [weak self] index in
            guard let self, let client = self.client() else { return }
            self.pick(index, client)
        }
    }

    override func deactivateServer(_ sender: Any!) {
        commitTyped(sender)
        hideSuggestions()
        previousWord = nil
        engines.saveAll()
        super.deactivateServer(sender)
    }

    /// macOS calls this when the user clicks elsewhere or switches apps mid-word.
    override func commitComposition(_ sender: Any!) {
        commitTyped(sender)
        hideSuggestions()
    }

    override func recognizedEvents(_ sender: Any!) -> Int {
        Int(NSEvent.EventTypeMask.keyDown.rawValue)
    }

    // MARK: Keys

    override func handle(_ event: NSEvent!, client sender: Any!) -> Bool {
        guard let event, event.type == .keyDown, let client = sender as? IMKTextInput else { return false }
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)

        // Control-1…5 picks from the bar.
        if flags == .control, let chars = event.charactersIgnoringModifiers, let n = Int(chars),
           (1...5).contains(n), n <= suggestions.count {
            pick(n - 1, client)
            return true
        }
        // Any other shortcut: finish the word and let the app handle the key.
        if flags.contains(.command) || flags.contains(.control) || (flags.contains(.option) && language == .tamil) {
            commitTyped(client)
            hideSuggestions()
            return false
        }

        let undoable = lastCorrection
        lastCorrection = nil

        switch Int(event.keyCode) {
        case kVK_Space:
            guard !typed.isEmpty else {
                hidePredictions()
                return false
            }
            finishWord(client, then: " ")
            return true

        case kVK_Return, kVK_ANSI_KeypadEnter:
            if !typed.isEmpty { finishWord(client, then: nil) }
            hideSuggestions()
            previousWord = nil
            return false // the app adds the new line

        case kVK_Tab:
            if settings.style == .inline, !typed.isEmpty, !keepAsTyped,
               let full = predictor.inlineCompletion(for: typed, after: previousWord) {
                takeWord(full, client)
                return true
            }
            if !typed.isEmpty || showingPredictions, !suggestions.isEmpty {
                pick(highlighted, client)
                return true
            }
            return false

        case kVK_Escape:
            if !typed.isEmpty {
                keepAsTyped = true
                hideSuggestions()
                updateMarkedText(client)
                return true
            }
            if showingPredictions { hidePredictions(); return true }
            return false

        case kVK_Delete:
            if !typed.isEmpty {
                typed.removeLast()
                if typed.isEmpty { keepAsTyped = false }
                updateMarkedText(client)
                refreshSuggestions(client)
                return true
            }
            if let undo = undoable, undoCorrection(undo, client) {
                return true
            }
            hidePredictions()
            previousWord = nil
            return false

        case kVK_LeftArrow, kVK_RightArrow, kVK_UpArrow, kVK_DownArrow, kVK_Home, kVK_End,
             kVK_PageUp, kVK_PageDown, kVK_ForwardDelete:
            commitTyped(client)
            hideSuggestions()
            previousWord = nil
            return false

        default:
            break
        }

        guard let chars = event.characters, chars.count == 1, let ch = chars.first else {
            commitTyped(client)
            hideSuggestions()
            return false
        }

        if isWordCharacter(ch) {
            if typed.isEmpty { keepAsTyped = false }
            hidePredictionsMarkedText(client)
            typed.append(ch)
            updateMarkedText(client)
            refreshSuggestions(client)
            return true
        }

        // Punctuation, digits, symbols: finish the word, then let the app type the character.
        if !typed.isEmpty {
            finishWord(client, then: nil)
        } else {
            hidePredictions()
        }
        if ".!?\n".contains(ch) { previousWord = nil }
        hideSuggestions()
        return false
    }

    private func isWordCharacter(_ ch: Character) -> Bool {
        guard ch.isASCII else { return false }
        if ch.isLetter { return true }
        // An apostrophe inside an English word: don't, I'm.
        return language == .english && ch == "'" && !typed.isEmpty
    }

    // MARK: Finishing words

    /// Types the best word for what was typed, then `suffix` (a space), learns it, and suggests
    /// the next word.
    private func finishWord(_ client: IMKTextInput, then suffix: String?) {
        let word: String
        if keepAsTyped {
            word = language == .english ? typed : predictor.composingText(for: typed)
        } else if settings.style == .bar, !suggestions.isEmpty, highlighted < suggestions.count {
            word = suggestions[highlighted].text
        } else {
            word = predictor.commitText(for: typed, after: previousWord)
        }
        // What the user saw before Space: the letters (English) or the Tamil shown in the text.
        let shown = language == .english ? typed : predictor.composingText(for: typed)
        insert(word + (suffix ?? ""), client)
        if word != shown, !keepAsTyped {
            lastCorrection = (shown, word + (suffix ?? ""))
        }
        learn(word)
        typed = ""
        keepAsTyped = false
        if suffix == " " {
            showPredictions(client)
        } else {
            hideSuggestions()
        }
    }

    /// Takes suggestion `index` (from Tab, Control-number or a click) and adds a space.
    private func pick(_ index: Int, _ client: IMKTextInput) {
        guard index < suggestions.count else { return }
        takeWord(suggestions[index].text, client)
    }

    private func takeWord(_ word: String, _ client: IMKTextInput) {
        hidePredictionsMarkedText(client)
        insert(word + " ", client)
        learn(word)
        typed = ""
        keepAsTyped = false
        showPredictions(client)
    }

    /// Ends the word being typed with what is shown, without autocorrect (used when the user
    /// clicks away, switches apps, presses an arrow key or a shortcut).
    private func commitTyped(_ sender: Any?) {
        guard !typed.isEmpty, let client = sender as? IMKTextInput else {
            typed = ""
            return
        }
        let word = language == .english ? typed : predictor.composingText(for: typed)
        insert(word, client)
        learn(word)
        typed = ""
        keepAsTyped = false
    }

    private func undoCorrection(_ undo: (typed: String, inserted: String), _ client: IMKTextInput) -> Bool {
        let selection = client.selectedRange()
        let length = (undo.inserted as NSString).length
        guard selection.location != NSNotFound, selection.length == 0, selection.location >= length else { return false }
        let range = NSRange(location: selection.location - length, length: length)
        client.insertText(undo.typed, replacementRange: range)
        // Remember the word so it isn't corrected next time.
        predictor.learn(undo.typed, after: nil)
        engines.didLearn(language)
        hideSuggestions()
        return true
    }

    private func learn(_ word: String) {
        let clean = word.trimmingCharacters(in: .whitespaces)
        guard !clean.isEmpty else { return }
        predictor.learn(clean, after: previousWord)
        engines.didLearn(language)
        previousWord = clean
    }

    private func insert(_ text: String, _ client: IMKTextInput) {
        client.insertText(text, replacementRange: NSRange(location: NSNotFound, length: NSNotFound))
    }

    // MARK: Showing the word and suggestions

    private func updateMarkedText(_ client: IMKTextInput) {
        guard !typed.isEmpty else {
            client.setMarkedText("", selectionRange: NSRange(location: 0, length: 0),
                                 replacementRange: NSRange(location: NSNotFound, length: NSNotFound))
            return
        }
        let shown = predictor.composingText(for: typed)
        let text = NSMutableAttributedString(string: shown, attributes: markAttributes(length: (shown as NSString).length))
        if settings.style == .inline, !keepAsTyped,
           let full = predictor.inlineCompletion(for: typed, after: previousWord), full.count > shown.count {
            let rest = String(full.dropFirst(shown.count))
            text.append(NSAttributedString(string: rest, attributes: [.foregroundColor: NSColor.placeholderTextColor]))
        }
        let caret = (shown as NSString).length
        client.setMarkedText(text, selectionRange: NSRange(location: caret, length: 0),
                             replacementRange: NSRange(location: NSNotFound, length: NSNotFound))
    }

    private func markAttributes(length: Int) -> [NSAttributedString.Key: Any] {
        let raw = mark(forStyle: kTSMHiliteSelectedRawText, at: NSRange(location: 0, length: length))
        var attributes: [NSAttributedString.Key: Any] = [:]
        for (key, value) in raw ?? [:] {
            if let k = key as? NSAttributedString.Key { attributes[k] = value }
            else if let k = key as? String { attributes[NSAttributedString.Key(k)] = value }
        }
        return attributes
    }

    private func refreshSuggestions(_ client: IMKTextInput) {
        showingPredictions = false
        guard !typed.isEmpty else { hideSuggestions(); return }
        suggestions = keepAsTyped ? [] : predictor.suggestions(for: typed, after: previousWord, limit: settings.suggestionCount)
        highlighted = 0
        if settings.style == .bar {
            showPanel(client)
        } else {
            // Inline style: the word in the text is the suggestion; the bar stays hidden.
            SuggestionPanel.shared.hide()
        }
    }

    private func showPredictions(_ client: IMKTextInput) {
        guard settings.predictNextWord else { hideSuggestions(); return }
        suggestions = predictor.predictions(after: previousWord, limit: settings.suggestionCount)
        highlighted = 0
        showingPredictions = !suggestions.isEmpty
        guard showingPredictions else { hideSuggestions(); return }
        if settings.style == .bar {
            showPanel(client)
        } else if let first = suggestions.first {
            // Inline style: the next word in grey, with the caret before it. Typing replaces it;
            // Tab accepts it.
            let grey = NSAttributedString(string: first.text, attributes: [.foregroundColor: NSColor.placeholderTextColor])
            client.setMarkedText(grey, selectionRange: NSRange(location: 0, length: 0),
                                 replacementRange: NSRange(location: NSNotFound, length: NSNotFound))
        }
    }

    /// Removes the grey next-word text, if it is showing, before typing over it.
    private func hidePredictionsMarkedText(_ client: IMKTextInput) {
        if showingPredictions && settings.style == .inline && typed.isEmpty {
            client.setMarkedText("", selectionRange: NSRange(location: 0, length: 0),
                                 replacementRange: NSRange(location: NSNotFound, length: NSNotFound))
        }
        showingPredictions = false
    }

    private func hidePredictions() {
        if showingPredictions, settings.style == .inline, let client = client() {
            hidePredictionsMarkedText(client)
        }
        if showingPredictions { hideSuggestions() }
        showingPredictions = false
    }

    private func hideSuggestions() {
        suggestions = []
        showingPredictions = false
        SuggestionPanel.shared.hide()
    }

    private func showPanel(_ client: IMKTextInput) {
        SuggestionPanel.shared.show(suggestions, highlighted: highlighted, below: caretRect(client))
    }

    /// Where the text being typed is on screen, so the bar can sit under it.
    ///
    /// Most apps answer `attributes(forCharacterIndex:lineHeightRectangle:)`. Some that draw their
    /// own text (Zed and other editors) answer it with an empty rectangle and only answer
    /// `firstRect(forCharacterRange:)`, so that is asked next. If neither gives a position, the bar
    /// goes by the mouse pointer rather than the corner of the screen.
    private func caretRect(_ client: IMKTextInput) -> NSRect {
        func usable(_ r: NSRect) -> Bool { r.origin != .zero || r.height > 0 }

        var rect = NSRect.zero
        _ = client.attributes(forCharacterIndex: 0, lineHeightRectangle: &rect)
        if usable(rect) { return rect }

        for range in [client.markedRange(), client.selectedRange()] where range.location != NSNotFound {
            var actual = NSRange(location: NSNotFound, length: 0)
            let r = client.firstRect(forCharacterRange: range, actualRange: &actual)
            if usable(r) { return r }
        }

        let app = client.bundleIdentifier() ?? "an app"
        if Self.loggedNoCaret.insert(app).inserted {
            NSLog("Viralmark: \(app) did not say where the cursor is; showing suggestions by the mouse pointer")
        }
        let mouse = NSEvent.mouseLocation
        return NSRect(x: mouse.x, y: mouse.y - 8, width: 1, height: 16)
    }

    private static var loggedNoCaret = Set<String>()

    // MARK: Menu in the keyboard menu bar item

    override func menu() -> NSMenu! {
        let menu = NSMenu(title: "Viralmark")
        for l in Language.allCases {
            let item = NSMenuItem(title: l.displayName, action: #selector(switchLanguage(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = l.rawValue
            item.state = l == language ? .on : .off
            menu.addItem(item)
        }
        menu.addItem(.separator())
        let settingsItem = NSMenuItem(title: "Viralmark Settings…", action: #selector(openSettings(_:)), keyEquivalent: "")
        settingsItem.target = self
        menu.addItem(settingsItem)
        return menu
    }

    @objc private func switchLanguage(_ sender: Any?) {
        guard let item = sender as? NSMenuItem, let raw = item.representedObject as? String,
              let target = Language(rawValue: raw) else { return }
        InputSources.select(modeID: ViralmarkPaths.modeID(target))
    }

    @objc private func openSettings(_ sender: Any?) {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "dev.satheez.viralmark") {
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        }
    }
}

/// Switching between the English and Tamil modes from the menu.
enum InputSources {
    static func select(modeID: String) {
        let filter = [kTISPropertyInputSourceID as String: modeID] as CFDictionary
        guard let list = TISCreateInputSourceList(filter, false)?.takeRetainedValue() as? [TISInputSource],
              let source = list.first else { return }
        TISSelectInputSource(source)
    }
}
