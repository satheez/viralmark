#!/usr/bin/env python3
"""Count which word usually comes next, for next-word suggestions.

Reads plain text (one sentence or paragraph per line) from stdin or files, keeps
pairs where both words are in Resources/Data/<lang>/words.tsv, and writes
Resources/Data/<lang>/pairs.tsv with lines "word<TAB>next<TAB>count", keeping the
most common next words for each word.

  python3 scripts/build-pairs.py --lang ta corpus.txt
  zcat big.txt.gz | head -n 5000000 | python3 scripts/build-pairs.py --lang en

The text itself is not stored, only these counts. The GitHub workflow
.github/workflows/data.yml downloads the sources (Wikipedia and OpenSubtitles)
and runs this.
"""
import argparse
import collections
import fileinput
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

TOKEN = {
    "en": re.compile(r"[A-Za-z]+(?:'[A-Za-z]+)?|[.!?;:,]"),
    "ta": re.compile(r"[஀-௿]+|[.!?;:,]"),
}
STOP = {".", "!", "?", ";", ":", ","}


def load_words(lang):
    """Lexicon keyed by lower case, mapped to the spelling used in words.tsv."""
    path = os.path.join(ROOT, "Resources", "Data", lang, "words.tsv")
    words = {}
    with open(path, encoding="utf-8") as f:
        for line in f:
            word = line.split("\t", 1)[0]
            words[word.lower()] = word
    return words


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--lang", choices=["en", "ta"], required=True)
    parser.add_argument("--per-word", type=int, default=6, help="next words kept for each word")
    parser.add_argument("--min-count", type=int, default=3)
    parser.add_argument("--max-lines", type=int, default=0, help="stop after this many lines (0 = all)")
    parser.add_argument("--out", default=None)
    parser.add_argument("files", nargs="*")
    args = parser.parse_args()

    words = load_words(args.lang)
    token = TOKEN[args.lang]
    pairs = collections.Counter()
    lines = 0
    for line in fileinput.input(args.files or ["-"], encoding="utf-8", errors="ignore"):
        lines += 1
        if args.max_lines and lines > args.max_lines:
            break
        prev = None
        for tok in token.findall(line):
            if tok in STOP:
                prev = None  # no prediction across sentence breaks
                continue
            word = words.get(tok.lower())
            if word is None:
                prev = None
                continue
            if prev is not None:
                pairs[(prev, word)] += 1
            prev = word

    best = collections.defaultdict(list)
    for (a, b), n in pairs.items():
        if n >= args.min_count:
            best[a].append((n, b))
    rows = []
    for a, nexts in best.items():
        nexts.sort(key=lambda t: (-t[0], t[1]))
        for n, b in nexts[: args.per_word]:
            rows.append((a, b, n))
    rows.sort(key=lambda r: (r[0].encode("utf-8"), -r[2]))

    out = args.out or os.path.join(ROOT, "Resources", "Data", args.lang, "pairs.tsv")
    with open(out, "w", encoding="utf-8", newline="\n") as f:
        for a, b, n in rows:
            f.write(f"{a}\t{b}\t{n}\n")
    print(f"{args.lang}: {lines} lines, {len(best)} words with next-word data, "
          f"{len(rows)} pairs -> {os.path.relpath(out, ROOT)}", file=sys.stderr)


if __name__ == "__main__":
    main()
