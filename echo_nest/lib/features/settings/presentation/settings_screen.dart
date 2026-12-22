import 'dart:io';

import 'package:echo_nest/app/widgets/echo_nest_logo.dart';
import 'package:echo_nest/core/files/private_storage_service.dart';
import 'package:echo_nest/core/providers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  StorageUsageReport? _usage;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _refreshStorage();
  }

  Future<void> _refreshStorage() async {
    final report = await ref.read(privateStorageProvider).getStorageUsage();
    if (mounted) setState(() => _usage = report);
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  Future<void> _exportBackup() async {
    setState(() => _busy = true);
    try {
      final file = await ref.read(backupServiceProvider).exportBackup();
      await _refreshStorage();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Unencrypted backup saved: ${file.path}')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Backup failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restoreBackup() async {
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['zip'],
    );
    final path = picked.isNotEmpty ? picked.single.path : null;
    if (path == null) return;

    setState(() => _busy = true);
    try {
      final service = ref.read(backupServiceProvider);
      final preview = await service.inspectBackup(File(path));
      if (!mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Restore backup?'),
          content: Text(
            'Archive v${preview.formatVersion} (${preview.songCount} songs, ${preview.playlistCount} playlists). Existing tracks with matching hashes will be preserved.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Restore')),
          ],
        ),
      );
      if (confirmed == true) {
        final count = await service.restoreBackup(File(path));
        await _refreshStorage();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Restored $count new tracks.')),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Restore failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeModeProvider);
    final recordHistory = ref.watch(recordHistoryProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Private storage', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  if (_usage == null)
                    const Text('Calculating...')
                  else ...[
                    Text('Audio (${_usage!.audioFileCount} files): ${_formatBytes(_usage!.audioBytes)}'),
                    Text('Artwork (${_usage!.artworkFileCount} files): ${_formatBytes(_usage!.artworkBytes)}'),
                    Text('Backups: ${_formatBytes(_usage!.backupBytes)}'),
                    const SizedBox(height: 4),
                    Text(
                      'Total: ${_formatBytes(_usage!.totalBytes)}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Text(
                    'Note: Uninstalling the app removes app-private data unless you export a backup first.',
                    style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.archive_rounded),
                  title: const Text('Export local backup (ZIP)'),
                  subtitle: const Text('Unencrypted archive of audio, artwork, metadata, and playlists'),
                  enabled: !_busy,
                  onTap: _exportBackup,
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.unarchive_rounded),
                  title: const Text('Restore from backup'),
                  subtitle: const Text('Validates checksums and merges by content hash'),
                  enabled: !_busy,
                  onTap: _restoreBackup,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.palette_rounded),
                  title: const Text('Theme'),
                  trailing: DropdownButton<ThemeMode>(
                    value: themeMode,
                    underline: const SizedBox.shrink(),
                    onChanged: (mode) {
                      if (mode != null) {
                        ref.read(themeModeProvider.notifier).setThemeMode(mode);
                      }
                    },
                    items: const [
                      DropdownMenuItem(value: ThemeMode.dark, child: Text('Dark')),
                      DropdownMenuItem(value: ThemeMode.light, child: Text('Light')),
                      DropdownMenuItem(value: ThemeMode.system, child: Text('System')),
                    ],
                  ),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  secondary: const Icon(Icons.history_rounded),
                  title: const Text('Record listening history'),
                  value: recordHistory,
                  onChanged: (v) => ref.read(recordHistoryProvider.notifier).toggle(v),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.delete_sweep_rounded),
                  title: const Text('Clear listening history'),
                  onTap: () async {
                    await ref.read(libraryRepositoryProvider).clearListeningHistory();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Listening history cleared.')),
                      );
                    }
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const Center(
            child: Column(
              children: [
                EchoNestLogo(size: 40),
                SizedBox(height: 6),
                Text('Echo Nest · v1.0.0', style: TextStyle(fontWeight: FontWeight.w600)),
                Text('Your music, at home.'),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
