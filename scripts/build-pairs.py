#!/usr/bin/env python3
"""Count which word usually comes next, for next-word suggestions.

Reads plain text (one sentence or paragraph per line), keeps only words in
Resources/Data/<lang>/words.tsv, and writes two files:

  pairs.tsv    word<TAB>next<TAB>count     the most common next words for each word,
                                           plus "<s>" rows: how sentences usually begin
  triples.tsv  first second<TAB>next<TAB>count   the same for two words of context
                                           ("I want" -> to), for the most common pairs

Each source can be given a weight, so conversational text (subtitles) can count for more
than encyclopedia text, which otherwise teaches "the" -> "united".

  python3 scripts/build-pairs.py --lang en --source corpus/wiki.txt:1 --source corpus/subs.txt:2
  python3 scripts/build-pairs.py --lang ta corpus.txt

The text itself is not stored, only these counts. The GitHub workflow
.github/workflows/data.yml downloads the sources (Wikipedia and OpenSubtitles) and runs this.
Needs numpy.
"""
import argparse
import array
import os
import re
import sys

import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# Whole words only: not the "th" of "20th" or the "abc" of "abc123".
TOKEN = {
    # Numbers and mixed tokens match too, so they break the context like any unknown word.
    "en": re.compile(r"[A-Za-z0-9_]+(?:'[A-Za-z]+)?|[.!?;:,]"),
    "ta": re.compile(r"[஀-௿]+|[0-9A-Za-z_]+|[.!?;:,]"),
}
SENTENCE_END = {".", "!", "?"}
CLAUSE_END = {";", ":", ","}
START = "<s>"
BITS = 17  # word ids fit in 17 bits (both word lists have fewer than 131,072 words)


def load_words(lang):
    """The word list, and a map from lower case (English) or exact spelling (Tamil) to its id."""
    path = os.path.join(ROOT, "Resources", "Data", lang, "words.tsv")
    words, ids = [START], {}
    with open(path, encoding="utf-8") as f:
        for line in f:
            word = line.split("\t", 1)[0]
            if not word:
                continue
            key = word.lower() if lang == "en" else word
            if key not in ids:
                ids[key] = len(words)
                words.append(word)
    if len(words) >= 1 << BITS:
        sys.exit(f"{len(words)} words is too many for {BITS}-bit ids")
    return words, ids


def count_source(path, lang, ids, max_lines):
    """Returns (pair keys, triple keys) as int64 arrays, one entry per occurrence."""
    token = TOKEN[lang]
    lower = lang == "en"
    pairs, triples = array.array("q"), array.array("q")
    lines = 0
    with open(path, encoding="utf-8", errors="ignore") as f:
        for line in f:
            lines += 1
            if max_lines and lines > max_lines:
                break
            a = b = None        # the two words before, within the clause
            at_start = True     # the next word begins a sentence
            for tok in token.findall(line):
                if tok in SENTENCE_END:
                    a = b = None
                    at_start = True
                    continue
                if tok in CLAUSE_END:
                    a = b = None
                    at_start = False
                    continue
                w = ids.get(tok.lower() if lower else tok)
                if w is None:
                    a = b = None
                    at_start = False
                    continue
                if at_start:
                    pairs.append(w)  # (<s> = 0, w)
                    at_start = False
                if b is not None:
                    pairs.append((b << BITS) | w)
                    if a is not None:
                        triples.append((((a << BITS) | b) << BITS) | w)
                a, b = b, w
    print(f"  {os.path.basename(path)}: {lines} lines, {len(pairs)} pairs, {len(triples)} triples",
          file=sys.stderr)
    return np.frombuffer(pairs, dtype=np.int64), np.frombuffer(triples, dtype=np.int64)


def weighted_counts(parts):
    """parts: [(keys, weight)] -> (unique keys, summed weighted counts)."""
    keys, weights = [], []
    for k, weight in parts:
        u, c = np.unique(k, return_counts=True)
        keys.append(u)
        weights.append(c.astype(np.float64) * weight)
    if not keys:
        return np.zeros(0, np.int64), np.zeros(0)
    u, inverse = np.unique(np.concatenate(keys), return_inverse=True)
    return u, np.bincount(inverse, weights=np.concatenate(weights))


def best_following(keys, counts, min_count, per_context, max_contexts=0, start_extra=0):
    """Groups keys by context (all bits but the last word) and keeps the most common next words.

    Returns [(context, [(next, count)])], most common contexts first when max_contexts is set."""
    keep = counts >= min_count
    keys, counts = keys[keep], counts[keep]
    context = keys >> BITS
    nxt = keys & ((1 << BITS) - 1)
    order = np.lexsort((-counts, context))  # by context, then most common first
    context, nxt, counts = context[order], nxt[order], counts[order]
    if len(context) == 0:
        return []
    bounds = np.flatnonzero(np.diff(context)) + 1
    starts = np.concatenate(([0], bounds))
    ends = np.concatenate((bounds, [len(context)]))
    groups = []
    for s, e in zip(starts, ends):
        ctx = int(context[s])
        limit = per_context + (start_extra if ctx == 0 else 0)
        rows = [(int(nxt[i]), int(round(counts[i]))) for i in range(s, min(e, s + limit))]
        groups.append((ctx, float(counts[s:e].sum()), rows))
    if max_contexts and len(groups) > max_contexts:
        groups.sort(key=lambda g: -g[1])
        groups = groups[:max_contexts]
    return [(ctx, rows) for ctx, _, rows in groups]


def write(path, rows):
    rows.sort(key=lambda r: (r[0].encode("utf-8"), -r[2], r[1]))
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        for a, b, n in rows:
            f.write(f"{a}\t{b}\t{n}\n")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--lang", choices=["en", "ta"], required=True)
    parser.add_argument("--source", action="append", default=[],
                        help="text file, optionally with a weight: path:2")
    parser.add_argument("--per-word", type=int, default=8, help="next words kept for each word")
    parser.add_argument("--per-pair", type=int, default=4, help="next words kept for each two-word context")
    parser.add_argument("--max-pair-contexts", type=int, default=100_000,
                        help="two-word contexts kept, most common first")
    parser.add_argument("--min-count", type=float, default=3)
    parser.add_argument("--min-triple-count", type=float, default=4)
    parser.add_argument("--max-lines", type=int, default=0, help="lines read from each source (0 = all)")
    parser.add_argument("--out-dir", default=None)
    parser.add_argument("files", nargs="*", help="text files with weight 1")
    args = parser.parse_args()

    sources = [(f, 1.0) for f in args.files]
    for spec in args.source:
        path, _, weight = spec.rpartition(":")
        if not path or not re.fullmatch(r"[0-9.]+", weight):
            path, weight = spec, "1"
        sources.append((path, float(weight)))
    if not sources:
        parser.error("give at least one text file")

    words, ids = load_words(args.lang)
    pair_parts, triple_parts = [], []
    for path, weight in sources:
        p, t = count_source(path, args.lang, ids, args.max_lines)
        pair_parts.append((p, weight))
        triple_parts.append((t, weight))

    pk, pc = weighted_counts(pair_parts)
    tk, tc = weighted_counts(triple_parts)

    pair_rows = []
    for ctx, rows in best_following(pk, pc, args.min_count, args.per_word, start_extra=22):
        for n, c in rows:
            pair_rows.append((words[ctx], words[n], c))
    triple_rows = []
    for ctx, rows in best_following(tk, tc, args.min_triple_count, args.per_pair,
                                    max_contexts=args.max_pair_contexts):
        a, b = ctx >> BITS, ctx & ((1 << BITS) - 1)
        for n, c in rows:
            triple_rows.append((f"{words[a]} {words[b]}", words[n], c))

    out = args.out_dir or os.path.join(ROOT, "Resources", "Data", args.lang)
    os.makedirs(out, exist_ok=True)
    write(os.path.join(out, "pairs.tsv"), pair_rows)
    write(os.path.join(out, "triples.tsv"), triple_rows)
    print(f"{args.lang}: {len(pair_rows)} pairs, {len(triple_rows)} triples -> {os.path.relpath(out, ROOT)}",
          file=sys.stderr)


if __name__ == "__main__":
    main()
