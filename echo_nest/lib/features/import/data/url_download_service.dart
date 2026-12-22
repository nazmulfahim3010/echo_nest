import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:echo_nest/core/files/private_storage_service.dart';
import 'package:echo_nest/features/import/data/import_service.dart';
import 'package:path/path.dart' as p;

class UrlMediaInfo {
  const UrlMediaInfo({
    required this.title,
    this.artist,
    this.album,
    this.durationSeconds = 0,
    this.thumbnailUrl,
    this.isDirectAudio = false,
  });

  final String title;
  final String? artist;
  final String? album;
  final int durationSeconds;
  final String? thumbnailUrl;
  final bool isDirectAudio;
}

class DownloadCancelToken {
  bool _cancelled = false;
  bool get isCancelled => _cancelled;
  void cancel() => _cancelled = true;
}

class UrlDownloadService {
  UrlDownloadService(
    this._storage,
    this._importService, {
    HttpClient Function()? httpClientFactory,
  }) : _httpClientFactory = httpClientFactory ?? _defaultClient;

  final PrivateStorageService _storage;
  final ImportService _importService;
  final HttpClient Function() _httpClientFactory;

  static const String defaultCompanionUrl = 'http://127.0.0.1:10000';
  static const String _userAgent = 'EchoNest/1.0 (Flutter)';

  static final RegExp _youtubePattern = RegExp(
    r'^(?:https?://)?(?:www\.|m\.)?'
    r'(?:youtube\.com/(?:watch\?(?:.*&)?v=|shorts/|embed/)|youtu\.be/)'
    r'([A-Za-z0-9_-]{11})(?:[&#?/].*)?$',
  );

  static HttpClient _defaultClient() {
    final client = HttpClient();
    client.connectionTimeout = const Duration(seconds: 15);
    return client;
  }

  /// Returns true if [url] points directly to a supported audio file extension.
  bool isDirectAudioUrl(String url) {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || !uri.hasScheme) return false;
    return _storage.isSupportedExtension(uri.path);
  }

  /// Checks whether a companion server's `/healthz` endpoint responds with 200.
  Future<bool> checkCompanionHealth(String serverBaseUrl) async {
    final base = _normalizeBaseUrl(serverBaseUrl);
    if (base == null) return false;
    final client = _httpClientFactory();
    try {
      final req = await client.getUrl(base.resolve('/healthz'));
      req.headers.set(HttpHeaders.userAgentHeader, _userAgent);
      final resp = await req.close().timeout(const Duration(seconds: 6));
      await resp.drain<void>();
      return resp.statusCode == 200;
    } catch (_) {
      return false;
    } finally {
      client.close(force: true);
    }
  }

  /// Fetches metadata for [mediaUrl] from either direct URL inspection or
  /// the companion server's `POST /info` endpoint, enriched by YouTube oEmbed when helpful.
  Future<UrlMediaInfo> fetchMediaInfo({
    required String mediaUrl,
    String? companionServerUrl,
  }) async {
    final trimmed = mediaUrl.trim();
    final uri = Uri.tryParse(trimmed);
    if (uri == null || !(uri.isScheme('http') || uri.isScheme('https'))) {
      throw const FormatException('Enter a valid http:// or https:// URL.');
    }

    if (isDirectAudioUrl(trimmed)) {
      final name = p.basenameWithoutExtension(uri.path);
      return UrlMediaInfo(
        title: Uri.decodeComponent(name.isEmpty ? 'Audio Track' : name),
        isDirectAudio: true,
      );
    }

    final base = _normalizeBaseUrl(companionServerUrl ?? '');
    if (base == null) {
      throw const FormatException(
        'Enter a valid companion server URL (e.g. http://127.0.0.1:10000) or paste a direct audio file URL.',
      );
    }

    String? title;
    String? artist;
    String? album;
    int durationSeconds = 0;
    String? thumbnailUrl;

    final client = _httpClientFactory();
    try {
      final req = await client.postUrl(base.resolve('/info'));
      req.headers.set(HttpHeaders.userAgentHeader, _userAgent);
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode({'url': trimmed}));
      final resp = await req.close().timeout(const Duration(seconds: 25));
      final body = await utf8.decodeStream(resp);

      if (resp.statusCode != 200) {
        throw HttpException(_extractError(body, resp.statusCode), uri: base.resolve('/info'));
      }

      final json = jsonDecode(body) as Map<String, dynamic>;
      title = (json['title'] as String?)?.trim();
      artist = (json['artist'] as String?)?.trim();
      album = (json['album'] as String?)?.trim();
      durationSeconds = (json['duration'] as num?)?.toInt() ?? 0;
      thumbnailUrl = (json['thumbnail_url'] as String?)?.trim();
    } finally {
      client.close(force: true);
    }

    // If the companion server (e.g. ruvs-in/youtube-to-mp3-converter) only returned title/duration,
    // enrich artist & thumbnail from YouTube's public oEmbed endpoint when applicable.
    if ((artist == null || artist.isEmpty || thumbnailUrl == null || thumbnailUrl.isEmpty) &&
        _youtubePattern.hasMatch(trimmed)) {
      final oembed = await _tryFetchYoutubeOembed(trimmed);
      if (oembed != null) {
        if ((title == null || title.isEmpty || title == 'download') &&
            (oembed['title'] as String?)?.isNotEmpty == true) {
          title = oembed['title'] as String;
        }
        if (artist == null || artist.isEmpty) {
          artist = (oembed['author_name'] as String?)?.trim();
        }
        if (thumbnailUrl == null || thumbnailUrl.isEmpty) {
          thumbnailUrl = (oembed['thumbnail_url'] as String?)?.trim();
        }
      }
    }

    return UrlMediaInfo(
      title: (title != null && title.isNotEmpty) ? title : 'Downloaded Track',
      artist: artist?.isNotEmpty == true ? artist : null,
      album: album?.isNotEmpty == true ? album : null,
      durationSeconds: durationSeconds,
      thumbnailUrl: thumbnailUrl?.isNotEmpty == true ? thumbnailUrl : null,
    );
  }

  /// Downloads an image from [imageUrl] for cover art preview and storage.
  Future<Uint8List?> fetchImageBytes(String imageUrl) async {
    final uri = Uri.tryParse(imageUrl.trim());
    if (uri == null || !(uri.isScheme('http') || uri.isScheme('https'))) {
      return null;
    }
    final client = _httpClientFactory();
    try {
      final req = await client.getUrl(uri);
      req.headers.set(HttpHeaders.userAgentHeader, _userAgent);
      final resp = await req.close().timeout(const Duration(seconds: 15));
      if (resp.statusCode != 200) return null;
      final builder = BytesBuilder(copy: false);
      await for (final chunk in resp) {
        builder.add(chunk);
      }
      return builder.takeBytes();
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  /// Downloads audio from [mediaUrl] (directly or via [companionServerUrl]),
  /// validates it, applies [metadataOverride], and saves it into Echo Nest's private library.
  /// Returns the imported song ID, or `null` if skipped as duplicate.
  Future<int?> downloadAndImport({
    required String mediaUrl,
    String? companionServerUrl,
    String format = 'mp3',
    String quality = '192',
    ImportMetadataOverride? metadataOverride,
    DuplicatePromptCallback? onDuplicate,
    void Function(int receivedBytes, int? totalBytes)? onProgress,
    DownloadCancelToken? cancelToken,
  }) async {
    final trimmed = mediaUrl.trim();
    final direct = isDirectAudioUrl(trimmed);
    final Uri downloadUri;
    final String fileExt;

    if (direct) {
      downloadUri = Uri.parse(trimmed);
      fileExt = p.extension(downloadUri.path).toLowerCase();
    } else {
      final base = _normalizeBaseUrl(companionServerUrl ?? '');
      if (base == null) {
        throw const FormatException('Companion server URL is required for non-direct media URLs.');
      }
      final streamBase = base.resolve('/stream');
      downloadUri = streamBase.replace(
        queryParameters: {
          'url': trimmed,
          'format': format,
          'quality': quality,
        },
      );
      fileExt = '.$format';
    }

    final tempDir = await _storage.tempImportsDir;
    final tempFile = File(p.join(
      tempDir.path,
      'download_${DateTime.now().microsecondsSinceEpoch}$fileExt',
    ));

    final client = _httpClientFactory();
    IOSink? sink;
    try {
      final req = await client.getUrl(downloadUri);
      req.headers.set(HttpHeaders.userAgentHeader, _userAgent);
      final resp = await req.close().timeout(const Duration(seconds: 60));

      if (resp.statusCode != 200) {
        final errBody = await utf8.decodeStream(resp);
        throw HttpException(_extractError(errBody, resp.statusCode), uri: downloadUri);
      }

      final totalBytes = resp.contentLength > 0 ? resp.contentLength : null;
      var received = 0;
      sink = tempFile.openWrite();

      await for (final chunk in resp) {
        if (cancelToken?.isCancelled == true) {
          throw const DownloadCancelledException();
        }
        sink.add(chunk);
        received += chunk.length;
        onProgress?.call(received, totalBytes);
      }
      await sink.flush();
      await sink.close();
      sink = null;

      return await _importService.importSingleFile(
        tempFile,
        onDuplicate: onDuplicate,
        metadataOverride: metadataOverride,
      );
    } finally {
      await sink?.close();
      client.close(force: true);
      if (await tempFile.exists()) {
        try {
          await tempFile.delete();
        } catch (_) {}
      }
    }
  }

  Future<Map<String, dynamic>?> _tryFetchYoutubeOembed(String youtubeUrl) async {
    final match = _youtubePattern.firstMatch(youtubeUrl);
    if (match == null) return null;
    final watchUrl = 'https://www.youtube.com/watch?v=${match.group(1)}';
    final endpoint = Uri.https('www.youtube.com', '/oembed', {
      'url': watchUrl,
      'format': 'json',
    });
    final client = _httpClientFactory();
    try {
      final req = await client.getUrl(endpoint);
      req.headers.set(HttpHeaders.userAgentHeader, _userAgent);
      final resp = await req.close().timeout(const Duration(seconds: 10));
      if (resp.statusCode != 200) return null;
      final body = await utf8.decodeStream(resp);
      return jsonDecode(body) as Map<String, dynamic>;
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  Uri? _normalizeBaseUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final uri = Uri.tryParse(trimmed);
    if (uri == null || !(uri.isScheme('http') || uri.isScheme('https'))) {
      return null;
    }
    return uri;
  }

  String _extractError(String body, int statusCode) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic> && decoded['error'] is String) {
        return decoded['error'] as String;
      }
    } catch (_) {}
    final trimmed = body.trim();
    if (trimmed.isNotEmpty && trimmed.length < 240) {
      return 'Server error ($statusCode): $trimmed';
    }
    return 'Request failed with HTTP $statusCode';
  }
}

class DownloadCancelledException implements Exception {
  const DownloadCancelledException();

  @override
  String toString() => 'Download cancelled';
}
