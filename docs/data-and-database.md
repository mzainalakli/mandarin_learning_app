# Data & Database

All persistent data lives in a single SQLite file, `mandarin.db`, accessed through [`DatabaseHelper`](../lib/services/database_helper.dart) (a singleton, `DatabaseHelper.instance`). Small preferences use `shared_preferences`. See [Getting started](getting-started.md#where-the-database-is-stored) for the file location per platform.

## Schema (version 8)

```sql
CREATE TABLE vocabularies (
  id               INTEGER PRIMARY KEY AUTOINCREMENT,
  hanzi            TEXT NOT NULL,
  pinyin           TEXT NOT NULL,
  zhuyin           TEXT,
  traditionalHanzi TEXT,
  meaning          TEXT NOT NULL,
  category         TEXT NOT NULL,
  reviewCount      INTEGER NOT NULL DEFAULT 0,
  correctCount     INTEGER NOT NULL DEFAULT 0,
  lastReviewed     TEXT NOT NULL DEFAULT '',
  uid              TEXT                -- stable key, UNIQUE index (version 8)
);

CREATE TABLE user_libraries (
  id         INTEGER PRIMARY KEY AUTOINCREMENT,
  name       TEXT NOT NULL,
  created_at TEXT NOT NULL            -- ISO-8601
);

CREATE TABLE library_vocab_items (
  library_id INTEGER NOT NULL,
  vocab_id   INTEGER NOT NULL,
  PRIMARY KEY (library_id, vocab_id),
  FOREIGN KEY (library_id) REFERENCES user_libraries(id)  ON DELETE CASCADE,
  FOREIGN KEY (vocab_id)   REFERENCES vocabularies(id)    ON DELETE CASCADE
);

-- version 8: spaced repetition, history and reading texts
CREATE TABLE word_progress (
  uid            TEXT PRIMARY KEY,     -- vocabularies.uid, not its id
  box            INTEGER NOT NULL DEFAULT 0,   -- Leitner box 0..6
  fail_count     INTEGER NOT NULL DEFAULT 0,
  pass_count     INTEGER NOT NULL DEFAULT 0,
  streak         INTEGER NOT NULL DEFAULT 0,
  lapses         INTEGER NOT NULL DEFAULT 0,   -- fails since last strong
  soft_count     INTEGER NOT NULL DEFAULT 0,   -- half-passes from reading
  due_at         TEXT NOT NULL,
  last_result_at TEXT,
  weak_since     TEXT,
  is_leech       INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE review_events (
  id         INTEGER PRIMARY KEY AUTOINCREMENT,
  uid        TEXT NOT NULL,
  at         TEXT NOT NULL,
  source     TEXT NOT NULL,            -- 'reading' | 'quiz'
  result     TEXT NOT NULL,            -- 'fail' | 'pass' | 'softPass'
  module     TEXT,
  text_id    INTEGER,
  latency_ms INTEGER,
  prev_json  TEXT                      -- progress before this event, for undo
);

CREATE TABLE reading_texts (
  id         INTEGER PRIMARY KEY AUTOINCREMENT,
  title      TEXT NOT NULL,
  body       TEXT NOT NULL,
  level      TEXT NOT NULL DEFAULT '',
  source     TEXT NOT NULL DEFAULT 'import',   -- 'bundled' | 'import'
  created_at TEXT NOT NULL
);
```

### Why progress is keyed on `uid`

The autoincrement `id` changes whenever the table is re-seeded, so anything that must survive a re-seed hangs off `uid` instead: `<traditional hanzi>|<lower-cased pinyin>`, with `#2`, `#3`, … appended to rows that would otherwise collide, in seed order ([`vocab_uid.dart`](../lib/utils/vocab_uid.dart)). Words added later get a uid from `insertVocab` / `insertBatch`. `library_vocab_items` still points at `vocabularies.id`.

See [Reading and weak words](reading-and-weak-words.md) for how progress is used.

The Dart model is [`Vocabulary`](../lib/models/vocabulary.dart) (`toMap`/`fromMap`, `copyWith`). Notable getters:

| Getter | Behaviour |
|---|---|
| `displayHanzi` | `traditionalHanzi` if non-blank, else `hanzi` |
| `displayPronunciation` | the Pinyin |
| `displayMeaning` | `meaning`, or `-` when blank |
| `displayPronunciationWithZhuyin` | `pinyin (zhuyin)` when Zhuyin exists |
| `accuracy` | `correctCount / reviewCount`, `0` if never reviewed |

`fromMap` trims blank `zhuyin`/`traditionalHanzi` to `null` and runs `category` through `normalizeCategory` (blank → `TOCFL A1`; any other text is kept as is).

`LibraryList` ([model](../lib/models/library_list.dart)) is a read model for a library plus its item count, with a `dd/mm/yyyy` `formattedDate`.

### Foreign keys

From version 8 the database is opened with `PRAGMA foreign_keys = ON` (`onConfigure`), so `ON DELETE CASCADE` works: deleting a library removes its links, and deleting a word (or resetting the vocabulary) removes its library links. Link rows that were orphaned by earlier builds are not cleaned up; they stay invisible because library word lists use a `JOIN`, but the item count on a library tile can still be too high for such libraries.

## Migrations

`onUpgrade` runs these steps in order, starting from the stored version:

| To version | Change |
|---|---|
| 2 | Add `reviewCount`, `correctCount`, `lastReviewed` |
| 3 | Add `zhuyin`, `traditionalHanzi` |
| 4 | Normalise legacy HSK categories to TOCFL bands |
| 5 | **Delete all vocabulary** and reseed |
| 6 | **Delete all vocabulary** and reseed |
| 7 | Create `user_libraries` and `library_vocab_items` |
| 8 | Add `vocabularies.uid` (backfilled in id order) with a unique index; create `word_progress`, `review_events`, `reading_texts`. Nothing is deleted. |

A database created by an older build (version < 6) is therefore reset when opened by this build — user-added words and review history in `vocabularies` are lost at that point. Databases already at version 6 or 7 are upgraded without data loss. The `uid` column is added before any of the reseeding steps, so a reseed during an upgrade already writes uids.

## Seeding

`DatabaseHelper.ensureSeeded()` is called at startup. If `vocabularies` is empty it loads `assets/data/mandarin_vocabulary.csv` (registered in `pubspec.yaml`) and inserts every valid row in a single batch. Seeding also happens on first database creation and from **Reset & Reload English Vocabulary**. A non-empty table is never re-seeded automatically.

How each CSV row becomes a word:

- Header names are matched case-insensitively; `hanzi`, `pinyin` and `meaning` columns must exist or nothing is seeded.
- Rows where `hanzi` or `pinyin` is empty are skipped.
- An empty `meaning` is stored as `-`.
- `zhuyin` is generated from `pinyin` with [`pinyinToZhuyin`](pinyin-zhuyin.md) when the CSV cell is empty (it is empty in every bundled row).
- **Category:** if the CSV `category` is a valid TOCFL band it is used; otherwise the band is **inferred from the row's position** in the file (0-based data row index):

| Row index | Band |
|---|---|
| 0 – 445 | TOCFL A1 |
| 446 – 893 | TOCFL A2 |
| 894 – 1375 | TOCFL B1 |
| 1376 – 4375 | TOCFL B2 |
| 4376 – 9375 | TOCFL C1 |
| 9376 – end | TOCFL C2 |

If you replace or reorder the bundled CSV without filling its `category` column, these position thresholds will assign bands incorrectly.

## The bundled dataset

`assets/data/mandarin_vocabulary.csv` — header `hanzi,traditionalHanzi,pinyin,zhuyin,meaning,category` (plus empty trailing columns), **14,868 data rows**.

| Fact | Value |
|---|---|
| Rows with a `category` value in the file | 1,376 (A1: 446, A2: 448, B1: 482) |
| Rows whose band is inferred from position | 13,492 (B2: 3,000, C1: 5,000, C2: 5,492) |
| Rows with a Traditional form | all |
| Rows with a pre-filled Zhuyin | none (generated at seed time) |
| Rows with an English meaning | 1,365 (the rest are stored as `-`) |

The practical consequence: Multiple Choice and Flashcard modes that depend on the meaning (`Hanzi → Meaning`, and the meaning half of every answer) show `-` for most B2–C2 words. Fill in meanings, or import your own vocabulary, for useful practice at those levels.

## Query behaviour

| Need | Method | Notes |
|---|---|---|
| Dictionary list | `getVocabulariesPaged` | `ORDER BY category, hanzi`, `LIMIT/OFFSET`; exact band filter; search is `LIKE %q%` over hanzi, traditionalHanzi, pinyin, meaning, zhuyin |
| Count for pagination | `getVocabulariesCount` | same filters |
| Cumulative band list/count | `getVocabulariesCumulative`, `getVocabulariesCountCumulative` | `category IN (A1 … selected)`; used by the Dashboard cards |
| Quiz words | `getQuizVocabulary` | cumulative band, `ORDER BY RANDOM() LIMIT n`, fallback described in [Quiz engine](quiz-engine.md#category-selection-is-cumulative) |
| Library words | `getLibraryVocabularies`, `getQuizVocabularyFromLibrary` | `JOIN` through `library_vocab_items` |
| Review result | `updateReviewStats` | increments counters, sets `lastReviewed` |

Search is case-insensitive for Latin text (SQLite `LIKE`) but not diacritic-insensitive: searching `ni` will not match `nǐ`.

## Preferences

`SettingsProvider` stores four keys in `shared_preferences`:

| Key | Type | Default | Range |
|---|---|---|---|
| `isMultipleChoice` | bool | `true` | — |
| `isTimerEnabled` | bool | `false` | — |
| `timerDurationSeconds` | int | `10` | clamped to 5–60 |
| `sessionSize` | int | `20` | 1–1000; `0` is stored for "no limit" |
