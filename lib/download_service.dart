import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'models.dart';
import 'native_bridge.dart';

class ActiveDownload {
  const ActiveDownload({
    required this.meta,
    required this.receivedBytes,
    required this.totalBytes,
  });

  final DownloadedEpisode meta;
  final int receivedBytes;
  final int totalBytes;

  double? get progress =>
      totalBytes > 0 ? (receivedBytes / totalBytes).clamp(0.0, 1.0) : null;

  String get progressLabel {
    final recMb = (receivedBytes / (1024 * 1024)).toStringAsFixed(1);
    if (totalBytes > 0) {
      final totMb = (totalBytes / (1024 * 1024)).toStringAsFixed(1);
      final pct = ((receivedBytes / totalBytes) * 100).clamp(0, 100).round();
      return '$pct% · $recMb / $totMb MB';
    }
    return '$recMb MB downloaded';
  }
}

/// Manages strictly app-private offline episodes stored in Android `filesDir/private_downloads/`.
/// Downloaded files never appear in Gallery, Downloads folder, or any external file manager.
class DownloadService extends ChangeNotifier {
  DownloadService._() {
    NativeBridge.addDownloadListener(_onNativeEvent);
  }

  static final DownloadService instance = DownloadService._();

  static const String _prefsKey = 'anistream_private_downloads_v1';
  static const List<String> _unsupportedEmbedHosts = [
    'abyssplayer.com',
    'mobomark2021.com',
    'short.ink',
    'short.icu',
    'drive.google.com',
    'dood',
    'streamtape',
    'filemoon',
    'mega.nz',
    'streamwish',
  ];

  final List<DownloadedEpisode> _downloads = [];
  final Map<String, ActiveDownload> _active = {};
  final List<void Function(String message, {bool isError})> _toasts = [];
  bool _initialized = false;

  List<DownloadedEpisode> get downloads => List.unmodifiable(_downloads);
  List<ActiveDownload> get activeDownloads => List.unmodifiable(_active.values);
  int get totalCount => _downloads.length;
  int get totalBytes => _downloads.fold<int>(0, (sum, e) => sum + e.sizeBytes);

  String get formattedTotalSize {
    final bytes = totalBytes;
    if (bytes <= 0) return '0 MB';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(0)} KB';
    }
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  void addFeedbackListener(void Function(String message, {bool isError}) cb) {
    if (!_toasts.contains(cb)) _toasts.add(cb);
  }

  void removeFeedbackListener(void Function(String message, {bool isError}) cb) {
    _toasts.remove(cb);
  }

  void _emitFeedback(String msg, {bool isError = false}) {
    for (final cb in List.of(_toasts)) {
      cb(msg, isError: isError);
    }
  }

  static String buildEpisodeId({
    required String animeId,
    required int seasonNumber,
    required int episodeNumber,
  }) {
    final clean = animeId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    return '${clean}_s${seasonNumber}_ep$episodeNumber';
  }

  static bool isSupportedDirectUrl(String url) {
    final lower = url.trim().toLowerCase();
    if (!lower.startsWith('https://') && !lower.startsWith('http://')) {
      return false;
    }
    if (_unsupportedEmbedHosts.any(lower.contains)) return false;
    if (lower.endsWith('.m3u8') ||
        lower.contains('.m3u8?') ||
        lower.endsWith('.mpd') ||
        lower.contains('.mpd?')) {
      return false;
    }
    return true;
  }

  static String guessExtension(String url) {
    final lower = url.toLowerCase();
    if (lower.contains('.mkv')) return 'mkv';
    if (lower.contains('.webm')) return 'webm';
    return 'mp4';
  }

  Future<void> init({bool forceReconcile = false}) async {
    if (_initialized && !forceReconcile) return;
    _initialized = true;

    final raw = await NativeBridge.readPref(_prefsKey);
    final loaded = <DownloadedEpisode>[];
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          loaded.addAll(
            decoded
                .whereType<Map<String, dynamic>>()
                .map(DownloadedEpisode.fromJson),
          );
        }
      } catch (_) {}
    }

    // Reconcile against actual files in private app storage.
    final diskFiles = await NativeBridge.listPrivateFiles();
    _downloads.clear();
    bool changed = false;
    for (final item in loaded) {
      if (diskFiles.isEmpty && !forceReconcile) {
        // In non-Android/unit-test environments listPrivateFiles returns empty.
        if (defaultTargetPlatform != TargetPlatform.android) {
          _downloads.add(item);
        } else {
          changed = true;
        }
      } else if (diskFiles.containsKey(item.filePath)) {
        final realSize = diskFiles[item.filePath]!;
        _downloads.add(item.copyWith(sizeBytes: realSize));
        if (realSize != item.sizeBytes) changed = true;
      } else {
        changed = true;
      }
    }
    if (changed) {
      await _persist();
    }
    notifyListeners();
  }

  Future<void> _persist() async {
    await NativeBridge.writePref(
      _prefsKey,
      jsonEncode(_downloads.map((e) => e.toJson()).toList()),
    );
  }

  DownloadedEpisode? findForEpisode({
    required String animeId,
    required int seasonNumber,
    required int episodeNumber,
  }) {
    final id = buildEpisodeId(
      animeId: animeId,
      seasonNumber: seasonNumber,
      episodeNumber: episodeNumber,
    );
    for (final item in _downloads) {
      if (item.id == id) return item;
    }
    return null;
  }

  ActiveDownload? activeForEpisode({
    required String animeId,
    required int seasonNumber,
    required int episodeNumber,
  }) {
    final id = buildEpisodeId(
      animeId: animeId,
      seasonNumber: seasonNumber,
      episodeNumber: episodeNumber,
    );
    return _active[id];
  }

  Future<String?> startDownload({
    required AnimeItem anime,
    required EpisodeGroup episode,
    required EpisodeSource source,
    bool isFanDub = false,
  }) async {
    await init();
    final id = buildEpisodeId(
      animeId: anime.animeId,
      seasonNumber: episode.seasonNumber,
      episodeNumber: episode.episodeNumber,
    );

    if (_active.containsKey(id)) {
      return 'This episode is already downloading.';
    }

    final url = source.downloadUrl.isNotEmpty
        ? source.downloadUrl.trim()
        : source.streamUrl.trim();
    if (!isSupportedDirectUrl(url)) {
      return 'This server does not support private offline download. Try a direct MP4/MKV server.';
    }

    final ext = guessExtension(url);
    final fileName = '$id.$ext';
    final meta = DownloadedEpisode(
      id: id,
      animeId: anime.animeId,
      title: anime.title,
      thumbnailUrl: anime.thumbnailUrl,
      episodeNumber: episode.episodeNumber,
      seasonNumber: episode.seasonNumber,
      episodeTitle: episode.title,
      language: source.language.isNotEmpty ? source.language : anime.language,
      quality: source.quality,
      fileName: fileName,
      filePath: '',
      sizeBytes: 0,
      downloadedAt: DateTime.now().toIso8601String(),
      isFanDub: isFanDub,
      sourceUrl: url,
    );

    _active[id] = ActiveDownload(meta: meta, receivedBytes: 0, totalBytes: -1);
    notifyListeners();

    try {
      final path = await NativeBridge.downloadEpisodePrivate(
        id: id,
        url: url,
        fileName: fileName,
      );
      if (path.isNotEmpty && _active.containsKey(id)) {
        _active[id] = ActiveDownload(
          meta: DownloadedEpisode(
            id: meta.id,
            animeId: meta.animeId,
            title: meta.title,
            thumbnailUrl: meta.thumbnailUrl,
            episodeNumber: meta.episodeNumber,
            seasonNumber: meta.seasonNumber,
            episodeTitle: meta.episodeTitle,
            language: meta.language,
            quality: meta.quality,
            fileName: meta.fileName,
            filePath: path,
            sizeBytes: 0,
            downloadedAt: meta.downloadedAt,
            isFanDub: meta.isFanDub,
            sourceUrl: meta.sourceUrl,
          ),
          receivedBytes: 0,
          totalBytes: -1,
        );
        notifyListeners();
      }
      return null;
    } catch (e) {
      _active.remove(id);
      notifyListeners();
      return e.toString();
    }
  }

  Future<void> cancelDownload(String id) async {
    await NativeBridge.cancelPrivateDownload(id);
    _active.remove(id);
    notifyListeners();
  }

  Future<void> deleteDownload(String id) async {
    final idx = _downloads.indexWhere((e) => e.id == id);
    if (idx == -1) return;
    final removed = _downloads.removeAt(idx);
    await NativeBridge.deletePrivateFile(removed.filePath);
    await _persist();
    notifyListeners();
  }

  Future<void> deleteAll() async {
    for (final item in _downloads) {
      await NativeBridge.deletePrivateFile(item.filePath);
    }
    _downloads.clear();
    await _persist();
    notifyListeners();
  }

  void _onNativeEvent(NativeDownloadEvent event) {
    final current = _active[event.id];
    if (current == null) return;

    if (event.status == 'downloading') {
      _active[event.id] = ActiveDownload(
        meta: current.meta,
        receivedBytes: event.receivedBytes,
        totalBytes: event.totalBytes,
      );
      notifyListeners();
      return;
    }

    _active.remove(event.id);
    if (event.status == 'completed') {
      final done = DownloadedEpisode(
        id: current.meta.id,
        animeId: current.meta.animeId,
        title: current.meta.title,
        thumbnailUrl: current.meta.thumbnailUrl,
        episodeNumber: current.meta.episodeNumber,
        seasonNumber: current.meta.seasonNumber,
        episodeTitle: current.meta.episodeTitle,
        language: current.meta.language,
        quality: current.meta.quality,
        fileName: current.meta.fileName,
        filePath: event.filePath.isNotEmpty
            ? event.filePath
            : current.meta.filePath,
        sizeBytes: event.totalBytes > 0 ? event.totalBytes : event.receivedBytes,
        downloadedAt: DateTime.now().toIso8601String(),
        isFanDub: current.meta.isFanDub,
        sourceUrl: current.meta.sourceUrl,
      );
      _downloads.removeWhere((e) => e.id == done.id);
      _downloads.insert(0, done);
      _persist();
      _emitFeedback(
        'Saved privately: ${done.title} (${done.seasonEpisodeLabel})',
      );
    } else if (event.status == 'failed') {
      _emitFeedback(
        event.error ?? 'Episode download failed.',
        isError: true,
      );
    } else if (event.status == 'cancelled') {
      _emitFeedback('Download cancelled.');
    }
    notifyListeners();
  }
}
