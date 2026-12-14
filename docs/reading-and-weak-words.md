# Reading (Bacaan)

Read a passage in Traditional Hanzi, tap the words you do not know, and those words join the **weak words** that the existing Statistics and Weak-words quiz already use.

## How a session works

1. Open **Bacaan** in the menu and pick a text. Seven short stories are bundled (`assets/data/readings.json`); **+** adds your own (paragraphs separated by a blank line).
2. Tap any word. A sheet shows its meaning and a speaker button. Pinyin is hidden unless you tap *Tampilkan Pinyin* or turn it on in **Settings** (the exam has none).
3. The tap is saved at once as a **missed first attempt** (`review_events`: module `reading`, mode `tap`), so the word moves to Leitner box 0 and counts as weak. Tapping the same word again in one session does not count twice. *Saya sebenarnya tahu* removes the event and restores the word's earlier schedule.
4. If a spelling has several dictionary entries (for example 等), the sheet lists them; picking one moves the mark to that entry.
5. **Selesai** shows how many words were tapped.

Weak words from reading are practised in **Practice Quiz → Weak words** and shown in **Statistics** (module "Bacaan").

## Word segmentation

[`ReadingTokenizer`](../lib/services/reading_tokenizer.dart) splits the text into dictionary words with a cheapest-split search: common words (low TOCFL band) cost little, rare words more, words from your **libraries** least, and an unknown Hanzi the most. This avoids greedy-match mistakes such as reading 下次要小心 as 下 + 次要 + 小心.

## Storage

Schema version 12 adds one table, `reading_texts` (`id`, `title`, `body`, `level`, `source` = `bundled`/`import`, `created_at`). Bundled stories are inserted by title the first time Bacaan opens and cannot be deleted. Nothing else in the database changes.

## Code map

| Piece | File |
|---|---|
| Tap handling, session state | `lib/providers/reading_provider.dart` |
| Reading list and reader | `lib/screens/reading/` |
| Tokenizer | `lib/services/reading_tokenizer.dart` |
| Storage, tap and undo | `DatabaseHelper.recordReadingMiss` / `undoReadingMiss` |
| Tests | `test/reading_tokenizer_test.dart`, `test/reading_provider_test.dart` |

## Not done yet

- Cloze (fill-in-the-blank) questions from the reading text.
- English translations of the bundled stories.
