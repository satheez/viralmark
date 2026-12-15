# Word data

Each language has a folder (`en`, `ta`) with:

- `words.tsv`: one word per line, `word<TAB>count`, sorted by the word's UTF-8 bytes. The count
  is the word's frequency × 10⁹ (so 1,000 means once in a million words). English words keep
  their usual capitals ("London", "I'm", "DNA").
- `pairs.tsv` (optional): `word<TAB>next word<TAB>count`, the most common next words for each
  word, used for next-word suggestions. Rows starting with `<s>` are the usual first words of a
  sentence.
- `triples.tsv` (optional): `first second<TAB>next word<TAB>count`, the same for two words of
  context ("I want" → to), for the most common word pairs.

## Rebuilding

```sh
pip install wordfreq==3.1.1 spylls
# en_US Hunspell files from https://github.com/wooorm/dictionaries/tree/main/dictionaries/en
python3 scripts/prepare-words.py --en-hunspell path/to/en
```

`pairs.tsv` comes from the **Next-word data** workflow on GitHub (`.github/workflows/data.yml`),
which downloads Wikipedia and OpenSubtitles text and runs `scripts/build-pairs.py` (needs numpy;
subtitles are weighted above Wikipedia, so suggestions follow everyday speech). Download its
artifact and copy the files here.

## Licence

CC BY-SA 4.0, from wordfreq's data and Wikipedia. See `THIRD_PARTY_NOTICES.md`.
