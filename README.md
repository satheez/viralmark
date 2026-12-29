<p align="center">
  <img src="Resources/AppIcon.png" width="128" height="128" alt="Viralmark icon">
</p>

<h1 align="center">Viralmark</h1>

<p align="center">
  Phone-style word suggestions, next-word prediction and autocorrect for every Mac app,<br>
  in English and Tamil. Type <code>vanakkam</code>, get வணக்கம்.<br>
  Free, small and private: no account, no tracking, no internet connection needed.
</p>

<p align="center">
  Website: <a href="https://satheez.dev/apps/viralmark/">https://satheez.dev/apps/viralmark/</a>
</p>

<p align="center">
  <a href="https://github.com/satheez/viralmark/releases/latest"><img src="https://img.shields.io/github/v/release/satheez/viralmark?label=download" alt="Latest release"></a>
  <a href="https://github.com/satheez/viralmark/actions/workflows/ci.yml"><img src="https://github.com/satheez/viralmark/actions/workflows/ci.yml/badge.svg" alt="Build"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-black" alt="macOS 14 or later">
  <a href="LICENSE"><img src="https://img.shields.io/badge/licence-MIT-green" alt="MIT licence"></a>
</p>

<p align="center">
  <img src="docs/screenshots/setup.png" width="720" alt="Viralmark's Set Up page: install the keyboard and choose English and Tamil">
</p>

## Why Viralmark

On a phone, the keyboard suggests the word you're typing, guesses the next one and fixes typos. On a Mac you get little of that, and for Tamil nothing at all: macOS has Tamil keyboard layouts, but no Tamil word suggestions, next-word prediction or autocorrect.

Viralmark is a Mac input method, the same kind of component that powers Chinese and Japanese typing, so it works in every app: Mail, Notes, Messages, Pages, Safari, Slack and the rest.

- **English and Tamil in one app.** Two entries in the keyboard menu, Viralmark English and Viralmark தமிழ். Switch with the menu or Control-Space.
- **Easy Tamil typing.** Type Tamil in English letters. You don't need to know which ந ன ண or ல ள ழ a word uses: `vanakkam` → வணக்கம், `tamil` → தமிழ், `aval` → அவள். Viralmark tries every spelling the letters could mean and picks the real word. While you type you see your English letters; the Tamil word replaces them when you press Space, Tab or Return, or pick one from the bar.
- **Suggestions your way.** A small bar under the text with 4 suggestions, like a phone keyboard, or the rest of the word in grey right where you type. The last suggestion is always exactly what you typed (in Tamil, the English letters), so you can keep it. Choose the style and the number of suggestions in Settings.
- **Learns your choices.** Pick a suggestion once and it comes first the next time you type the same letters.
- **Dashboard.** Words per day, letters saved, suggestions used and autocorrects kept, counted on your Mac (never what you type).
- **Next-word prediction.** After each word, the words that usually come next: `thank` → you, `I want` → to, and how sentences usually begin after a full stop. It looks at the last two words and learns the phrases you use.
- **Autocorrect that stays out of your way.** `teh` → the, `dont` → don't, `vanakam` → வணக்கம். Real words, names and short forms like "pls" are left alone, and Control-Z (or Backspace) right after a fix puts back what you typed.
- **Learns your words.** Names and words you use come up in suggestions and are never "corrected". The learning stays on your Mac, and you can clear it at any time.
- **Private.** Everything happens on your Mac. Viralmark makes no network connections, and macOS never sends password fields to input methods.

## Screenshots

<table>
  <tr>
    <td><img src="docs/screenshots/dashboard.png" alt="Dashboard: words typed, letters saved, suggestions used, autocorrects kept and words per day in English and Tamil"></td>
    <td><img src="docs/screenshots/settings.png" alt="Settings: suggestion bar or grey inline text, number of suggestions, autocorrect for each language, next-word suggestions and learning"></td>
  </tr>
  <tr>
    <td align="center"><b>Dashboard</b>: what Viralmark saved you, per day and language</td>
    <td align="center"><b>Settings</b>: bar or inline, 1 to 5 suggestions, autocorrect per language</td>
  </tr>
</table>

## Install

Download the latest version from the [Releases page](https://github.com/satheez/viralmark/releases/latest).

1. Unzip it and move **Viralmark** to your Applications folder.
2. Open it. The first time, macOS may say it can't check the app, because Viralmark isn't signed with a paid Apple developer certificate. Open **System Settings → Privacy & Security**, scroll down and press **Open Anyway**.
3. On the **Set Up** page, press **Install Viralmark**.
4. Pick **Viralmark English** or **Viralmark தமிழ்** from the keyboard menu in the menu bar, and start typing.

If the Viralmark entries don't appear in the keyboard menu, press **Open Keyboard Settings** on the Set Up page, then **Edit** next to Input Sources, **+**, and add **Viralmark English** and **Viralmark தமிழ்**. You only do this once: updating Viralmark later keeps them in the menu.

## Keys

| Key | What it does |
| --- | --- |
| Space | Types the highlighted suggestion (with autocorrect) and a space |
| Return | While typing a word, takes the highlighted suggestion without sending or adding a new line. Press Return again for that |
| Tab | Takes the highlighted suggestion, or the grey word in the inline style |
| ← → ↑ ↓ | While typing a word, moves the highlight to another suggestion (Space or Tab then takes it) |
| Control-1 to Control-5, or Option-1 to Option-5 | Takes that suggestion from the bar (each one shows its number) |
| Esc | Hides suggestions and keeps exactly what you typed |
| Control-Z | Right after a word was changed (an autocorrect, or English letters made into Tamil), puts back the letters you typed, keeping the space. While typing a word, keeps it as typed |
| Backspace | Right after an autocorrect, puts back what you typed |

## Tamil letters

| Type | Get | | Type | Get |
| --- | --- | --- | --- | --- |
| a, aa | அ, ஆ | | k, g | க |
| i, ii / ee | இ, ஈ | | ng, nj | ங, ஞ |
| u, uu / oo | உ, ஊ | | ch, s | ச |
| e, E / ee | எ, ஏ | | t, d, T | ட (or த) |
| ai | ஐ | | th, dh | த |
| o, O / oo | ஒ, ஓ | | n, N | ந ன ண (picked for you), ண |
| au | ஔ | | r, R | ர (or ற), ற |
| | | | l, L, zh | ல ள ழ (picked for you), ள, ழ |
| tr, ndr | ற்ற, ன்ற | | sh, S, j, h | ஷ, ஸ, ஜ, ஹ |

A consonant with no vowel after it gets a pulli: `tamil` → தமிழ். Letters that are written more than one way are chosen by looking the word up, and you can always pick another spelling from the suggestions.

## How it works

- `Sources/ViralmarkCore`: the logic, with no Mac-specific code: a compact word trie, Tamil phonetic spelling search, autocorrect with weighted typos (neighbouring keys, missed double letters and apostrophes for English; ல/ள/ழ, ந/ன/ண, ர/ற and vowel length for Tamil), next-word prediction and learning. Unit-tested against the real word lists.
- `Sources/ViralmarkInput`: the input method (InputMethodKit). It holds the word you're typing as marked text, shows suggestions and inserts the chosen word.
- `Sources/Viralmark`: the app you open, which installs the input method into `~/Library/Input Methods`, turns it on and holds the settings.
- `Resources/Data`: the word lists (`words.tsv`) and next-word counts for one word of context (`pairs.tsv`, which also has the usual first words of a sentence) and two (`triples.tsv`). See [Resources/Data/README.md](Resources/Data/README.md).
- What Viralmark learns and counts stays in `~/Library/Application Support/Viralmark`: `learned-en.json` and `learned-ta.json` (your words, phrases and the suggestions you picked) and `stats.json` (the Dashboard's daily counts, numbers only). Settings can clear the learning; the Dashboard can reset the counts.
- `prototype/`: the Python prototypes the Swift code was ported from, handy for trying ideas quickly.

## Build

Needs macOS 14 or later and Xcode 16 or later (or the Swift 6 toolchain).

```sh
swift test                       # unit tests
./scripts/build-app.sh           # build/Viralmark.app
./scripts/build-app.sh --install # …copied to /Applications and opened
```

Then press **Install** (or **Update**) on the Set Up page. An update replaces the input method in one step, so the languages stay in the keyboard menu. After installing a new build, switch away from Viralmark and back in the keyboard menu, so macOS starts the new input method.

The word lists are built by `scripts/prepare-words.py`. Next-word counts come from the **Next-word data** GitHub workflow, which reads Wikipedia and OpenSubtitles.

## Licence

MIT, see [LICENSE](LICENSE). The word data has its own licences (CC BY-SA 4.0 and others), listed in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
