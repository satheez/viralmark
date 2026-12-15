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
///   Return       while typing a word, type the highlighted suggestion only (no new line, nothing
///                sent); press Return again for the app
///   Tab          take the highlighted suggestion (or the grey inline word)
///   ← → ↑ ↓      while typing a word, move the highlight to another suggestion
///   Control-1…5 or Option-1…5  take that suggestion from the bar (the bar shows the numbers)
///   Esc          hide suggestions and keep exactly what you typed
///   Control-Z    right after a word was changed (an autocorrect, or English letters made into
///                Tamil), put back the letters you typed; while typing: keep them as typed
///   Backspace    right after an autocorrect, put back what you typed
///
/// In Tamil the text shows the English letters while you type; the Tamil word replaces them
/// when you press Space or Tab or pick one from the bar.
@objc(ViralmarkInputController)
final class ViralmarkInputController: IMKInputController {
    private var language: Language = .english
    /// The raw keys of the word being typed (roman letters for Tamil).
    private var typed = ""
    /// The previous word, for next-word suggestions. Cleared at the end of a sentence.
    private var previousWord: String?
    /// The word before `previousWord`, for two-word context ("I want" -> to).
    private var earlierWord: String?
    /// The caret is at the start of a sentence: after . ! ? and a space, after Return, or at
    /// the start of the text.
    private var atSentenceStart = false
    /// The word being typed began a sentence (so it is learned as a sentence start).
    private var wordStartsSentence = false
    /// The last key was . ! or ?, so the next Space starts a sentence.
    private var afterSentenceEnd = false
    private var suggestions: [Suggestion] = []
    private var highlighted = 0
    /// The user moved the highlight with the arrow keys, so Space and Tab take that one.
    private var choseWithArrows = false
    /// Set by Esc: finish this word exactly as typed.
    private var keepAsTyped = false
    /// The last autocorrect, so Control-Z or Backspace can put back what was typed.
    private var lastCorrection: Correction?
    /// Nothing has been pressed since that autocorrect.
    private var correctionIsLatest = false
    /// The next-word suggestions are on screen (nothing being typed).
    private var showingPredictions = false

    private struct Correction {
        /// The letters that were typed: what Control-Z puts back.
        let typed: String
        /// What Backspace puts back, if the word was autocorrected: the letters for English, the
        /// plain Tamil spelling of the letters for Tamil. Nil when nothing was corrected.
        let uncorrected: String?
        let word: String
        /// The space after it, if Space typed it.
        let suffix: String
        /// Where the caret was right after it, if the app said.
        let caretAfter: Int?
    }

    private var engines: Engines { .shared }
    private var predictor: Predictor { engines.predictor(for: language) }
    private var settings: ViralmarkSettings { engines.settings }

    // MARK: Mode and lifecycle

    override func setValue(_ value: Any!, forTag tag: Int, client sender: Any!) {
        if tag == kTextServiceInputModePropertyTag, let mode = value as? String {
            switchLanguage(to: ViralmarkPaths.language(forModeID: mode), sender)
        }
        super.setValue(value, forTag: tag, client: sender)
    }

    private func switchLanguage(to newLanguage: Language, _ sender: Any?) {
        guard newLanguage != language else { return }
        commitTyped(sender)
        hideSuggestions()
        language = newLanguage
        forgetContext()
        NSLog("Viralmark: typing in \(language == .english ? "English" : "Tamil")")
    }

    /// Reads which Viralmark mode is chosen in the keyboard menu. macOS does not always call
    /// setValue(_:forTag:client:) for a text field that was already open when the mode changed
    /// (or for a new one), so this is checked again at the start of each word.
    private func syncLanguageWithKeyboardMenu(_ sender: Any?) {
        guard let source = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue() else { return }
        for property in [kTISPropertyInputModeID, kTISPropertyInputSourceID] {
            guard let raw = TISGetInputSourceProperty(source, property) else { continue }
            let id = Unmanaged<CFString>.fromOpaque(raw).takeUnretainedValue() as String
            if id.hasPrefix(ViralmarkPaths.inputMethodBundleID + ".") {
                switchLanguage(to: ViralmarkPaths.language(forModeID: id), sender)
                return
            }
        }
    }

    private func forgetContext() {
        previousWord = nil
        earlierWord = nil
        atSentenceStart = false
        afterSentenceEnd = false
    }

    private func startSentence() {
        previousWord = nil
        earlierWord = nil
        atSentenceStart = true
    }

    override func activateServer(_ sender: Any!) {
        super.activateServer(sender)
        syncLanguageWithKeyboardMenu(sender)
        SuggestionPanel.shared.onPick = { [weak self] index in
            guard let self, let client = self.client() else { return }
            self.pick(index, client)
        }
    }

    override func deactivateServer(_ sender: Any!) {
        commitTyped(sender)
        hideSuggestions()
        forgetContext()
        lastCorrection = nil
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
        // Arrow keys also carry the Fn and number-pad flags, and Caps Lock is not a shortcut.
        let mods = event.modifierFlags.intersection([.command, .control, .option, .shift])
        let key = Int(event.keyCode)

        if typed.isEmpty { syncLanguageWithKeyboardMenu(client) }

        let justCorrected = correctionIsLatest
        correctionIsLatest = false
        let sentenceEndBefore = afterSentenceEnd
        afterSentenceEnd = false

        // Control-1…5 or Option-1…5 picks from the bar (Control-number can be taken by macOS
        // for switching desktops). The physical number keys, whatever the keyboard layout.
        if mods == .control || mods == .option, !suggestions.isEmpty,
           let n = Self.numberKeys[key], n <= suggestions.count {
            pick(n - 1, client)
            return true
        }
        // Control-Z: while typing, keep the word as typed; right after an autocorrect, put back
        // what was typed.
        if mods == .control, event.charactersIgnoringModifiers?.lowercased() == "z" {
            if !typed.isEmpty {
                keepAsTyped = true
                hideSuggestions()
                updateMarkedText(client)
                return true
            }
            if let c = lastCorrection, undo(c, keepSpace: true, justCorrected: justCorrected, client) {
                return true
            }
        }
        // Any other shortcut: finish the word and let the app handle the key.
        if mods.contains(.command) || mods.contains(.control) || (mods.contains(.option) && language == .tamil) {
            commitTyped(client)
            hideSuggestions()
            return false
        }

        switch key {
        case kVK_Space:
            guard !typed.isEmpty else {
                hidePredictions()
                if sentenceEndBefore, mods.isEmpty, settings.predictNextWord {
                    // ". " starts a sentence: suggest how sentences usually begin.
                    insert(" ", client)
                    startSentence()
                    showPredictions(client)
                    return true
                }
                return false
            }
            finishWord(client, then: " ")
            return true

        case kVK_Return, kVK_ANSI_KeypadEnter:
            if !typed.isEmpty {
                // While a word is being typed, Return only takes the highlighted suggestion: it
                // does not also send the message or add a new line. Press it again for that.
                // Shift-Return (and other modified Returns) finish the word and go to the app.
                finishWord(client, then: nil)
                hideSuggestions()
                if mods.isEmpty { return true }
                startSentence()
                return false
            }
            hideSuggestions()
            startSentence()
            return false // the app adds the new line

        case kVK_Tab:
            if !typed.isEmpty, choseWithArrows, !suggestions.isEmpty {
                pick(highlighted, client)
                return true
            }
            if settings.style == .inline, !typed.isEmpty, !keepAsTyped {
                let full: String? = language == .tamil
                    ? predictor.commitText(for: typed, after: previousWord, earlier: earlierWord)
                    : predictor.inlineCompletion(for: typed, after: previousWord, earlier: earlierWord)
                if let full {
                    takeWord(full, client)
                    return true
                }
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
            if justCorrected, let c = lastCorrection, c.uncorrected != nil,
               undo(c, keepSpace: false, justCorrected: true, client) {
                return true
            }
            hidePredictions()
            forgetContext()
            return false

        case kVK_LeftArrow, kVK_RightArrow, kVK_UpArrow, kVK_DownArrow:
            // While a word is being typed, the arrows move through the suggestions, the way they
            // move through the candidates of other input methods. Otherwise they move the caret.
            if mods.isEmpty, !typed.isEmpty, !keepAsTyped, suggestions.count > 1 {
                let step = (key == kVK_RightArrow || key == kVK_DownArrow) ? 1 : -1
                highlighted = (highlighted + step + suggestions.count) % suggestions.count
                choseWithArrows = true
                updateMarkedText(client) // drops the grey inline word, which no longer applies
                showPanel(client)        // the bar shows the choice, also in the inline style
                return true
            }
            commitTyped(client)
            hideSuggestions()
            forgetContext()
            return false

        case kVK_Home, kVK_End, kVK_PageUp, kVK_PageDown, kVK_ForwardDelete:
            commitTyped(client)
            hideSuggestions()
            forgetContext()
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
            if typed.isEmpty {
                keepAsTyped = false
                wordStartsSentence = atSentenceStart || client.selectedRange().location == 0
                atSentenceStart = false
            }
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
        if ".!?".contains(ch) {
            startSentence()
            afterSentenceEnd = true
        } else {
            atSentenceStart = false
        }
        hideSuggestions()
        return false
    }

    /// The number keys 1–5 on the main row, by key code.
    private static let numberKeys: [Int: Int] = [
        kVK_ANSI_1: 1, kVK_ANSI_2: 2, kVK_ANSI_3: 3, kVK_ANSI_4: 4, kVK_ANSI_5: 5,
    ]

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
            word = typed
        } else if settings.style == .bar || choseWithArrows, !suggestions.isEmpty, highlighted < suggestions.count {
            word = suggestions[highlighted].text
        } else {
            word = predictor.commitText(for: typed, after: previousWord, earlier: earlierWord)
        }
        // The word as it would be without autocorrect: the letters for English, their plain Tamil
        // spelling for Tamil.
        let plain = language == .english ? typed : predictor.composingText(for: typed)
        let space = suffix ?? ""
        insert(word + space, client)
        let picked = choseWithArrows
        predictor.recordChoice(word, for: typed, picked: picked)
        countWord(word, letters: typed, picked: picked)
        if word != typed {
            let caret = client.selectedRange()
            let corrected = word != plain && !keepAsTyped && !choseWithArrows
            lastCorrection = Correction(typed: typed, uncorrected: corrected ? plain : nil, word: word, suffix: space,
                                        caretAfter: caret.location == NSNotFound ? nil : caret.location)
            correctionIsLatest = true
            if corrected { engines.count { $0.autocorrections += 1 } }
        } else {
            lastCorrection = nil
        }
        learn(word)
        typed = ""
        keepAsTyped = false
        choseWithArrows = false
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
        let letters = typed
        hidePredictionsMarkedText(client)
        insert(word + " ", client)
        if letters.isEmpty {
            // A next-word suggestion.
            engines.count {
                $0.predictionsUsed += 1
                $0.lettersSaved += word.count + 1
            }
            countWord(word, letters: "", picked: false)
        } else {
            predictor.recordChoice(word, for: letters, picked: true)
            countWord(word, letters: letters, picked: true)
        }
        if !letters.isEmpty, word != letters {
            // Control-Z right after puts back the letters that were typed.
            let caret = client.selectedRange()
            lastCorrection = Correction(typed: letters, uncorrected: nil, word: word, suffix: " ",
                                        caretAfter: caret.location == NSNotFound ? nil : caret.location)
            correctionIsLatest = true
        } else {
            lastCorrection = nil
        }
        learn(word)
        typed = ""
        keepAsTyped = false
        choseWithArrows = false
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

    /// Puts back what was typed in place of an autocorrect, if the caret is still right after it.
    /// With `keepSpace` (Control-Z) the space after it stays; Backspace removes it, the way phone
    /// keyboards do.
    private func undo(_ c: Correction, keepSpace: Bool, justCorrected: Bool, _ client: IMKTextInput) -> Bool {
        let selection = client.selectedRange()
        guard selection.location != NSNotFound, selection.length == 0 else { return false }
        // Right after the fix, or back at the same place (for example after typing more and
        // deleting it). Apps that don't report the caret only allow the first.
        guard justCorrected || (c.caretAfter != nil && c.caretAfter == selection.location) else { return false }
        let inserted = c.word + c.suffix
        let length = (inserted as NSString).length
        guard selection.location >= length else { return false }
        let range = NSRange(location: selection.location - length, length: length)
        // Only replace the text if it is still the corrected word (apps that can't say are trusted).
        if let current = client.attributedSubstring(from: range)?.string, current != inserted { return false }
        // Control-Z puts back the letters typed, with the space; Backspace puts back the
        // uncorrected word without it, the way phone keyboards do.
        let restored = keepSpace ? c.typed : (c.uncorrected ?? c.typed)
        client.insertText(restored + (keepSpace ? c.suffix : ""), replacementRange: range)
        lastCorrection = nil
        // Next time these letters give what was put back, not the word that was undone.
        predictor.undoChoice(c.word, for: c.typed, restored: restored)
        engines.count { $0.undone += 1 }
        // Remember the word so it isn't corrected next time, and use it as the context. (English
        // letters in Tamil mode are not added to the Tamil words.)
        if language == .english || restored != c.typed {
            predictor.learn(restored, after: nil)
            engines.didLearn(language)
        }
        if previousWord == c.word { previousWord = restored }
        hideSuggestions()
        if keepSpace, settings.predictNextWord { showPredictions(client) }
        return true
    }

    /// Adds a finished word to today's counts. The letters saved are the English letters the
    /// suggestion typed for you (Tamil words are counted, but not their letters).
    private func countWord(_ word: String, letters: String, picked: Bool) {
        let english = language == .english
        engines.count {
            if english { $0.englishWords += 1 } else { $0.tamilWords += 1 }
            if picked { $0.picked += 1 }
            $0.lettersTyped += letters.count
            if english, !letters.isEmpty, word.lowercased().hasPrefix(letters.lowercased()) {
                $0.lettersSaved += word.count - letters.count
            }
        }
    }

    private func learn(_ word: String) {
        let clean = word.trimmingCharacters(in: .whitespaces)
        guard !clean.isEmpty else { return }
        predictor.learn(clean, after: previousWord, earlier: earlierWord, startsSentence: wordStartsSentence)
        engines.didLearn(language)
        earlierWord = previousWord
        previousWord = clean
        wordStartsSentence = false
        atSentenceStart = false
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
        // The letters as typed, in both languages. In Tamil the Tamil word replaces them on
        // Space, Tab or a pick from the bar.
        let shown = typed
        let text = NSMutableAttributedString(string: shown, attributes: markAttributes(length: (shown as NSString).length))
        let grey: [NSAttributedString.Key: Any] = [.foregroundColor: NSColor.placeholderTextColor]
        if settings.style == .inline, !keepAsTyped, !choseWithArrows {
            if language == .english,
               let full = predictor.inlineCompletion(for: typed, after: previousWord, earlier: earlierWord),
               full.count > shown.count {
                text.append(NSAttributedString(string: String(full.dropFirst(shown.count)), attributes: grey))
            } else if language == .tamil {
                // The Tamil word Space will type, after the letters.
                let tamil = predictor.commitText(for: typed, after: previousWord, earlier: earlierWord)
                text.append(NSAttributedString(string: " " + tamil, attributes: grey))
            }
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
        suggestions = keepAsTyped ? [] : predictor.suggestions(for: typed, after: previousWord, earlier: earlierWord,
                                                               limit: settings.suggestionCount)
        highlighted = 0
        choseWithArrows = false
        if settings.style == .bar {
            showPanel(client)
        } else {
            // Inline style: the word in the text is the suggestion; the bar stays hidden.
            SuggestionPanel.shared.hide()
        }
    }

    private func showPredictions(_ client: IMKTextInput) {
        guard settings.predictNextWord else { hideSuggestions(); return }
        // After a word: what usually follows it. At the start of a sentence: how sentences
        // usually begin.
        guard previousWord != nil || atSentenceStart else { hideSuggestions(); return }
        suggestions = predictor.predictions(after: previousWord, earlier: earlierWord, limit: settings.suggestionCount)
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
