# Third-party notices

Viralmark's code is MIT-licensed (see LICENSE). The word data in `Resources/Data` comes from
the sources below and keeps their licences.

## Word frequencies: wordfreq

`Resources/Data/en/words.tsv` and `Resources/Data/ta/words.tsv` are derived from the data files
of [wordfreq](https://github.com/rspeer/wordfreq) 3.1.1 by Robyn Speer. The data is licensed
under the [Creative Commons Attribution-ShareAlike 4.0 licence](https://creativecommons.org/licenses/by-sa/4.0/),
so these two files are shared under the same licence.

wordfreq credits these sources, which Viralmark credits too:

- Google Books Ngrams (http://books.google.com/ngrams) and Google Books Syntactic Ngrams.
- Wikipedia (http://www.wikipedia.org), CC BY-SA.
- The Leeds Internet Corpus, University of Leeds Centre for Translation Studies.
- ParaCrawl (https://paracrawl.eu).
- OPUS OpenSubtitles 2018 (http://opus.nlpl.eu/OpenSubtitles.php), from the OpenSubtitles project (http://www.opensubtitles.org/).
- SUBTLEX word lists by Marc Brysbaert et al., freely available at http://crr.ugent.be/programs-data/subtitle-frequencies.
- Word statistics from the Twitter streaming API (no tweets are included).

## English spellings: SCOWL

The English word list keeps only words in the en_US Hunspell dictionary made from
[SCOWL](http://wordlist.aspell.net) (Spell Checker Oriented Word Lists) by Kevin Atkinson,
used to filter the list and to restore capital letters of names. SCOWL's licence allows use,
copying and distribution with its copyright notices; see
https://github.com/wooorm/dictionaries/blob/main/dictionaries/en/license.

## Next-word counts

`Resources/Data/<lang>/pairs.tsv`, where present, count how often one word follows another in
Wikipedia (CC BY-SA 4.0) and OPUS OpenSubtitles 2018 (attribution to OpenSubtitles). Only the
counts are stored, never the text. Shared under CC BY-SA 4.0.

## Fonts used to draw the icons

The icons were drawn with Noto Sans Tamil and Inter, both under the SIL Open Font Licence. The
fonts themselves are not included.
