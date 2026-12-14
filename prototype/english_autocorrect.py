"""Prototype of Viralmark's English autocorrect (reference for the Swift port).

Search a trie of the word list for words within a small edit distance of what was
typed (Damerau-Levenshtein: insert, delete, substitute, swap two neighbours).
Substituting a key for a neighbouring key costs less, as does a missing
apostrophe. Rank by edit cost first, then frequency.
"""
import math

ROWS = ["qwertyuiop", "asdfghjkl", "zxcvbnm"]
POS = {ch: (r, c + 0.5 * r) for r, row in enumerate(ROWS) for c, ch in enumerate(row)}


def near(a, b):
    if a not in POS or b not in POS:
        return False
    (r1, c1), (r2, c2) = POS[a], POS[b]
    return abs(r1 - r2) <= 1 and abs(c1 - c2) <= 1.0


def sub_cost(a, b):
    if a == b:
        return 0.0
    return 0.6 if near(a, b) else 1.0


def ins_cost(ch, prev=None):  # character in the word that the user did not type
    if ch == "'":
        return 0.4
    if prev is not None and ch == prev:
        return 0.35  # missed a double letter: helo -> hello
    if ch == "h" and prev in ("w", "c", "s", "t"):
        return 0.6   # wich -> which, tht -> that
    return 1.0


class Trie:
    def __init__(self, words):
        self.root = {}
        self.freq = {}
        for w, c in words:
            node = self.root
            for ch in w.lower():
                node = node.setdefault(ch, {})
            node["$"] = w
            self.freq[w] = c


def search(trie, typed, max_cost):
    """Return {word: cost} for words within max_cost of typed (case-insensitive)."""
    typed = typed.lower()
    n = len(typed)
    first = [0.0]
    for j in range(1, n + 1):
        first.append(first[-1] + 1.0)
    found = {}

    def visit(node, ch, prev_ch, row, prev_row):
        cur = [row[0] + ins_cost(ch, prev_ch)]
        for j in range(1, n + 1):
            t = typed[j - 1]
            cost = min(
                cur[j - 1] + 1.0,                 # extra typed character
                row[j] + ins_cost(ch, prev_ch),    # missing character
                row[j - 1] + sub_cost(t, ch),     # substitution
            )
            if (prev_row is not None and j > 1 and prev_ch is not None
                    and t == prev_ch and typed[j - 2] == ch):
                cost = min(cost, prev_row[j - 2] + 0.6)  # swapped neighbours
            cur.append(cost)
        if "$" in node and cur[n] <= max_cost:
            w = node["$"]
            found[w] = min(found.get(w, 99), cur[n])
        if min(cur) <= max_cost:
            for nch, child in node.items():
                if nch != "$":
                    visit(child, nch, ch, cur, row)

    for ch, child in trie.root.items():
        if ch != "$":
            visit(child, ch, None, first, None)
    return found


CONTRACTIONS = {w.replace("'", ""): w for w in [
    "I'm", "I've", "I'll", "I'd", "can't", "won't", "don't", "doesn't", "didn't", "isn't",
    "aren't", "wasn't", "weren't", "hasn't", "haven't", "hadn't", "couldn't", "wouldn't",
    "shouldn't", "mustn't", "you're", "you've", "you'll", "they're", "they've", "they'll",
    "we've", "that's", "what's", "there's", "here's", "who's", "let's", "it'll", "he's", "she's"]}
for risky in ("ill", "id", "hes", "shes", "were", "well", "its", "lets", "wed", "shell", "hell"):
    CONTRACTIONS.pop(risky, None)
LEAVE_ALONE = {"pls", "plz", "thx", "ty", "np", "idk", "tbh", "imo", "btw", "lol", "ok", "brb", "asap"}


def correct(trie, typed):
    """Return the word to replace `typed` with, or None to leave it alone."""
    lower = typed.lower()
    if lower in LEAVE_ALONE:
        return None
    if lower in CONTRACTIONS:
        fixed = CONTRACTIONS[lower]
        return fixed[0].upper() + fixed[1:] if typed[0].isupper() else fixed
    node = trie.root
    for ch in lower:
        node = node.get(ch)
        if node is None:
            break
    if node is not None and "$" in node:
        w = node["$"]
        return w if w != typed and typed.islower() else None
    max_cost = 1.0 if len(typed) <= 4 else 2.0
    hits = search(trie, typed, max_cost)
    if not hits:
        return None
    ranked = sorted(hits.items(), key=lambda kv: (kv[1] - 0.1 * math.log10(trie.freq[kv[0]]), kv[0]))
    best, cost = ranked[0]
    if typed[0].isupper() and best[0].islower():
        best = best[0].upper() + best[1:]
    return best


if __name__ == "__main__":
    import os, sys, time
    path = os.path.join(os.path.dirname(__file__), "..", "Resources", "Data", "en", "words.tsv")
    words = [(l.split("\t")[0], int(l.split("\t")[1])) for l in open(path, encoding="utf-8")]
    trie = Trie(words)
    tests = sys.argv[1:] or ["teh", "recieve", "becuase", "thier", "adn", "wierd", "untill",
        "definately", "occured", "seperate", "tommorow", "accomodate", "wich", "goverment",
        "beleive", "freind", "hte", "taht", "waht", "jsut", "knwo", "dont", "im", "cant",
        "youre", "thats", "london", "the", "form", "Teh", "helo", "wrok", "becasue", "pls"]
    t0 = time.time()
    for t in tests:
        print(f"{t:12} -> {correct(trie, t)}")
    print(f"{(time.time()-t0)/len(tests)*1000:.1f} ms per word")
