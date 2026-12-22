import 'dart:io';

import 'package:echo_nest/app/theme.dart';
import 'package:echo_nest/features/library/domain/library_models.dart';
import 'package:flutter/material.dart';

class ArtworkThumbnail extends StatelessWidget {
  const ArtworkThumbnail({
    super.key,
    required this.artworkPath,
    required this.seedId,
    this.size = 48,
    this.borderRadius = 12,
  });

  final String? artworkPath;
  final int seedId;
  final double size;
  final double borderRadius;

  static const List<Color> _palette = [
    EchoColors.coral,
    EchoColors.mint,
    EchoColors.lavender,
  ];

  @override
  Widget build(BuildContext context) {
    final fallbackColor = _palette[seedId.abs() % _palette.length];
    final hasFile = artworkPath != null && File(artworkPath!).existsSync();

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: SizedBox(
        width: size,
        height: size,
        child: hasFile
            ? Image.file(
                File(artworkPath!),
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => _placeholder(fallbackColor),
              )
            : _placeholder(fallbackColor),
      ),
    );
  }

  Widget _placeholder(Color color) {
    return Container(
      color: color.withValues(alpha: 0.88),
      alignment: Alignment.center,
      child: Icon(
        Icons.music_note_rounded,
        color: EchoColors.darkBackground,
        size: size * 0.45,
      ),
    );
  }
}

class SongTile extends StatelessWidget {
  const SongTile({
    super.key,
    required this.song,
    required this.onTap,
    this.isPlaying = false,
    this.onToggleFavorite,
    this.onAddToQueue,
    this.onAddToPlaylist,
    this.onEditMetadata,
    this.onDelete,
  });

  final SongView song;
  final VoidCallback onTap;
  final bool isPlaying;
  final VoidCallback? onToggleFavorite;
  final VoidCallback? onAddToQueue;
  final VoidCallback? onAddToPlaylist;
  final VoidCallback? onEditMetadata;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final subtitleParts = <String>[
      song.displayArtist,
      if (song.genres.isNotEmpty) song.genres.first,
      if (song.song.language != null && song.song.language!.isNotEmpty) song.song.language!,
    ];

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      onTap: onTap,
      leading: ArtworkThumbnail(
        artworkPath: song.artworkPath,
        seedId: song.id,
      ),
      title: Text(
        song.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.titleMedium?.copyWith(
          fontWeight: isPlaying ? FontWeight.w700 : FontWeight.w500,
          color: song.isMissing
              ? theme.colorScheme.error
              : isPlaying
                  ? theme.colorScheme.primary
                  : null,
        ),
      ),
      subtitle: Text(
        song.isMissing ? 'Missing file · ${subtitleParts.join(' · ')}' : subtitleParts.join(' · '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.bodySmall?.copyWith(
          color: song.isMissing ? theme.colorScheme.error : theme.colorScheme.onSurfaceVariant,
        ),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (onToggleFavorite != null)
            IconButton(
              tooltip: song.isFavorite ? 'Remove from favorites' : 'Add to favorites',
              icon: Icon(
                song.isFavorite ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                color: song.isFavorite ? EchoColors.coral : theme.colorScheme.onSurfaceVariant,
              ),
              onPressed: onToggleFavorite,
            ),
          if (onAddToQueue != null ||
              onAddToPlaylist != null ||
              onEditMetadata != null ||
              onDelete != null)
            PopupMenuButton<String>(
              onSelected: (value) {
                switch (value) {
                  case 'queue':
                    onAddToQueue?.call();
                  case 'playlist':
                    onAddToPlaylist?.call();
                  case 'edit':
                    onEditMetadata?.call();
                  case 'delete':
                    onDelete?.call();
                }
              },
              itemBuilder: (context) => [
                if (onAddToQueue != null)
                  const PopupMenuItem(value: 'queue', child: Text('Add to queue')),
                if (onAddToPlaylist != null)
                  const PopupMenuItem(value: 'playlist', child: Text('Add to playlist')),
                if (onEditMetadata != null)
                  const PopupMenuItem(value: 'edit', child: Text('Edit metadata')),
                if (onDelete != null)
                  const PopupMenuItem(value: 'delete', child: Text('Remove from library')),
              ],
            ),
        ],
      ),
    );
  }
}

