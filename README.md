# TOCFL Mandarin

Offline Flutter app for learning Traditional Mandarin aligned with Taiwan's **TOCFL** bands: A1, A2, B1, B2, C1, and C2.

## Highlights

- Traditional Hanzi, Pinyin, and Zhuyin display
- **Bacaan**: read short texts, tap the words you do not know; they become weak words and return in the **Kata Lemah** quiz (spaced repetition). See `docs/reading-and-weak-words.md`
- Material 3 dashboard with three practice modules and modern gradient cards
- Flow: choose module → choose Multiple Choice or Essay / Flashcard → practice
- Non-repeating session deck; **Pass** moves a word to the review-later queue
- Timer: timeout marks Multiple Choice incorrect; Essay mode reveals the answer card
- Local SQLite storage and `zh-TW` pronunciation
- Import/export `.xlsx`, `.csv`, and `.json`; downloadable Excel template
- Search, TOCFL filters, swipe-to-delete, and tabbed vocabulary management

## First-run TOCFL Deck

Fresh databases are seeded from `assets/data/mandarin_vocabulary.csv` (14,868 entries, TOCFL A1–C2, English meanings). Existing databases are preserved and never reseeded automatically.

## Quiz Modules

1. **Pronunciation / Zhuyin → Hanzi + Meaning**
2. **Hanzi → Pronunciation / Zhuyin + Meaning**
3. **Hanzi → Meaning**

Multiple Choice needs four words. Essay / Flashcard needs one word: reveal answer, then choose **Got It** or **Review Later**. Completed words leave the session. Passed words return after the main deck is exhausted. Leave ends the active session while saved review statistics remain.

## Vocabulary Files

XLSX and CSV use canonical, case-insensitive headers:

```text
hanzi,traditionalHanzi,pinyin,zhuyin,meaning,category
```

`hanzi`, `pinyin`, and `meaning` are required. Blank Traditional fields fall back to Hanzi. Import merges rows; duplicate detection is not yet implemented.

## Excel Template

The downloadable `.xlsx` template includes the canonical header row and TOCFL A1 example entries.

Required headers:

```text
hanzi,traditionalHanzi,pinyin,zhuyin,meaning,category
```

The importer accepts case-insensitive headers and UTF-8 BOM input. Category defaults fall back to `TOCFL A1` when not provided.

```bash
flutter pub get
flutter run
flutter analyze
flutter test
```
