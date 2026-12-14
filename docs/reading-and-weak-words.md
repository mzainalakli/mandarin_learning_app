# Reading and weak words

Read a passage in Traditional Hanzi, tap the words you do not know, and those words come back in the **Kata Lemah** quiz until they stick.

## How a session works

1. Open **Bacaan** in the menu and pick a text. Seven short stories are bundled (`assets/data/readings.json`); **+** adds your own (paragraphs separated by a blank line).
2. Tap any word. A sheet shows its meaning (English, from the dictionary) and a speaker button. Pinyin is hidden unless you tap *Tampilkan Pinyin* or turn it on in **Settings** (the exam has none).
3. The tap marks the word **weak** (dotted underline, red background this session). Tapping the same word again in one session does not count twice. *Saya sebenarnya tahu* takes the mark back and restores the word's earlier state.
4. If a spelling has several dictionary entries (for example 等), the sheet lists them; picking one moves the mark to that entry.
5. **Selesai** closes the session. Weak or learning words that were read without a tap get half a pass each.

## Word segmentation

[`ReadingTokenizer`](../lib/services/reading_tokenizer.dart) splits the text into dictionary words with a cheapest-split search: common words (low TOCFL band) cost little, rare words more, words from your **libraries** least, and an unknown Hanzi the most. This avoids greedy-match mistakes such as reading 下次要小心 as 下 + 次要 + 小心. Punctuation and unknown characters are shown as plain text. Entries longer than 8 characters are ignored.

Put the words you study in a library: they win ties and are listed first when a spelling has several entries.

## Spaced repetition

[`ProgressScheduler`](../lib/services/progress_scheduler.dart) keeps one Leitner box per word (0–6, intervals 0, 1, 2, 4, 7, 14, 30 days):

| Result | Effect |
|---|---|
| fail (tap in a text, wrong answer, timeout, *Review Later*) | box 0, due now, `fail_count`/`lapses` + 1 |
| pass (right answer) | box + 1 (a never-seen word starts in box 2) |
| softPass (read without a tap) | two of them make one pass; ignored for words with no progress |

Box 0–1 is **weak**, 2–4 **learning**, 5–6 **strong**. Four lapses before a word becomes strong mark it as a **leech**; fails within 30 minutes of each other (for example *Review Later* in one flashcard session) count as one lapse. Every quiz answer updates this, in every quiz source, through `ProgressRepository.recordQuiz`.

## Kata Lemah quiz

*Practice Quiz → Category / Library → Kata Lemah* (or the dashboard card) builds a deck of about 60% weak words, 30% words due for review and 10% new words ([`WeakSessionPlanner`](../lib/services/weak_session_planner.dart)). A short group lends its share to the others. New words come from your libraries, or from TOCFL A1/A2 when you have none. All quiz modules and both answer modes work with it.

## Code map

| Piece | File |
|---|---|
| Tap handling, session state | `lib/providers/reading_provider.dart` |
| Reading list and reader | `lib/screens/reading/` |
| Progress and history storage | `lib/services/progress_repository.dart` |
| Rules and deck mix (pure Dart) | `progress_scheduler.dart`, `weak_session_planner.dart`, `reading_tokenizer.dart` |
| Tests | `test/progress_scheduler_test.dart`, `reading_tokenizer_test.dart`, `weak_session_planner_test.dart`, `vocab_uid_test.dart`, `progress_repository_test.dart`, `reading_provider_test.dart` |

## Not done yet

- Cloze (fill-in-the-blank) questions from the reading text and look-alike distractors for weak words.
- Progress export/import: progress lives only in the local database, like everything else.
- English translations of the bundled stories.
