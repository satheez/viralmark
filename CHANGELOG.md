# Changelog

All notable changes to Viralmark. Versions follow [semantic versioning](https://semver.org).

## 0.1.0 – 2026-12-15

The first version.

**Typing**
- A Mac input method with two languages in the keyboard menu, Viralmark English and Viralmark தமிழ். It works in every app.
- Tamil phonetic typing: type in English letters (`vanakkam`) and get the Tamil word (வணக்கம்). Viralmark tries every spelling the letters could mean (ந ன ண, ல ள ழ, ர ற and more) and picks the real word. While you type you see the English letters; the Tamil word replaces them on Space, Tab or Return, or when you pick one.
- 4 suggestions as you type, in a bar under the text or as grey inline text (chosen in Settings, 1 to 5 suggestions). The last one is always exactly what you typed, so you can keep it.
- Next-word prediction from the last two words ("I want" → to), and the usual first words after a full stop. The data comes from Wikipedia and OpenSubtitles, with English leaning on everyday speech.
- Autocorrect for both languages that leaves real words, names and short forms alone.

**Keys**
- Space types the highlighted suggestion; Return takes it without sending or adding a new line; Tab takes it.
- The arrow keys move through the suggestions while you type a word.
- Control-1 to 5 or Option-1 to 5 pick a suggestion; each one shows its number.
- Esc keeps exactly what you typed. Control-Z (or Backspace) right after a change puts back what you typed.

**Learning**
- Learns your words and phrases, and what you pick: your choice for some letters comes first the next time you type them. Undoing a change teaches it too.
- Everything stays on your Mac, and you can clear it in Settings.

**The app**
- Installs and updates the input method. Updates keep your languages in the keyboard menu.
- Shows whether each language is in the keyboard menu, and how to add it if macOS doesn't.
- A Dashboard with words per day in English and Tamil, letters saved, suggestions used and autocorrects kept. Only counts are kept, never what you type.
- Settings, and a Try It page to test the keyboard.
- No network connections. macOS 14 or later, Apple silicon and Intel.
