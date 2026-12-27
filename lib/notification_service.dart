import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'config.dart';
import 'models.dart';
import 'native_bridge.dart';
import 'update_service.dart';

class NotificationSettings {
  const NotificationSettings({
    this.enabled = true,
    this.newAnime = true,
    this.newEpisodes = true,
    this.commentReplies = true,
    this.appUpdates = true,
  });

  final bool enabled;
  final bool newAnime;
  final bool newEpisodes;
  final bool commentReplies;
  final bool appUpdates;

  NotificationSettings copyWith({
    bool? enabled,
    bool? newAnime,
    bool? newEpisodes,
    bool? commentReplies,
    bool? appUpdates,
  }) {
    return NotificationSettings(
      enabled: enabled ?? this.enabled,
      newAnime: newAnime ?? this.newAnime,
      newEpisodes: newEpisodes ?? this.newEpisodes,
      commentReplies: commentReplies ?? this.commentReplies,
      appUpdates: appUpdates ?? this.appUpdates,
    );
  }

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'newAnime': newAnime,
        'newEpisodes': newEpisodes,
        'commentReplies': commentReplies,
        'appUpdates': appUpdates,
      };

  static NotificationSettings fromJson(Map<String, dynamic> json) {
    return NotificationSettings(
      enabled: json['enabled'] != false,
      newAnime: json['newAnime'] != false,
      newEpisodes: json['newEpisodes'] != false,
      commentReplies: json['commentReplies'] != false,
      appUpdates: json['appUpdates'] != false,
    );
  }
}

class AppNotificationItem {
  const AppNotificationItem({
    required this.id,
    required this.type,
    required this.title,
    required this.body,
    required this.createdAt,
    this.animeId = '',
    this.isFanDub = false,
    this.read = false,
  });

  final String id;

  /// One of: `new_anime`, `new_episode`, `comment_reply`, `app_update`.
  final String type;
  final String title;
  final String body;
  final String createdAt;
  final String animeId;
  final bool isFanDub;
  final bool read;

  AppNotificationItem copyWith({bool? read}) {
    return AppNotificationItem(
      id: id,
      type: type,
      title: title,
      body: body,
      createdAt: createdAt,
      animeId: animeId,
      isFanDub: isFanDub,
      read: read ?? this.read,
    );
  }

  String get relativeTime {
    final dt = DateTime.tryParse(createdAt)?.toLocal();
    if (dt == null) return '';
    final diff = DateTime.now().difference(dt);
    if (diff.inSeconds < 60) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays < 30) return '${diff.inDays}d ago';
    return '${dt.day}/${dt.month}/${dt.year}';
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type,
        'title': title,
        'body': body,
        'anime_id': animeId,
        'is_fan_dub': isFanDub,
        'created_at': createdAt,
        'read': read,
      };

  static AppNotificationItem fromJson(Map<String, dynamic> json) {
    return AppNotificationItem(
      id: (json['id'] ?? '').toString(),
      type: (json['type'] ?? 'new_anime').toString(),
      title: (json['title'] ?? 'AniStream').toString(),
      body: (json['body'] ?? '').toString(),
      animeId: (json['anime_id'] ?? '').toString(),
      isFanDub: json['is_fan_dub'] == true,
      createdAt: (json['created_at'] ?? '').toString(),
      read: json['read'] == true,
    );
  }
}

/// Manages AniStream's 100% free notification system (both in-app inbox + Android system alerts).
/// Shares SharedPreferences keys with native `NotificationCheckWorker` so background checks
/// stay seamlessly in sync with the foreground app.
class NotificationService extends ChangeNotifier {
  NotificationService._({http.Client? client}) : _client = client ?? http.Client();

  static final NotificationService instance = NotificationService._();

  static const String _settingsKey = 'anistream_notif_settings_v1';
  static const String _seenKey = 'anistream_notif_seen_v1';
  static const String _inboxKey = 'anistream_notif_inbox_v1';
  static const int _maxInboxItems = 50;

  final http.Client _client;
  final List<AppNotificationItem> _items = [];
  NotificationSettings _settings = const NotificationSettings();
  bool _initialized = false;
  bool _checking = false;
  bool _hasPermission = false;

  List<AppNotificationItem> get items => List.unmodifiable(_items);
  NotificationSettings get settings => _settings;
  bool get checking => _checking;
  bool get hasPermission => _hasPermission;
  int get unreadCount => _items.where((e) => !e.read).length;

  Future<void> init() async {
    if (_initialized) {
      await reloadInboxFromDisk();
      return;
    }
    _initialized = true;

    final rawSettings = await NativeBridge.readPref(_settingsKey);
    if (rawSettings != null && rawSettings.isNotEmpty) {
      try {
        final d = jsonDecode(rawSettings);
        if (d is Map<String, dynamic>) {
          _settings = NotificationSettings.fromJson(d);
        }
      } catch (_) {}
    }

    await reloadInboxFromDisk();
    _hasPermission = await NativeBridge.hasNotificationPermission();
    await NativeBridge.scheduleNotificationChecks(_settings.enabled);
    notifyListeners();
  }

  Future<void> reloadInboxFromDisk() async {
    final rawInbox = await NativeBridge.readPref(_inboxKey);
    _items.clear();
    if (rawInbox != null && rawInbox.isNotEmpty) {
      try {
        final d = jsonDecode(rawInbox);
        if (d is List) {
          _items.addAll(
            d
                .whereType<Map<String, dynamic>>()
                .map(AppNotificationItem.fromJson)
                .where((e) => e.id.isNotEmpty),
          );
        }
      } catch (_) {}
    }
    notifyListeners();
  }

  Future<void> _saveSettings() async {
    await NativeBridge.writePref(_settingsKey, jsonEncode(_settings.toJson()));
  }

  Future<void> _saveInbox() async {
    if (_items.length > _maxInboxItems) {
      _items.removeRange(_maxInboxItems, _items.length);
    }
    await NativeBridge.writePref(
      _inboxKey,
      jsonEncode(_items.map((e) => e.toJson()).toList()),
    );
  }

  Future<bool> requestPermissionIfNeeded() async {
    final granted = await NativeBridge.requestNotificationPermission();
    _hasPermission = granted;
    notifyListeners();
    return granted;
  }

  Future<void> updateSettings(NotificationSettings next) async {
    _settings = next;
    await _saveSettings();
    await NativeBridge.scheduleNotificationChecks(next.enabled);
    notifyListeners();
  }

  Future<void> markAsRead(String id) async {
    final idx = _items.indexWhere((e) => e.id == id);
    if (idx == -1 || _items[idx].read) return;
    _items[idx] = _items[idx].copyWith(read: true);
    await _saveInbox();
    notifyListeners();
  }

  Future<void> markAllAsRead() async {
    bool changed = false;
    for (int i = 0; i < _items.length; i++) {
      if (!_items[i].read) {
        _items[i] = _items[i].copyWith(read: true);
        changed = true;
      }
    }
    if (changed) {
      await _saveInbox();
      notifyListeners();
    }
  }

  Future<void> clearAll() async {
    if (_items.isEmpty) return;
    _items.clear();
    await _saveInbox();
    notifyListeners();
  }

  Future<bool> sendTestNotification() async {
    final granted = await requestPermissionIfNeeded();
    final item = AppNotificationItem(
      id: 'test_${DateTime.now().millisecondsSinceEpoch}',
      type: 'new_episode',
      title: 'AniStream Notifications Active',
      body: 'You will get alerts for new anime, episodes, replies, and app updates!',
      createdAt: DateTime.now().toUtc().toIso8601String(),
    );
    _items.insert(0, item);
    await _saveInbox();
    notifyListeners();
    if (!granted) return false;
    return NativeBridge.showLocalNotification(
      id: item.id.hashCode & 0x7FFFFFFF,
      type: item.type,
      title: item.title,
      body: item.body,
    );
  }

  Future<List<Map<String, dynamic>>> _getJsonList(String url) async {
    try {
      final res = await _client
          .get(
            Uri.parse(url),
            headers: const {
              'apikey': AppConfig.supabaseKey,
              'Accept': 'application/json',
            },
          )
          .timeout(const Duration(seconds: 10));
      if (res.statusCode < 200 || res.statusCode >= 300) return const [];
      final decoded = jsonDecode(res.body);
      if (decoded is List) {
        return decoded.whereType<Map<String, dynamic>>().toList();
      }
    } catch (_) {}
    return const [];
  }

  /// Checks Supabase & GitHub Releases for any new anime, episodes, comment replies,
  /// and app updates. On first run it seeds the seen baseline without spamming.
  Future<int> checkForUpdates({
    AuthSession? session,
    String? currentVersion,
    bool showSystemAlerts = true,
  }) async {
    if (_checking) return 0;
    await init();
    if (!_settings.enabled) return 0;
    _checking = true;
    notifyListeners();

    try {
      final rawSeen = await NativeBridge.readPref(_seenKey);
      Map<String, dynamic> seenMap = {};
      if (rawSeen != null && rawSeen.isNotEmpty) {
        try {
          final decoded = jsonDecode(rawSeen);
          if (decoded is Map<String, dynamic>) seenMap = decoded;
        } catch (_) {}
      }

      Set<String> readSet(String key) {
        final raw = seenMap[key];
        if (raw is List) {
          return raw.map((e) => e.toString()).where((e) => e.isNotEmpty).toSet();
        }
        return <String>{};
      }

      final isSeeded = seenMap['seeded'] == true;
      final seenAnime = readSet('animeIds');
      final seenEps = readSet('episodeKeys');
      final seenFanDubAnime = readSet('fanDubAnimeIds');
      final seenFanDubEps = readSet('fanDubEpKeys');
      final seenReplies = readSet('replyIds');
      final seenAdminReplies = readSet('adminReplyKeys');
      var lastUpdateTag = (seenMap['lastUpdateTag'] ?? '').toString();

      final existingIds = _items.map((e) => e.id).toSet();
      final created = <AppNotificationItem>[];
      final base = AppConfig.supabaseUrl.replaceAll(RegExp(r'/$'), '');

      void addNotif({
        required String id,
        required String type,
        required String title,
        required String body,
        String animeId = '',
        bool isFanDub = false,
      }) {
        if (!existingIds.add(id)) return;
        final item = AppNotificationItem(
          id: id,
          type: type,
          title: title,
          body: body,
          animeId: animeId,
          isFanDub: isFanDub,
          createdAt: DateTime.now().toUtc().toIso8601String(),
        );
        created.add(item);
        if (showSystemAlerts) {
          NativeBridge.showLocalNotification(
            id: id.hashCode & 0x7FFFFFFF,
            type: type,
            title: title,
            body: body,
            animeId: animeId,
            isFanDub: isFanDub,
          );
        }
      }

      // 1. New Anime
      final animeRows = await _getJsonList(
        '$base/rest/v1/anime?select=anime_id,title,created_at&order=created_at.desc&limit=10',
      );
      final animeTitles = <String, String>{};
      for (final row in animeRows) {
        final aid = (row['anime_id'] ?? '').toString();
        final title = (row['title'] ?? 'New Anime').toString();
        if (aid.isEmpty) continue;
        animeTitles[aid] = title;
        if (seenAnime.add(aid) && isSeeded && _settings.newAnime) {
          addNotif(
            id: 'anime_$aid',
            type: 'new_anime',
            title: 'New Anime Added',
            body: '$title is now available to watch on AniStream!',
            animeId: aid,
          );
        }
      }

      // 2. New Fan Dub Anime
      final fdRows = await _getJsonList(
        '$base/rest/v1/fan_dub_anime?select=id,title,created_at&is_published=eq.true&order=created_at.desc&limit=10',
      );
      final fdTitles = <String, String>{};
      for (final row in fdRows) {
        final fid = (row['id'] ?? '').toString();
        final title = (row['title'] ?? 'New Fan Dub').toString();
        if (fid.isEmpty) continue;
        fdTitles[fid] = title;
        if (seenFanDubAnime.add(fid) && isSeeded && _settings.newAnime) {
          addNotif(
            id: 'fandub_$fid',
            type: 'new_anime',
            title: 'New Fan Dub Added',
            body: '$title is now streaming in Fan Dub!',
            animeId: fid,
            isFanDub: true,
          );
        }
      }

      // 3. New Episodes (episodes + language_episodes + fan_dub_episodes)
      final epRows = await _getJsonList(
        '$base/rest/v1/episodes?select=id,anime_id,anime_title,episode_number,created_at&order=created_at.desc&limit=15',
      );
      for (final row in epRows) {
        final aid = (row['anime_id'] ?? '').toString();
        final epNum = (row['episode_number'] as num?)?.toInt() ?? 0;
        if (aid.isEmpty || epNum <= 0) continue;
        final key = '${aid}_ep$epNum';
        final rawTitle = (row['anime_title'] ?? '').toString().trim();
        final animeTitle = rawTitle.isNotEmpty ? rawTitle : (animeTitles[aid] ?? aid);
        if (seenEps.add(key) && isSeeded && _settings.newEpisodes) {
          addNotif(
            id: 'ep_$key',
            type: 'new_episode',
            title: 'New Episode Available',
            body: '$animeTitle — Episode $epNum is now live!',
            animeId: aid,
          );
        }
      }

      final langEpRows = await _getJsonList(
        '$base/rest/v1/language_episodes?select=id,anime_id,anime_title,language,season_number,episode_number,created_at&order=created_at.desc&limit=15',
      );
      for (final row in langEpRows) {
        final aid = (row['anime_id'] ?? '').toString();
        final epNum = (row['episode_number'] as num?)?.toInt() ?? 0;
        final season = (row['season_number'] as num?)?.toInt() ?? 1;
        final lang = (row['language'] ?? '').toString().trim();
        if (aid.isEmpty || epNum <= 0) continue;
        final key = '${aid}_s${season}_ep$epNum';
        final rawTitle = (row['anime_title'] ?? '').toString().trim();
        final animeTitle = rawTitle.isNotEmpty ? rawTitle : (animeTitles[aid] ?? aid);
        final epLabel = season > 1 ? 'S$season E$epNum' : 'Episode $epNum';
        final langSuffix = lang.isNotEmpty ? ' ($lang)' : '';
        if (seenEps.add(key) && isSeeded && _settings.newEpisodes) {
          addNotif(
            id: 'lep_$key',
            type: 'new_episode',
            title: 'New Episode Available',
            body: '$animeTitle — $epLabel$langSuffix is now live!',
            animeId: aid,
          );
        }
      }

      final fdEpRows = await _getJsonList(
        '$base/rest/v1/fan_dub_episodes?select=id,anime_id,episode_number,created_at&order=created_at.desc&limit=15',
      );
      for (final row in fdEpRows) {
        final aid = (row['anime_id'] ?? '').toString();
        final epNum = (row['episode_number'] as num?)?.toInt() ?? 0;
        if (aid.isEmpty || epNum <= 0) continue;
        final key = '${aid}_ep$epNum';
        final title = fdTitles[aid] ?? 'Fan Dub Anime';
        if (seenFanDubEps.add(key) && isSeeded && _settings.newEpisodes) {
          addNotif(
            id: 'fdep_$key',
            type: 'new_episode',
            title: 'New Fan Dub Episode',
            body: '$title — Episode $epNum is now live!',
            animeId: aid,
            isFanDub: true,
          );
        }
      }

      // 4. Replies to current user's comments (threaded + admin replies)
      if (session != null && session.userId.isNotEmpty) {
        final myUid = session.userId;
        final commentRows = await _getJsonList(
          '$base/rest/v1/anime_comments?select=id,anime_id,user_id,user_name,comment_text,admin_reply,admin_replied_at,created_at&order=created_at.desc&limit=50',
        );
        final myCommentIds = commentRows
            .where((r) => (r['user_id'] ?? '').toString() == myUid)
            .map((r) => (r['id'] ?? '').toString())
            .where((id) => id.isNotEmpty)
            .toSet();

        for (final row in commentRows) {
          final cid = (row['id'] ?? '').toString();
          final aid = (row['anime_id'] ?? '').toString();
          final uid = (row['user_id'] ?? '').toString();
          final author = (row['user_name'] ?? 'Someone').toString();
          final rawText = (row['comment_text'] ?? '').toString();
          final adminReply = (row['admin_reply'] ?? '').toString().trim();
          final adminAt = (row['admin_replied_at'] ?? '').toString();

          final match = CommentItem.replyPrefixRegex.firstMatch(rawText);
          if (match != null && uid != myUid) {
            final parentId = match.group(1)?.trim() ?? '';
            final replyBody = match.group(3)?.trim() ?? '';
            if (myCommentIds.contains(parentId) &&
                seenReplies.add(cid) &&
                isSeeded &&
                _settings.commentReplies) {
              addNotif(
                id: 'reply_$cid',
                type: 'comment_reply',
                title: '$author replied to your comment',
                body: replyBody.isNotEmpty ? replyBody : 'Tap to view the reply.',
                animeId: aid,
              );
            }
          }

          if (uid == myUid && adminReply.isNotEmpty) {
            final adminKey = '${cid}_$adminAt';
            if (seenAdminReplies.add(adminKey) &&
                isSeeded &&
                _settings.commentReplies) {
              addNotif(
                id: 'admin_reply_$adminKey',
                type: 'comment_reply',
                title: 'Admin replied to your comment',
                body: adminReply,
                animeId: aid,
              );
            }
          }
        }
      }

      // 5. App Updates (GitHub Releases)
      try {
        final updateInfo = await UpdateService(client: _client).checkForUpdate();
        if (updateInfo != null &&
            compareSemanticVersions(
                  updateInfo.latestVersion,
                  currentVersion ?? updateInfo.currentVersion,
                ) >
                0) {
          if (updateInfo.tagName != lastUpdateTag) {
            lastUpdateTag = updateInfo.tagName;
            if (_settings.appUpdates) {
              addNotif(
                id: 'update_${updateInfo.tagName}',
                type: 'app_update',
                title: 'New Update Available: ${updateInfo.tagName}',
                body: 'Tap to download the latest AniStream APK (${updateInfo.tagName}).',
              );
            }
          }
        }
      } catch (_) {}

      List<String> cap(Set<String> set, int max) {
        final list = set.toList();
        return list.length > max ? list.sublist(list.length - max) : list;
      }

      await NativeBridge.writePref(
        _seenKey,
        jsonEncode({
          'seeded': true,
          'animeIds': cap(seenAnime, 250),
          'episodeKeys': cap(seenEps, 350),
          'fanDubAnimeIds': cap(seenFanDubAnime, 100),
          'fanDubEpKeys': cap(seenFanDubEps, 150),
          'replyIds': cap(seenReplies, 200),
          'adminReplyKeys': cap(seenAdminReplies, 200),
          'lastUpdateTag': lastUpdateTag,
        }),
      );

      if (created.isNotEmpty) {
        _items.insertAll(0, created);
        await _saveInbox();
      }
      return created.length;
    } finally {
      _checking = false;
      notifyListeners();
    }
  }
}
