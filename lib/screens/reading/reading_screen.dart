import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/reading_text.dart';
import '../../providers/reading_provider.dart';
import '../../widgets/custom_app_bar.dart';
import 'reading_session_screen.dart';

/// List of reading passages. Tap one to read it and tap the words you do
/// not know.
class ReadingScreen extends StatefulWidget {
  const ReadingScreen({super.key});

  @override
  State<ReadingScreen> createState() => _ReadingScreenState();
}

class _ReadingScreenState extends State<ReadingScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<ReadingProvider>().loadTexts();
    });
  }

  Future<void> _open(ReadingText text) async {
    final reading = context.read<ReadingProvider>();
    final navigator = Navigator.of(context);
    await reading.open(text);
    if (!navigator.mounted) return;
    await navigator.push(
      MaterialPageRoute<void>(builder: (_) => const ReadingSessionScreen()),
    );
  }

  Future<void> _import() async {
    await showDialog<void>(
      context: context,
      builder: (_) => const _ImportDialog(),
    );
  }

  Future<void> _confirmDelete(ReadingText text) async {
    final reading = context.read<ReadingProvider>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Hapus teks?'),
        content: Text('"${text.title}" akan dihapus dari daftar bacaan.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed == true && text.id != null) {
      await reading.deleteText(text.id!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final reading = context.watch<ReadingProvider>();
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: CustomAppBar(
        title: 'Bacaan',
        actions: [
          IconButton(
            icon: const Icon(Icons.add),
            tooltip: 'Tambah teks',
            onPressed: _import,
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: reading.isLoading && reading.texts.isEmpty
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsets.all(24),
                  children: [
                    Text(
                      'Baca teks, lalu ketuk kata yang belum Anda kenali. '
                      'Kata itu masuk daftar lemah dan akan muncul lagi di '
                      'kuis "Kata Lemah".',
                      style: Theme.of(context).textTheme.bodyLarge
                          ?.copyWith(color: colors.onSurfaceVariant),
                    ),
                    const SizedBox(height: 16),
                    for (final text in reading.texts)
                      Card(
                        margin: const EdgeInsets.only(bottom: 12),
                        child: ListTile(
                          title: Text(text.title),
                          subtitle: Text(
                            [
                              if (text.level.isNotEmpty) text.level,
                              if (!text.isBundled) 'Teks Anda',
                            ].join(' · '),
                          ),
                          trailing: text.isBundled
                              ? const Icon(Icons.chevron_right)
                              : IconButton(
                                  icon: const Icon(Icons.delete_outline),
                                  tooltip: 'Hapus',
                                  onPressed: () => _confirmDelete(text),
                                ),
                          onTap: () => _open(text),
                        ),
                      ),
                    if (reading.texts.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(24),
                        child: Text('Belum ada teks. Ketuk + untuk menambah.'),
                      ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _ImportDialog extends StatefulWidget {
  const _ImportDialog();

  @override
  State<_ImportDialog> createState() => _ImportDialogState();
}

class _ImportDialogState extends State<_ImportDialog> {
  final _title = TextEditingController();
  final _body = TextEditingController();

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    final body = _body.text.trim();
    if (title.isEmpty || body.isEmpty) return;
    final reading = context.read<ReadingProvider>();
    final navigator = Navigator.of(context);
    await reading.importText(title: title, body: body);
    if (navigator.mounted) navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Tambah teks bacaan'),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _title,
                decoration: const InputDecoration(labelText: 'Judul'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _body,
                minLines: 6,
                maxLines: 12,
                decoration: const InputDecoration(
                  labelText: 'Teks (huruf tradisional)',
                  helperText: 'Pisahkan paragraf dengan satu baris kosong.',
                  alignLabelWithHint: true,
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton(onPressed: _save, child: const Text('Simpan')),
      ],
    );
  }
}
