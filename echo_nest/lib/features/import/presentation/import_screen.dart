import 'package:echo_nest/app/theme.dart';
import 'package:echo_nest/core/database/app_database.dart';
import 'package:echo_nest/core/providers.dart';
import 'package:echo_nest/features/import/data/import_service.dart';
import 'package:echo_nest/features/import/presentation/url_download_screen.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class ImportScreen extends ConsumerStatefulWidget {
  const ImportScreen({super.key});

  @override
  ConsumerState<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends ConsumerState<ImportScreen> {
  ImportProgress? _progress;
  bool _importing = false;

  Future<void> _pickFiles() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['mp3', 'm4a', 'aac', 'wav', 'flac', 'ogg', 'opus'],
    );
    final paths = files.map((f) => f.path).whereType<String>().toList();
    if (paths.isEmpty) return;
    await _runImport(ref.read(importServiceProvider).importFiles(
          paths,
          onDuplicate: _promptDuplicate,
        ));
  }

  Future<void> _pickFolder() async {
    final uri = await FilePicker.pickDirectory();
    if (uri == null) return;
    if (uri.scheme == 'file') {
      await _runImport(ref.read(importServiceProvider).importFolder(
            uri.toFilePath(),
            onDuplicate: _promptDuplicate,
          ));
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select files directly or choose a local folder path.'),
        ),
      );
    }
  }

  Future<void> _runImport(Stream<ImportProgress> stream) async {
    setState(() {
      _importing = true;
      _progress = null;
    });
    await for (final event in stream) {
      if (!mounted) return;
      setState(() => _progress = event);
    }
    if (mounted) {
      setState(() => _importing = false);
    }
  }

  Future<DuplicateResolution> _promptDuplicate(String fileName, Song existing) async {
    final choice = await showDialog<DuplicateResolution>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('Duplicate audio detected'),
        content: Text(
          '"$fileName" matches "${existing.title}" already in your private library. What would you like to do?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, DuplicateResolution.skip),
            child: const Text('Skip'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, DuplicateResolution.keepCopy),
            child: const Text('Keep copy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, DuplicateResolution.replace),
            child: const Text('Replace'),
          ),
        ],
      ),
    );
    return choice ?? DuplicateResolution.skip;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final progress = _progress;

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Add music'),
          bottom: const TabBar(
            tabs: [
              Tab(icon: Icon(Icons.folder_open_rounded), text: 'Local files'),
              Tab(icon: Icon(Icons.link_rounded), text: 'YouTube / URL'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            ListView(
              padding: const EdgeInsets.all(20),
              children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.shield_outlined, color: theme.colorScheme.primary),
                      const SizedBox(width: 8),
                      Text(
                        'Private & rights-aware import',
                        style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Import audio files you own or are authorized to use (MP3, M4A/AAC, FLAC, WAV, OGG). Files are copied into Echo Nest\'s private app storage and remain playable offline.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: EchoColors.coral,
                    foregroundColor: EchoColors.darkBackground,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  onPressed: _importing ? null : _pickFiles,
                  icon: const Icon(Icons.audio_file_rounded),
                  label: const Text('Select files', style: TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  onPressed: _importing ? null : _pickFolder,
                  icon: const Icon(Icons.folder_open_rounded),
                  label: const Text('Select folder', style: TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ),
          if (progress != null) ...[
            const SizedBox(height: 24),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          progress.isDone
                              ? (progress.isCancelled ? 'Import cancelled' : 'Import complete')
                              : 'Importing ${progress.processed + 1} of ${progress.total}...',
                          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        if (_importing)
                          TextButton(
                            onPressed: () => ref.read(importServiceProvider).cancelImport(),
                            child: const Text('Cancel'),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    LinearProgressIndicator(value: progress.fraction),
                    if (progress.currentFileName != null && !progress.isDone) ...[
                      const SizedBox(height: 8),
                      Text(
                        progress.currentFileName!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                    const SizedBox(height: 12),
                    Text(
                      'Imported: ${progress.importedCount} · Skipped: ${progress.skippedCount} · Errors: ${progress.errors.length}',
                      style: theme.textTheme.bodyMedium,
                    ),
                    if (progress.errors.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      const Divider(),
                      for (final err in progress.errors)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Text(
                            '${err.fileName}: ${err.reason}',
                            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error),
                          ),
                        ),
                    ],
                  ],
                ),
              ),
            ),
          ],
              ],
            ),
            const UrlDownloadPane(),
          ],
        ),
      ),
    );
  }
}
