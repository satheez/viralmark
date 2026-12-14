"""Prototype of Viralmark's Tamil phonetic engine (reference for the Swift port).

Roman letters -> tokens -> every Tamil spelling they could mean -> keep the ones
that are real words (walking a trie of the word list), ranked by frequency.
"""
import math

PULLI = "்"

# Vowels: roman -> list of (independent letter, vowel sign) options. "" sign = inherent a.
VOWELS = {
    "a": [("அ", "")],
    "aa": [("ஆ", "ா")], "A": [("ஆ", "ா")],
    "i": [("இ", "ி")],
    "ii": [("ஈ", "ீ")], "I": [("ஈ", "ீ")],
    "ee": [("ஈ", "ீ"), ("ஏ", "ே")],
    "u": [("உ", "ு")],
    "uu": [("ஊ", "ூ")], "U": [("ஊ", "ூ")],
    "oo": [("ஊ", "ூ"), ("ஓ", "ோ")],
    "e": [("எ", "ெ"), ("ஏ", "ே")],
    "E": [("ஏ", "ே")],
    "ai": [("ஐ", "ை")],
    "o": [("ஒ", "ொ"), ("ஓ", "ோ")],
    "O": [("ஓ", "ோ")],
    "au": [("ஔ", "ௌ")],
}

# Consonants: roman -> list of Tamil options, first is the default. An option may be
# a cluster such as "ங்க": the vowel attaches to its last consonant.
CONSONANTS = {
    "k": ["க"], "g": ["க"], "q": ["க"],
    "c": ["ச"], "ch": ["ச"], "s": ["ச", "ஸ"], "S": ["ஸ"],
    "j": ["ஜ", "ச"],
    "sh": ["ஷ"], "h": ["ஹ"],
    "t": ["ட", "த"], "T": ["ட"],
    "th": ["த"], "dh": ["த"], "d": ["ட", "த"], "D": ["ட"],
    "n": ["ன", "ந", "ண"], "N": ["ண"], "nh": ["ந"], "w": ["வ", "ந"],
    "ng": ["ங்க", "ங"], "nj": ["ஞ்ச", "ஞ"], "gn": ["ஞ"],
    "p": ["ப"], "b": ["ப"], "f": ["ஃப"],
    "m": ["ம"], "y": ["ய"],
    "r": ["ர", "ற"], "R": ["ற"],
    "l": ["ல", "ள", "ழ"], "L": ["ள"], "zh": ["ழ"], "z": ["ழ"],
    "v": ["வ"],
    "x": ["க்ஸ"],
    # Common Tanglish spellings of clusters.
    "tr": ["ற்ற", "ட்ர", "த்ர"], "ndr": ["ன்ற", "ந்த்ர"],
}

ROMAN_KEYS = sorted(list(VOWELS) + list(CONSONANTS), key=len, reverse=True)
ALT_PENALTY = 0.15  # each non-default choice multiplies the score by this


def tokenize(text):
    """Longest match. Returns list of (kind, key). Unknown characters are kept as-is."""
    out, i = [], 0
    while i < len(text):
        for key in ROMAN_KEYS:
            if text.startswith(key, i):
                out.append(("V" if key in VOWELS else "C", key))
                i += len(key)
                break
        else:
            out.append(("X", text[i]))
            i += 1
    return out


def spellings(tokens, at_end_partial=False):
    """Yield (tamil, penalty_count) for every combination, as a lazy generator of pieces.

    Implemented as pieces: a list of lists of (string, alt_index). The final
    consonant can also be left bare (no pulli) when the user is still typing, so
    that "vanakk" can match the start of "vanakkam".
    """
    pieces = []
    n = len(tokens)
    for idx, (kind, key) in enumerate(tokens):
        nxt = tokens[idx + 1] if idx + 1 < n else None
        prev = tokens[idx - 1] if idx > 0 else None
        if kind == "V":
            if prev is not None and prev[0] == "C":
                continue  # handled with the consonant
            pieces.append([(ind, a) for a, (ind, _sign) in enumerate(VOWELS[key])])
        elif kind == "C":
            opts = []
            for a, cons in enumerate(CONSONANTS[key]):
                if nxt is not None and nxt[0] == "V":
                    for b, (_ind, sign) in enumerate(VOWELS[nxt[1]]):
                        opts.append((cons + sign, a + b))
                else:
                    opts.append((cons + PULLI, a))
                    if nxt is None and at_end_partial:
                        opts.append((cons, a))  # still typing: allow a bare consonant
            pieces.append(opts)
        else:
            pieces.append([(key, 0)])
    return pieces


class Trie:
    def __init__(self, words):
        self.root = {}
        self.freq = {}
        for w, c in words:
            node = self.root
            for ch in w:
                node = node.setdefault(ch, {})
            node["$"] = w
            self.freq[w] = c

    def walk(self, node, s):
        for ch in s:
            node = node.get(ch)
            if node is None:
                return None
        return node

    def best_under(self, node, k):
        found = []
        stack = [node]
        while stack:
            n = stack.pop()
            for ch, child in n.items():
                if ch == "$":
                    found.append(child)
                else:
                    stack.append(child)
        found.sort(key=lambda w: -self.freq[w])
        return found[:k]


def candidates(trie, roman, k=3):
    tokens = tokenize(roman)
    pieces = spellings(tokens, at_end_partial=True)
    results = {}  # word -> score

    def dfs(i, node, built, alts):
        if node is None:
            return
        if i == len(pieces):
            weight = ALT_PENALTY ** alts
            if "$" in node:  # exact word
                w = node["$"]
                results[w] = max(results.get(w, 0), trie.freq[w] * weight * 4)
            for w in trie.best_under(node, k):  # completions
                results[w] = max(results.get(w, 0), trie.freq[w] * weight)
            return
        for s, a in pieces[i]:
            dfs(i + 1, trie.walk(node, s), built + s, alts + a)

    dfs(0, trie.root, "", 0)
    literal = "".join(p[0][0] for p in spellings(tokens, at_end_partial=False))
    ranked = sorted(results.items(), key=lambda kv: -kv[1])[:k]
    return literal, [w for w, _ in ranked]


if __name__ == "__main__":
    import os, sys
    path = os.path.join(os.path.dirname(__file__), "..", "Resources", "Data", "ta", "words.tsv")
    words = [(l.split("\t")[0], int(l.split("\t")[1])) for l in open(path, encoding="utf-8")]
    trie = Trie(words)
    tests = sys.argv[1:] or ["vanakkam", "vanakk", "nandri", "thamizh", "tamil", "amma", "appa",
             "saappitten", "kaatru", "endru", "engal", "ponnu", "pazham", "ezhuthu",
             "naan", "avan", "aval", "illai", "irukku", "sollu", "padam", "kadal", "manam",
             "veedu", "thanni", "nalla", "pesa", "romba", "eppadi", "enna"]
    for t in tests:
        lit, c = candidates(trie, t)
        print(f"{t:12} literal={lit:12} -> {c}")
