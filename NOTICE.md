# Data attribution

Meanings in `assets/data/mandarin_vocabulary.csv` that were filled by
`tool/fill_meanings.py` come from **CC-CEDICT** (https://cc-cedict.org),
licensed under [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/).
Entries were selected by matching hanzi and pinyin, and light edits were made
(classifier and cross-reference notes removed, at most four senses kept).
This data remains available under the same CC BY-SA 4.0 license.

Words that CC-CEDICT does not cover (about 350, mostly Taiwan-style compounds and
idioms) were written by hand in `tool/manual_meanings.tsv`; a few entries in
`tool/manual_overrides.tsv` replace awkward automatic results.
