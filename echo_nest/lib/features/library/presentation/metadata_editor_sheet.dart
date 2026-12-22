import 'package:echo_nest/core/providers.dart';
import 'package:echo_nest/features/library/domain/library_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class MetadataEditorSheet extends ConsumerStatefulWidget {
  const MetadataEditorSheet({super.key, required this.song});

  final SongView song;

  @override
  ConsumerState<MetadataEditorSheet> createState() => _MetadataEditorSheetState();
}

class _MetadataEditorSheetState extends ConsumerState<MetadataEditorSheet> {
  late final TextEditingController _titleController;
  late final TextEditingController _artistController;
  late final TextEditingController _albumController;
  late final TextEditingController _languageController;
  late final TextEditingController _genresController;
  late final TextEditingController _moodsController;
  late final TextEditingController _tagsController;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.song.title);
    _artistController = TextEditingController(text: widget.song.artistName ?? '');
    _albumController = TextEditingController(text: widget.song.albumTitle ?? '');
    _languageController = TextEditingController(text: widget.song.song.language ?? '');
    _genresController = TextEditingController(text: widget.song.genres.join(', '));
    _moodsController = TextEditingController(text: widget.song.moods.join(', '));
    _tagsController = TextEditingController(text: widget.song.customTags.join(', '));
  }

  @override
  void dispose() {
    _titleController.dispose();
    _artistController.dispose();
    _albumController.dispose();
    _languageController.dispose();
    _genresController.dispose();
    _moodsController.dispose();
    _tagsController.dispose();
    super.dispose();
  }

  List<String> _splitCsv(String input) {
    return input.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
  }

  Future<void> _save() async {
    if (_titleController.text.trim().isEmpty) return;
    setState(() => _saving = true);
    await ref.read(libraryRepositoryProvider).updateMetadata(
          widget.song.id,
          SongMetadataUpdate(
            title: _titleController.text,
            artistName: _artistController.text,
            albumTitle: _albumController.text,
            language: _languageController.text,
            genres: _splitCsv(_genresController.text),
            moods: _splitCsv(_moodsController.text),
            customTags: _splitCsv(_tagsController.text),
          ),
        );
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        20,
        20,
        MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Edit metadata', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 16),
            TextField(
              controller: _titleController,
              decoration: const InputDecoration(labelText: 'Title'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _artistController,
              decoration: const InputDecoration(labelText: 'Artist'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _albumController,
              decoration: const InputDecoration(labelText: 'Album'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _languageController,
              decoration: const InputDecoration(labelText: 'Language (e.g. Bangla, English)'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _genresController,
              decoration: const InputDecoration(labelText: 'Genres (comma-separated)'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _moodsController,
              decoration: const InputDecoration(labelText: 'Moods (comma-separated)'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _tagsController,
              decoration: const InputDecoration(labelText: 'Custom tags (comma-separated)'),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _saving ? null : _save,
                child: Text(_saving ? 'Saving...' : 'Save changes'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

