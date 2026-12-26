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

class NativeBridge {
  static const MethodChannel _channel = MethodChannel(
    'com.anistream.app/native',
  );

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
}
