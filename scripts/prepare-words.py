#!/usr/bin/env python3
"""Build Viralmark's word lists from open data.

Writes Resources/Data/<lang>/words.tsv with one "word<TAB>count" line per word,
sorted by word (byte order of the UTF-8 text), which is what the Swift lexicon
expects. Counts are word frequencies scaled to whole numbers.

Sources
  * wordfreq 3.1.1 word frequencies (data: CC BY-SA 4.0), for English and Tamil.
  * The en_US Hunspell dictionary from SCOWL, to keep only real English words as
    autocorrect targets and to restore capital letters for names ("London").

Usage:
  pip install wordfreq==3.1.1 spylls
  python3 scripts/prepare-words.py --en-hunspell /path/to/en   # folder with index.dic/index.aff
"""
import argparse
import os
import re
import sys

from wordfreq import get_frequency_dict

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SCALE = 1_000_000_000  # frequency 1e-9 -> count 1

TAMIL_WORD = re.compile(r"^[஀-௿]+$")
ENGLISH_WORD = re.compile(r"^[a-z]+(?:'[a-z]+)?$")


def write(lang, rows):
    folder = os.path.join(ROOT, "Resources", "Data", lang)
    os.makedirs(folder, exist_ok=True)
    rows = sorted(rows, key=lambda r: r[0].encode("utf-8"))
    path = os.path.join(folder, "words.tsv")
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        for word, count in rows:
            f.write(f"{word}\t{count}\n")
    print(f"{lang}: {len(rows)} words -> {os.path.relpath(path, ROOT)}")


def tamil():
    freq = get_frequency_dict("ta", "small")
    rows = []
    for word, value in freq.items():
        if not TAMIL_WORD.match(word):
            continue
        # A word must not start with a vowel sign or a pulli.
        if "ா" <= word[0] <= "்" or word[0] == "ௗ":
            continue
        count = max(1, round(value * SCALE))
        rows.append((word, count))
    write("ta", rows)


def english(hunspell_dir, limit):
    from spylls.hunspell import Dictionary

    speller = Dictionary.from_files(os.path.join(hunspell_dir, "index"))
    freq = get_frequency_dict("en", "large")
    ranked = sorted(freq.items(), key=lambda kv: -kv[1])
    rows = []
    for word, value in ranked:
        if len(rows) >= limit:
            break
        if not ENGLISH_WORD.match(word):
            continue
        # Keep the spelling the dictionary knows: "london" -> "London".
        spelled = None
        if word == "i" or word.startswith("i'"):
            spelled = "I" + word[1:]
        else:
            # All-capitals forms only for short acronyms ("USA", "BBC"); longer
            # ones are usually typos that happen to match an obscure acronym.
            forms = [word, word.capitalize()] + ([word.upper()] if len(word) <= 4 else [])
            for form in forms:
                if speller.lookup(form):
                    spelled = form
                    break
        if spelled is None:
            # Not a dictionary word: slang, typos, foreign words. These are left
            # out, so they are never suggested, except a short list of words
            # people type on purpose.
            if word not in ALWAYS_KEEP:
                continue
            spelled = word
        count = max(1, round(value * SCALE))
        rows.append((spelled, count))
    write("en", rows)


# Common words that Hunspell does not list but people type on purpose.
ALWAYS_KEEP = {
    "ok", "okay", "email", "emails", "online", "app", "apps", "website", "wifi",
    "lol", "btw", "omg", "covid", "youtube", "google", "iphone", "whatsapp",
}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--en-hunspell", required=True,
                        help="folder with the en_US index.dic and index.aff")
    parser.add_argument("--en-limit", type=int, default=60000)
    args = parser.parse_args()
    tamil()
    english(args.en_hunspell, args.en_limit)


if __name__ == "__main__":
    sys.exit(main())
