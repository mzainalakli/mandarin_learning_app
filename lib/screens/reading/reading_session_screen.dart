import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/vocabulary.dart';
import '../../providers/reading_provider.dart';
import '../../providers/settings_provider.dart';
import '../../services/reading_tokenizer.dart';
import '../../services/tts_service.dart';
import '../../widgets/custom_app_bar.dart';

/// Shows one passage. Every dictionary word can be tapped: the tap shows
/// its meaning and marks it as weak.
class ReadingSessionScreen extends StatefulWidget {
  const ReadingSessionScreen({super.key});

  @override
  State<ReadingSessionScreen> createState() => _ReadingSessionScreenState();
}

class _ReadingSessionScreenState extends State<ReadingSessionScreen> {
  // One recognizer per word token, created on demand and disposed together.
  final Map<ReadingToken, TapGestureRecognizer> _recognizers = Map.identity();

  @override
  void dispose() {
    for (final recognizer in _recognizers.values) {
      recognizer.dispose();
    }
    super.dispose();
  }

  TapGestureRecognizer _recognizerFor(ReadingToken token) =>
      _recognizers.putIfAbsent(
        token,
        () => TapGestureRecognizer()..onTap = () => _onTapWord(token),
      );

  Future<void> _onTapWord(ReadingToken token) async {
    final reading = context.read<ReadingProvider>();
    await reading.tap(token);
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _WordSheet(token: token),
    );
  }

  Future<void> _finish() async {
    final reading = context.read<ReadingProvider>();
    final summary = await reading.finish();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Selesai membaca'),
        content: Text(
          '${summary.marked} kata ditandai lemah.\n'
          '${summary.reviewed} kata lemah atau yang sedang dipelajari '
          'terbaca tanpa diketuk.',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('OK'),
          ),
        ],
      ),
    );
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final reading = context.watch<ReadingProvider>();
    final colors = Theme.of(context).colorScheme;
    final baseStyle = TextStyle(
      fontSize: 24,
      height: 1.9,
      color: colors.onSurface,
    );

    TextSpan spanFor(ReadingToken token) {
      if (!token.isWord) return TextSpan(text: token.text);
      final weak = reading.isWeak(token);
      return TextSpan(
        text: token.text,
        recognizer: _recognizerFor(token),
        style: TextStyle(
          backgroundColor: reading.isMarked(token)
              ? colors.errorContainer
              : null,
          decoration: weak ? TextDecoration.underline : null,
          decorationStyle: TextDecorationStyle.dotted,
          decorationColor: colors.error,
        ),
      );
    }

    return Scaffold(
      appBar: CustomAppBar(
        title: reading.current?.title ?? 'Bacaan',
        actions: [
          TextButton.icon(
            onPressed: _finish,
            icon: const Icon(Icons.check),
            label: const Text('Selesai'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 48),
            children: [
              Text(
                'Ketuk kata yang belum Anda kenali.',
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(color: colors.onSurfaceVariant),
              ),
              const SizedBox(height: 12),
              for (final paragraph in reading.paragraphs)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Text.rich(
                    TextSpan(
                      style: baseStyle,
                      children: [for (final token in paragraph) spanFor(token)],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WordSheet extends StatefulWidget {
  const _WordSheet({required this.token});

  final ReadingToken token;

  @override
  State<_WordSheet> createState() => _WordSheetState();
}

class _WordSheetState extends State<_WordSheet> {
  late bool _showPinyin = context.read<SettingsProvider>().showReadingPinyin;

  @override
  Widget build(BuildContext context) {
    final reading = context.watch<ReadingProvider>();
    final token = widget.token;
    final sense = reading.selectedSense(token);
    final marked = reading.isMarked(token);
    final textTheme = Theme.of(context).textTheme;
    final colors = Theme.of(context).colorScheme;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(
                  token.text,
                  style: textTheme.displaySmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 12),
                Chip(label: Text(sense.category)),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.volume_up_outlined),
                  tooltip: 'Dengarkan',
                  onPressed: () => TtsService.instance.speak(token.text),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(sense.displayMeaning, style: textTheme.titleLarge),
            const SizedBox(height: 8),
            if (_showPinyin)
              Text(
                sense.displayPronunciationWithZhuyin,
                style: textTheme.titleMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              )
            else
              TextButton.icon(
                onPressed: () => setState(() => _showPinyin = true),
                icon: const Icon(Icons.visibility_outlined),
                label: const Text('Tampilkan Pinyin'),
              ),
            if (token.senses.length > 1) ...[
              const SizedBox(height: 12),
              Text('Arti lain untuk tulisan ini', style: textTheme.labelLarge),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final other in token.senses)
                    ChoiceChip(
                      label: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 220),
                        child: Text(
                          other.displayMeaning,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      selected: other.uid == sense.uid,
                      onSelected: (_) => reading.chooseSense(token, other),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Icon(
                  marked ? Icons.flag : Icons.flag_outlined,
                  color: marked ? colors.error : colors.onSurfaceVariant,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    marked
                        ? 'Ditandai lemah. Akan muncul di kuis Kata Lemah.'
                        : 'Belum ditandai lemah.',
                  ),
                ),
                TextButton(
                  onPressed: () => reading.toggleMark(token),
                  child: Text(marked ? 'Saya sebenarnya tahu' : 'Tandai lemah'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
