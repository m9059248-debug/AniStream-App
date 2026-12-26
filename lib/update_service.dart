import 'dart:convert';

import 'package:http/http.dart' as http;

import 'config.dart';
import 'native_bridge.dart';

/// Compares two semantic version strings (e.g. "v2.10.0" vs "2.9.0+4").
/// Returns positive if [a] > [b], negative if [a] < [b], or 0 if equal.
int compareSemanticVersions(String a, String b) {
  List<int> parse(String raw) {
    final cleaned = raw
        .trim()
        .replaceFirst(RegExp(r'^[vV]'), '')
        .split('+')
        .first
        .split('-')
        .first;
    final parts = cleaned.split('.');
    return List<int>.generate(
      3,
      (i) => i < parts.length ? (int.tryParse(parts[i].trim()) ?? 0) : 0,
    );
  }

  final pa = parse(a);
  final pb = parse(b);
  for (int i = 0; i < 3; i++) {
    if (pa[i] != pb[i]) return pa[i].compareTo(pb[i]);
  }
  return 0;
}

class AppUpdateInfo {
  const AppUpdateInfo({
    required this.currentVersion,
    required this.latestVersion,
    required this.tagName,
    required this.title,
    required this.notes,
    required this.releaseUrl,
    required this.apkUrl,
    required this.apkFileName,
    required this.apkSizeBytes,
  });

  final String currentVersion;
  final String latestVersion;
  final String tagName;
  final String title;
  final String notes;
  final String releaseUrl;
  final String apkUrl;
  final String apkFileName;
  final int apkSizeBytes;

  bool get hasDirectApk => apkUrl.toLowerCase().endsWith('.apk');

  String get formattedSize {
    if (apkSizeBytes <= 0) return '';
    final mb = apkSizeBytes / (1024 * 1024);
    return '${mb.toStringAsFixed(1)} MB';
  }

  /// Parses GitHub `/releases/latest` JSON and returns [AppUpdateInfo] only
  /// when the remote version is newer than [currentVersion].
  static AppUpdateInfo? fromReleaseJson({
    required Map<String, dynamic> json,
    required String currentVersion,
  }) {
    final tagName = (json['tag_name'] ?? '').toString().trim();
    if (tagName.isEmpty) return null;
    final latestVersion = tagName.replaceFirst(RegExp(r'^[vV]'), '');
    if (compareSemanticVersions(latestVersion, currentVersion) <= 0) {
      return null;
    }

    final releaseUrl = (json['html_url'] ??
            'https://github.com/${AppConfig.githubRepo}/releases/latest')
        .toString()
        .trim();
    final title = (json['name'] ?? 'AniStream $tagName').toString().trim();
    final notes = (json['body'] ?? '').toString().trim();

    String apkUrl = '';
    String apkFileName = 'AniStream-$tagName.apk';
    int apkSizeBytes = 0;

    final assets = json['assets'];
    if (assets is List) {
      for (final asset in assets.whereType<Map<String, dynamic>>()) {
        final name = (asset['name'] ?? '').toString();
        final url = (asset['browser_download_url'] ?? '').toString().trim();
        if (name.toLowerCase().endsWith('.apk') && url.isNotEmpty) {
          apkUrl = url;
          apkFileName = name;
          apkSizeBytes = (asset['size'] as num?)?.toInt() ?? 0;
          break;
        }
      }
    }

    return AppUpdateInfo(
      currentVersion: currentVersion.replaceFirst(RegExp(r'^[vV]'), ''),
      latestVersion: latestVersion,
      tagName: tagName,
      title: title,
      notes: notes,
      releaseUrl: releaseUrl,
      apkUrl: apkUrl.isNotEmpty ? apkUrl : releaseUrl,
      apkFileName: apkFileName,
      apkSizeBytes: apkSizeBytes,
    );
  }
}

class UpdateService {
  UpdateService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  Future<String> getInstalledVersion() async {
    final native = await NativeBridge.getAppVersion();
    if (native != null && native.trim().isNotEmpty) {
      return native.trim();
    }
    return AppConfig.appVersion;
  }

  Future<AppUpdateInfo?> checkForUpdate() async {
    final currentVersion = await getInstalledVersion();
    final uri = Uri.parse(
      'https://api.github.com/repos/${AppConfig.githubRepo}/releases/latest',
    );
    final response = await _client.get(
      uri,
      headers: const {
        'Accept': 'application/vnd.github+json',
        'User-Agent': 'AniStreamApp',
      },
    ).timeout(const Duration(seconds: 10));

    if (response.statusCode < 200 || response.statusCode >= 300) {
      return null;
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) return null;
    return AppUpdateInfo.fromReleaseJson(
      json: decoded,
      currentVersion: currentVersion,
    );
  }
}
