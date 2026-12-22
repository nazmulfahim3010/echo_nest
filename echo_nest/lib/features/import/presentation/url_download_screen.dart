import 'dart:io';

import 'package:echo_nest/app/theme.dart';
import 'package:echo_nest/core/database/app_database.dart';
import 'package:echo_nest/core/providers.dart';
import 'package:echo_nest/features/import/data/import_service.dart';
import 'package:echo_nest/features/import/data/url_download_service.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class UrlDownloadScreen extends StatelessWidget {
  const UrlDownloadScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Download & customize')),
      body: const UrlDownloadPane(),
    );
  }
}

class UrlDownloadPane extends ConsumerStatefulWidget {
  const UrlDownloadPane({super.key});

  @override
  ConsumerState<UrlDownloadPane> createState() => _UrlDownloadPaneState();
}

class _UrlDownloadPaneState extends ConsumerState<UrlDownloadPane> {
  final _urlController = TextEditingController();
  final _serverController = TextEditingController(
    text: UrlDownloadService.defaultCompanionUrl,
  );
  final _titleController = TextEditingController();
  final _artistController = TextEditingController();
  final _albumController = TextEditingController();
  final _languageController = TextEditingController();
  final _genresController = TextEditingController();
  final _moodsController = TextEditingController();
  final _tagsController = TextEditingController();

  String _format = 'mp3';
  String _quality = '192';
  int _durationSeconds = 0;
  Uint8List? _artworkBytes;

  bool _fetchingInfo = false;
  bool _downloading = false;
  bool? _serverHealthy;
  int _receivedBytes = 0;
  int? _totalBytes;
  String? _statusMessage;
  String? _errorMessage;
  DownloadCancelToken? _cancelToken;

  @override
  void initState() {
    super.initState();
    _loadSavedServerUrl();
  }

  Future<void> _loadSavedServerUrl() async {
    final saved = await ref.read(privateStorageProvider).loadCompanionServerUrl();
    if (saved != null && mounted) {
      _serverController.text = saved;
    }
  }

  Future<void> _persistServerUrl() async {
    final url = _serverController.text.trim();
    if (url.isNotEmpty) {
      await ref.read(privateStorageProvider).saveCompanionServerUrl(url);
    }
  }

  @override
  void dispose() {
    _urlController.dispose();
    _serverController.dispose();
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

  Future<void> _checkServer() async {
    await _persistServerUrl();
    setState(() {
      _serverHealthy = null;
      _errorMessage = null;
    });
    final ok = await ref
        .read(urlDownloadServiceProvider)
        .checkCompanionHealth(_serverController.text);
    if (!mounted) return;
    setState(() => _serverHealthy = ok);
  }

  Future<void> _fetchInfo() async {
    final url = _urlController.text.trim();
    if (url.isEmpty) {
      setState(() => _errorMessage = 'Paste a media or audio URL first.');
      return;
    }
    setState(() {
      _fetchingInfo = true;
      _errorMessage = null;
      _statusMessage = null;
    });

    try {
      await _persistServerUrl();
      final service = ref.read(urlDownloadServiceProvider);
      final info = await service.fetchMediaInfo(
        mediaUrl: url,
        companionServerUrl: _serverController.text,
      );

      Uint8List? thumbBytes;
      if (info.thumbnailUrl != null) {
        thumbBytes = await service.fetchImageBytes(info.thumbnailUrl!);
      }

      if (!mounted) return;
      setState(() {
        _titleController.text = info.title;
        if (info.artist != null) _artistController.text = info.artist!;
        if (info.album != null) _albumController.text = info.album!;
        _durationSeconds = info.durationSeconds;
        if (thumbBytes != null && thumbBytes.isNotEmpty) {
          _artworkBytes = thumbBytes;
        }
        _statusMessage = info.isDirectAudio
            ? 'Direct audio URL detected. Customize metadata and tap Download.'
            : 'Metadata loaded. Customize fields below before saving.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = e.toString());
    } finally {
      if (mounted) {
        setState(() => _fetchingInfo = false);
      }
    }
  }

  Future<void> _pickArtwork() async {
    final files = await FilePicker.pickFiles(type: FileType.image);
    final path = files.isNotEmpty ? files.first.path : null;
    if (path == null) return;
    final bytes = await File(path).readAsBytes();
    if (!mounted) return;
    setState(() => _artworkBytes = bytes);
  }

  Future<void> _pasteUrl() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim();
    if (text == null || text.isEmpty) return;
    setState(() {
      _urlController.text = text;
      _errorMessage = null;
    });
  }

  Future<void> _downloadAndSave() async {
    final url = _urlController.text.trim();
    if (url.isEmpty) {
      setState(() => _errorMessage = 'Paste a media or audio URL first.');
      return;
    }

    final token = DownloadCancelToken();
    setState(() {
      _downloading = true;
      _cancelToken = token;
      _receivedBytes = 0;
      _totalBytes = null;
      _errorMessage = null;
      _statusMessage = 'Preparing download...';
    });

    try {
      await _persistServerUrl();
      final service = ref.read(urlDownloadServiceProvider);

      // Auto-fetch title, artist, and thumbnail if user tapped Download directly.
      if (_titleController.text.trim().isEmpty) {
        try {
          final info = await service.fetchMediaInfo(
            mediaUrl: url,
            companionServerUrl: _serverController.text,
          );
          Uint8List? thumbBytes = _artworkBytes;
          if (thumbBytes == null && info.thumbnailUrl != null) {
            thumbBytes = await service.fetchImageBytes(info.thumbnailUrl!);
          }
          if (mounted) {
            setState(() {
              _titleController.text = info.title;
              if (_artistController.text.trim().isEmpty && info.artist != null) {
                _artistController.text = info.artist!;
              }
              if (_albumController.text.trim().isEmpty && info.album != null) {
                _albumController.text = info.album!;
              }
              if (_durationSeconds == 0) {
                _durationSeconds = info.durationSeconds;
              }
              _artworkBytes ??= thumbBytes;
            });
          }
        } catch (_) {
          // Proceed with download even if optional metadata lookup fails.
        }
      }

      if (!mounted) return;
      setState(() => _statusMessage = 'Downloading audio...');
      final override = ImportMetadataOverride(
        title: _titleController.text.trim().isEmpty ? null : _titleController.text.trim(),
        artistName: _artistController.text.trim(),
        albumTitle: _albumController.text.trim(),
        language: _languageController.text.trim(),
        genres: _splitCsv(_genresController.text),
        moods: _splitCsv(_moodsController.text),
        customTags: _splitCsv(_tagsController.text),
        artworkBytes: _artworkBytes,
        durationMs: _durationSeconds > 0 ? _durationSeconds * 1000 : null,
        metadataSource: 'user',
      );

      final songId = await service.downloadAndImport(
        mediaUrl: url,
        companionServerUrl: _serverController.text,
        format: _format,
        quality: _quality,
        metadataOverride: override,
        onDuplicate: _promptDuplicate,
        cancelToken: token,
        onProgress: (received, total) {
          if (!mounted) return;
          setState(() {
            _receivedBytes = received;
            _totalBytes = total;
          });
        },
      );

      if (!mounted) return;
      if (songId == null) {
        setState(() => _statusMessage = 'Skipped duplicate track.');
      } else {
        setState(() => _statusMessage = 'Saved to your private offline library!');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Saved "${_titleController.text.trim().isEmpty ? 'Track' : _titleController.text.trim()}" to Echo Nest'),
            action: SnackBarAction(
              label: 'Library',
              onPressed: () => context.go('/library'),
            ),
          ),
        );
      }
    } on DownloadCancelledException {
      if (!mounted) return;
      setState(() => _statusMessage = 'Download cancelled.');
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString();
        _statusMessage = null;
      });
    } finally {
      if (mounted) {
        setState(() {
          _downloading = false;
          _cancelToken = null;
        });
      }
    }
  }

  Future<DuplicateResolution> _promptDuplicate(String fileName, Song existing) async {
    final choice = await showDialog<DuplicateResolution>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('Duplicate audio detected'),
        content: Text(
          'This audio matches "${existing.title}" already in your private library. What would you like to do?',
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

  String _formatBytes(int bytes) {
    final mb = bytes / (1024 * 1024);
    return '${mb.toStringAsFixed(2)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final busy = _fetchingInfo || _downloading;

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Audio or Media URL',
                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _urlController,
                    enabled: !busy,
                    decoration: InputDecoration(
                      hintText: 'https://www.youtube.com/watch?v=... or direct .mp3 URL',
                      prefixIcon: const Icon(Icons.link_rounded),
                      suffixIcon: IconButton(
                        tooltip: 'Paste URL',
                        icon: const Icon(Icons.content_paste_rounded),
                        onPressed: busy ? null : _pasteUrl,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: _format,
                          decoration: const InputDecoration(labelText: 'Format'),
                          items: const [
                            DropdownMenuItem(value: 'mp3', child: Text('MP3')),
                            DropdownMenuItem(value: 'm4a', child: Text('M4A')),
                          ],
                          onChanged: busy
                              ? null
                              : (v) {
                                  if (v != null) setState(() => _format = v);
                                },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: _quality,
                          decoration: const InputDecoration(labelText: 'Quality'),
                          items: const [
                            DropdownMenuItem(value: '128', child: Text('128 kbps')),
                            DropdownMenuItem(value: '192', child: Text('192 kbps')),
                            DropdownMenuItem(value: '256', child: Text('256 kbps')),
                            DropdownMenuItem(value: '320', child: Text('320 kbps')),
                          ],
                          onChanged: busy || _format != 'mp3'
                              ? null
                              : (v) {
                                  if (v != null) setState(() => _quality = v);
                                },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.tonalIcon(
                      onPressed: busy ? null : _fetchInfo,
                      icon: _fetchingInfo
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.manage_search_rounded),
                      label: Text(_fetchingInfo ? 'Fetching info...' : 'Fetch metadata'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          ExpansionTile(
            title: const Text('Companion server'),
            subtitle: Text(
              _serverHealthy == null
                  ? _serverController.text
                  : (_serverHealthy! ? 'Connected' : 'Unreachable'),
              style: TextStyle(
                color: _serverHealthy == null
                    ? theme.colorScheme.onSurfaceVariant
                    : (_serverHealthy! ? EchoColors.mint : theme.colorScheme.error),
              ),
            ),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _serverController,
                        enabled: !busy,
                        decoration: const InputDecoration(
                          labelText: 'Server URL (Flask / yt-dlp)',
                          hintText: 'http://127.0.0.1:10000',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton(
                      onPressed: busy ? null : _checkServer,
                      child: const Text('Test'),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Customize metadata',
                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          width: 72,
                          height: 72,
                          color: theme.colorScheme.surfaceContainerHighest,
                          child: _artworkBytes != null
                              ? Image.memory(_artworkBytes!, fit: BoxFit.cover)
                              : const Icon(Icons.music_note_rounded, size: 32),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            OutlinedButton.icon(
                              onPressed: busy ? null : _pickArtwork,
                              icon: const Icon(Icons.image_outlined, size: 18),
                              label: const Text('Pick cover'),
                            ),
                            if (_artworkBytes != null)
                              TextButton(
                                onPressed: busy ? null : () => setState(() => _artworkBytes = null),
                                child: const Text('Clear'),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _titleController,
                    enabled: !busy,
                    decoration: const InputDecoration(labelText: 'Title'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _artistController,
                    enabled: !busy,
                    decoration: const InputDecoration(labelText: 'Artist'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _albumController,
                    enabled: !busy,
                    decoration: const InputDecoration(labelText: 'Album'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _languageController,
                    enabled: !busy,
                    decoration: const InputDecoration(labelText: 'Language (e.g. Bangla, English)'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _genresController,
                    enabled: !busy,
                    decoration: const InputDecoration(labelText: 'Genres (comma-separated)'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _moodsController,
                    enabled: !busy,
                    decoration: const InputDecoration(labelText: 'Moods (comma-separated)'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _tagsController,
                    enabled: !busy,
                    decoration: const InputDecoration(labelText: 'Custom tags (comma-separated)'),
                  ),
                ],
              ),
            ),
          ),
          if (_downloading) ...[
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          _totalBytes != null
                              ? 'Downloading ${_formatBytes(_receivedBytes)} / ${_formatBytes(_totalBytes!)}'
                              : 'Downloading ${_formatBytes(_receivedBytes)}...',
                          style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                        ),
                        TextButton(
                          onPressed: () => _cancelToken?.cancel(),
                          child: const Text('Cancel'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    LinearProgressIndicator(
                      value: _totalBytes != null && _totalBytes! > 0
                          ? _receivedBytes / _totalBytes!
                          : null,
                    ),
                  ],
                ),
              ),
            ),
          ],
          if (_statusMessage != null) ...[
            const SizedBox(height: 12),
            Text(
              _statusMessage!,
              style: theme.textTheme.bodyMedium?.copyWith(color: EchoColors.mint),
            ),
          ],
          if (_errorMessage != null) ...[
            const SizedBox(height: 12),
            Text(
              _errorMessage!,
              style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.error),
            ),
          ],
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: EchoColors.coral,
                foregroundColor: EchoColors.darkBackground,
                padding: const EdgeInsets.symmetric(vertical: 15),
              ),
              onPressed: busy ? null : _downloadAndSave,
              icon: const Icon(Icons.download_for_offline_rounded),
              label: const Text(
                'Download & Save to Library',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
      ],
    );
  }
}
