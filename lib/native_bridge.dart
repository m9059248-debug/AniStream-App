import 'package:flutter/services.dart';

class NativeBridge {
  static const MethodChannel _channel = MethodChannel(
    'com.anistream.app/native',
  );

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

  static Future<String?> getInitialAuthLink() async {
    try {
      return await _channel.invokeMethod<String>('getInitialAuthLink');
    } catch (_) {
      return null;
    }
  }

  static void setAuthCallbackHandler(void Function(String url) onCallback) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onAuthCallback' && call.arguments is String) {
        onCallback(call.arguments as String);
      }
    });
  }
}
