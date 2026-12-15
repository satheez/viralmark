# Changelog

All notable changes to Viralmark. Versions follow [semantic versioning](https://semver.org).

## Unreleased

- Return while typing a word only takes the highlighted suggestion: it no longer also sends the message or adds a new line. Press Return again for that.

- Viralmark learns from what you pick: the suggestion you chose for some letters (or the letters as typed) comes first the next time you type them. Undoing a change teaches it too.
- A Dashboard page: words typed per day in English and Tamil, letters saved, suggestions used, autocorrects and how many you kept, your most used words and your learned choices. Only counts are kept, on your Mac.
- Updating no longer takes Viralmark out of the keyboard menu, so you don't have to add the languages again after each update, and the Set Up page shows the new version straight away.

- The bar shows 4 suggestions, and the last one is always exactly what you typed (in Tamil, the English letters), so you can keep it.
- Tamil: the text shows the English letters while you type; the Tamil word replaces them when you press Space or Tab, or pick one from the bar. Control-Z right after puts the letters back.
- Option-1 to Option-5 also pick from the bar (Control-number can be taken by macOS for switching desktops), and each suggestion shows its number.
- English: when few words start with what you typed, the bar fills up with the closest real words.

- Arrow keys move through the suggestions while you type a word; Space or Tab takes the highlighted one.
- Control-Z right after an autocorrect puts back what you typed, keeping the space. While typing a word, it keeps the word as typed.
- Better next-word prediction: the last two words count ("I want" → to), sentences get suggested first words after a full stop, the phrases you type are learned, and English leans on everyday speech (subtitles) more than on encyclopedia text.
- Tamil: the input method now reads which Viralmark language is chosen in the keyboard menu at the start of each word, instead of relying only on macOS telling it.
- The Set Up page shows whether each language is really in the keyboard menu (macOS 26 can say a language is on when it isn't), and explains how to add it if macOS doesn't.
- The Try It page no longer goes blank, and its language buttons add the language first if needed.
- The suggestion bar finds the cursor in apps that draw their own text, such as Zed.

## 0.1.0 – 2026-12-14

The first version.

- A Mac input method with two modes, Viralmark English and Viralmark தமிழ், in the keyboard menu.
- Word suggestions while typing, next-word suggestions, autocorrect and learning your own words, for both languages.
- Tamil phonetic typing: type in English letters and the word list picks the right Tamil letters (ந ன ண, ல ள ழ, ர ற and more).
- Two suggestion styles: a bar under the text, or grey inline text. Chosen in Settings.
- Backspace right after an autocorrect puts back what you typed.
- The Viralmark app installs the input method, turns the languages on, holds the settings and has a place to try it.
- Everything stays on your Mac; no network connections.
- Next-word suggestions from Wikipedia and OpenSubtitles word-pair counts (about 165,000 pairs per language).
- macOS 14 or later, Apple silicon and Intel.
