import 'package:flutter/services.dart';

class PickedImage {
  const PickedImage({
    required this.name,
    required this.mimeType,
    required this.bytes,
  });

  final String name;
  final String mimeType;
  final Uint8List bytes;

  String get extension {
    final m = RegExp(r'\.([a-z0-9]{1,8})$', caseSensitive: false).firstMatch(name);
    final ext = m?.group(1)?.toLowerCase();
    if (ext != null && ['jpg', 'jpeg', 'png', 'webp', 'gif'].contains(ext)) {
      return ext;
    }
    if (mimeType.contains('png')) return 'png';
    if (mimeType.contains('webp')) return 'webp';
    return 'jpg';
  }
}

class NativeDownloadEvent {
  const NativeDownloadEvent({
    required this.id,
    required this.status,
    required this.receivedBytes,
    required this.totalBytes,
    required this.filePath,
    this.error,
  });

  final String id;
  final String status; // downloading | completed | failed | cancelled
  final int receivedBytes;
  final int totalBytes;
  final String filePath;
  final String? error;
}

class NativeBridge {
  static const MethodChannel _channel = MethodChannel(
    'com.anistream.app/native',
  );

  static bool _handlerInstalled = false;
  static final List<void Function(NativeDownloadEvent event)> _downloadListeners =
      [];
  static final List<void Function(Map<String, dynamic> payload)> _notifTapListeners =
      [];

  static void _ensureHandler() {
    if (_handlerInstalled) return;
    _handlerInstalled = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'downloadProgress' && call.arguments is Map) {
        final map = call.arguments as Map<dynamic, dynamic>;
        final event = NativeDownloadEvent(
          id: (map['id'] ?? '').toString(),
          status: (map['status'] ?? '').toString(),
          receivedBytes: (map['received'] as num?)?.toInt() ?? 0,
          totalBytes: (map['total'] as num?)?.toInt() ?? -1,
          filePath: (map['filePath'] ?? '').toString(),
          error: map['error'] as String?,
        );
        for (final l in List.of(_downloadListeners)) {
          l(event);
        }
      } else if (call.method == 'notificationTapped' && call.arguments is Map) {
        final map = Map<String, dynamic>.from(
          (call.arguments as Map<dynamic, dynamic>).map(
            (k, v) => MapEntry(k.toString(), v),
          ),
        );
        for (final l in List.of(_notifTapListeners)) {
          l(map);
        }
      }
    });
  }

  static void addDownloadListener(
    void Function(NativeDownloadEvent event) listener,
  ) {
    _ensureHandler();
    if (!_downloadListeners.contains(listener)) {
      _downloadListeners.add(listener);
    }
  }

  static void addNotificationTapListener(
    void Function(Map<String, dynamic> payload) listener,
  ) {
    _ensureHandler();
    if (!_notifTapListeners.contains(listener)) {
      _notifTapListeners.add(listener);
    }
  }

  static void removeNotificationTapListener(
    void Function(Map<String, dynamic> payload) listener,
  ) {
    _notifTapListeners.remove(listener);
  }

  static Future<PickedImage?> pickImage() async {
    final res = await _channel.invokeMapMethod<String, dynamic>('pickImage');
    if (res == null) return null;
    final bytes = res['bytes'];
    if (bytes is! Uint8List || bytes.isEmpty) return null;
    return PickedImage(
      name: (res['name'] as String?) ?? 'image.jpg',
      mimeType: (res['mimeType'] as String?) ?? 'image/jpeg',
      bytes: bytes,
    );
  }

  static Future<String?> readPref(String key) async {
    try {
      return await _channel.invokeMethod<String>('readPref', {'key': key});
    } catch (_) {
      return null;
    }
  }

  static Future<void> writePref(String key, String value) async {
    try {
      await _channel.invokeMethod<void>('writePref', {
        'key': key,
        'value': value,
      });
    } catch (_) {}
  }

  static Future<void> removePref(String key) async {
    try {
      await _channel.invokeMethod<void>('removePref', {'key': key});
    } catch (_) {}
  }

  /// Public DownloadManager used exclusively for app update APKs.
  static Future<String> downloadFile({
    required String url,
    required String fileName,
  }) async {
    final res = await _channel.invokeMethod<String>('downloadFile', {
      'url': url,
      'fileName': fileName,
    });
    return res ?? 'enqueued';
  }

  /// Downloads an episode strictly inside AniStream's private internal storage.
  static Future<String> downloadEpisodePrivate({
    required String id,
    required String url,
    required String fileName,
  }) async {
    final path = await _channel.invokeMethod<String>('downloadEpisodePrivate', {
      'id': id,
      'url': url,
      'fileName': fileName,
    });
    return path ?? '';
  }

  static Future<void> cancelPrivateDownload(String id) async {
    try {
      await _channel.invokeMethod<void>('cancelPrivateDownload', {'id': id});
    } catch (_) {}
  }

  static Future<bool> deletePrivateFile(String filePath) async {
    try {
      final res = await _channel.invokeMethod<bool>('deletePrivateFile', {
        'filePath': filePath,
      });
      return res == true;
    } catch (_) {
      return false;
    }
  }

  static Future<Map<String, int>> listPrivateFiles() async {
    try {
      final raw = await _channel.invokeMapMethod<dynamic, dynamic>(
        'listPrivateFiles',
      );
      if (raw == null) return const {};
      final out = <String, int>{};
      raw.forEach((k, v) {
        if (k is String && v is num) {
          out[k] = v.toInt();
        }
      });
      return out;
    } catch (_) {
      return const {};
    }
  }

  static Future<void> openUrl(String url) async {
    try {
      await _channel.invokeMethod<void>('openUrl', {'url': url});
    } catch (_) {}
  }

  static Future<void> setFullscreenMode(bool enabled) async {
    try {
      await _channel.invokeMethod<void>('setFullscreenMode', {
        'enabled': enabled,
      });
    } catch (_) {}
  }

  static Future<String?> getAppVersion() async {
    try {
      return await _channel.invokeMethod<String>('getAppVersion');
    } catch (_) {
      return null;
    }
  }

  static Future<bool> hasNotificationPermission() async {
    try {
      final res = await _channel.invokeMethod<bool>('hasNotificationPermission');
      return res == true;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> requestNotificationPermission() async {
    try {
      final res = await _channel.invokeMethod<bool>('requestNotificationPermission');
      return res == true;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> showLocalNotification({
    required int id,
    required String type,
    required String title,
    required String body,
    String animeId = '',
    bool isFanDub = false,
  }) async {
    try {
      final res = await _channel.invokeMethod<bool>('showLocalNotification', {
        'id': id,
        'type': type,
        'title': title,
        'body': body,
        'animeId': animeId,
        'isFanDub': isFanDub,
      });
      return res == true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> scheduleNotificationChecks(bool enabled) async {
    try {
      await _channel.invokeMethod<void>('scheduleNotificationChecks', {
        'enabled': enabled,
      });
    } catch (_) {}
  }

  static Future<Map<String, dynamic>?> consumePendingNotification() async {
    try {
      final res = await _channel.invokeMapMethod<String, dynamic>(
        'consumePendingNotification',
      );
      return res;
    } catch (_) {
      return null;
    }
  }
}
