import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;

import 'config.dart';
import 'models.dart';
import 'native_bridge.dart';

class AniStreamException implements Exception {
  const AniStreamException(this.message);
  final String message;

  @override
  String toString() => message;
}

class LikeSnapshot {
  const LikeSnapshot({required this.counts, required this.likedIds});
  final Map<String, int> counts;
  final Set<String> likedIds;
}

class SupabaseService {
  SupabaseService({http.Client? client}) : _client = client ?? http.Client();

  static const String _sessionKey = 'anistream_session_v2';
  static const String _voterKey = 'anistream_voter_id';
  static const String _localHistoryKey = 'anistream_local_history';
  static const String _themeKey = 'anistream_theme_mode';
  static const String _animeCacheKey = 'anistream_cache_anime_v1';
  static const String _fanDubCacheKey = 'anistream_cache_fandub_v1';
  static const String _likesCacheKey = 'anistream_cache_likes_v1';
  static const String _ownerReportCacheKey = 'anistream_owner_report_cache_v1';

  static const int _animeCacheTtlMs = 10 * 60 * 1000; // 10 min
  static const int _fanDubCacheTtlMs = 15 * 60 * 1000; // 15 min
  static const int _likesCacheTtlMs = 3 * 60 * 1000; // 3 min
  static const int _episodeCacheTtlMs = 5 * 60 * 1000; // 5 min
  static const int _extraCacheTtlMs = 30 * 60 * 1000; // 30 min

  final http.Client _client;
  final Map<String, String> _signedUrlCache = {};
  final Map<String, _CachedEntry<List<EpisodeGroup>>> _episodeCache = {};
  final Map<String, _CachedEntry<AnimeExtraInfo?>> _extraInfoCache = {};
  Future<List<AnimeItem>>? _animeInFlight;
  Future<List<FanDubAnime>>? _fanDubInFlight;
  Future<LikeSnapshot>? _likesInFlight;
  bool lastLoadUsedCache = false;
  AuthSession? _session;
  String? _voterId;

  AuthSession? get currentSession => _session;

  String get _base => AppConfig.supabaseUrl.replaceAll(RegExp(r'/$'), '');

  Map<String, String> _headers({String? token}) => {
        'apikey': AppConfig.supabaseKey,
        if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
      };

  String _err(http.Response r, String fallback) {
    try {
      final d = jsonDecode(r.body);
      if (d is Map<String, dynamic>) {
        final m = d['error_description'] ?? d['msg'] ?? d['message'] ?? d['error'];
        if (m is String && m.trim().isNotEmpty) return m.trim();
      }
    } catch (_) {}
    return '$fallback (HTTP ${r.statusCode})';
  }

  String _friendlyAuthError(http.Response r, String fallback) {
    final raw = _err(r, fallback);
    final lower = raw.toLowerCase();
    if (lower.contains('invalid login credentials')) {
      return 'Invalid email or password. If you just signed up, please verify your email first.';
    }
    if (lower.contains('email not confirmed')) {
      return 'Email not verified yet! Check your inbox/spam folder or resend the verification link below.';
    }
    if (lower.contains('user already registered') ||
        lower.contains('already been registered')) {
      return 'This email is already registered! Please sign in or use Forgot Password.';
    }
    if (lower.contains('password should be at least')) {
      return 'Password must be at least 8 characters long.';
    }
    if (lower.contains('rate limit') || r.statusCode == 429) {
      return 'Too many requests. Please try again in a moment.';
    }
    if (lower.contains('unable to validate email') || lower.contains('invalid email')) {
      return 'Please enter a valid email address.';
    }
    return raw;
  }

  Future<bool> loadIsLightMode() async {
    return (await NativeBridge.readPref(_themeKey)) == 'light';
  }

  Future<void> saveIsLightMode(bool light) async {
    await NativeBridge.writePref(_themeKey, light ? 'light' : 'dark');
  }

  Future<String> getVoterId() async {
    if (_session != null) return _session!.userId;
    if (_voterId != null && _voterId!.isNotEmpty) return _voterId!;
    final saved = await NativeBridge.readPref(_voterKey);
    if (saved != null && saved.isNotEmpty) {
      _voterId = saved;
      return saved;
    }
    final rnd = Random.secure();
    final id = 'app-${List.generate(16, (_) => rnd.nextInt(16).toRadixString(16)).join()}';
    _voterId = id;
    await NativeBridge.writePref(_voterKey, id);
    return id;
  }

  // ---------- AUTH ----------

  Future<AuthSession?> getSession() async {
    if (_session == null) {
      final raw = await NativeBridge.readPref(_sessionKey);
      if (raw != null && raw.isNotEmpty) {
        try {
          final decoded = jsonDecode(raw);
          if (decoded is Map<String, dynamic>) {
            _session = AuthSession.fromJson(decoded);
          }
        } catch (_) {}
      }
    }
    final existing = _session;
    if (existing == null) return null;
    if (existing.isExpiringSoon) {
      try {
        final res = await _client.post(
          Uri.parse('$_base/auth/v1/token?grant_type=refresh_token'),
          headers: {..._headers(), 'Content-Type': 'application/json'},
          body: jsonEncode({'refresh_token': existing.refreshToken}),
        );
        if (res.statusCode >= 200 && res.statusCode < 300) {
          final fresh = AuthSession.fromJson(
            jsonDecode(res.body) as Map<String, dynamic>,
          );
          if (fresh != null) {
            await _saveSession(fresh);
            return fresh;
          }
        }
        await _saveSession(null);
        return null;
      } catch (_) {
        return existing;
      }
    }
    return existing;
  }

  Future<void> _saveSession(AuthSession? session, {bool persist = true}) async {
    _session = session;
    if (session == null || !session.isOwner) {
      await NativeBridge.removePref(_ownerReportCacheKey);
    }
    if (session == null || !persist) {
      await NativeBridge.removePref(_sessionKey);
    } else {
      await NativeBridge.writePref(_sessionKey, jsonEncode(session.toJson()));
    }
  }

  Future<AuthSession> signIn(
    String email,
    String password, {
    bool persist = true,
  }) async {
    final res = await _client.post(
      Uri.parse('$_base/auth/v1/token?grant_type=password'),
      headers: {..._headers(), 'Content-Type': 'application/json'},
      body: jsonEncode({'email': email.trim(), 'password': password}),
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw AniStreamException(_friendlyAuthError(res, 'Sign in failed'));
    }
    final session = AuthSession.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
    if (session == null) throw const AniStreamException('Session not found.');
    await _saveSession(session, persist: persist);
    return session;
  }

  Future<bool> signUp(
    String email,
    String password,
    String nickname, {
    bool persist = true,
  }) async {
    final trimmedName = nickname.trim();
    final rawUsername = trimmedName.replaceAll(RegExp(r'\s+'), '_');
    final safeUsername = rawUsername.replaceAll(RegExp(r'[^a-zA-Z0-9_]'), '');
    final finalUsername = safeUsername.length >= 3
        ? (safeUsername.length > 24 ? safeUsername.substring(0, 24) : safeUsername)
        : 'user_${1000 + Random().nextInt(9000)}';
    final seeds = ['Luffy', 'Zoro', 'Naruto', 'Gojo'];
    final defaultAvatar =
        'https://api.dicebear.com/7.x/bottts/png?seed=${seeds[Random().nextInt(seeds.length)]}&size=256';

    final uri = Uri.parse('$_base/auth/v1/signup').replace(
      queryParameters: {'redirect_to': AppConfig.webProfileRedirect},
    );
    final res = await _client.post(
      uri,
      headers: {..._headers(), 'Content-Type': 'application/json'},
      body: jsonEncode({
        'email': email.trim(),
        'password': password,
        'data': {
          'full_name': trimmedName,
          'name': trimmedName,
          'username': finalUsername,
          'bio': '',
          'private_profile': true,
          'avatar_url': defaultAvatar,
        },
      }),
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw AniStreamException(_friendlyAuthError(res, 'Could not create account'));
    }
    final decoded = jsonDecode(res.body) as Map<String, dynamic>;

    // Supabase returns HTTP 200 with empty identities[] when email already exists
    final identities = decoded['identities'];
    if (identities is List && identities.isEmpty) {
      throw const AniStreamException(
        'This email is already registered! Please sign in or tap Forgot Password.',
      );
    }

    final session = AuthSession.fromJson(decoded);
    if (session != null) {
      await _saveSession(session, persist: persist);
      return true;
    }
    return false; // needs email verify
  }

  Future<void> resendVerificationEmail(String email) async {
    final res = await _client.post(
      Uri.parse('$_base/auth/v1/resend'),
      headers: {..._headers(), 'Content-Type': 'application/json'},
      body: jsonEncode({
        'type': 'signup',
        'email': email.trim(),
      }),
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw AniStreamException(
        _friendlyAuthError(res, 'Verification email could not be sent'),
      );
    }
  }

  Future<void> sendPasswordResetEmail(String email) async {
    final uri = Uri.parse('$_base/auth/v1/recover').replace(
      queryParameters: {'redirect_to': AppConfig.webProfileRedirect},
    );
    final res = await _client.post(
      uri,
      headers: {..._headers(), 'Content-Type': 'application/json'},
      body: jsonEncode({'email': email.trim()}),
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw AniStreamException(
        _friendlyAuthError(res, 'Could not send reset link'),
      );
    }
  }

  Future<void> signOut() async {
    final s = _session;
    if (s != null) {
      try {
        await _client.post(
          Uri.parse('$_base/auth/v1/logout'),
          headers: _headers(token: s.accessToken),
        );
      } catch (_) {}
    }
    await _saveSession(null);
  }

  // ---------- PROFILE (PFP, BANNER, NICKNAME, BIO) ----------

  Future<String?> resolveAvatarUrl(String? path, String? directUrl) async {
    if (path != null && path.trim().isNotEmpty) {
      final clean = path.trim();
      final cached = _signedUrlCache[clean];
      if (cached != null) return cached;
      final signed = await _createSignedAvatarUrl(clean);
      if (signed != null) {
        _signedUrlCache[clean] = signed;
        return signed;
      }
      return '$_base/storage/v1/object/public/avatars/$clean';
    }
    if (directUrl != null && directUrl.trim().isNotEmpty) {
      return normalizeAvatarDisplayUrl(directUrl);
    }
    return null;
  }

  Future<String?> _createSignedAvatarUrl(String path) async {
    try {
      final encoded = path.split('/').map(Uri.encodeComponent).join('/');
      final res = await _client.post(
        Uri.parse('$_base/storage/v1/object/sign/avatars/$encoded'),
        headers: {
          ..._headers(token: _session?.accessToken),
          'Content-Type': 'application/json',
        },
        body: jsonEncode({'expiresIn': 3600}),
      );
      if (res.statusCode < 200 || res.statusCode >= 300) return null;
      final decoded = jsonDecode(res.body);
      if (decoded is Map<String, dynamic>) {
        final signedPath = decoded['signedURL'] as String?;
        if (signedPath != null && signedPath.isNotEmpty) {
          if (signedPath.startsWith('http')) return signedPath;
          return '$_base/storage/v1$signedPath';
        }
      }
    } catch (_) {}
    return null;
  }

  Future<String> _uploadToAvatarsBucket(PickedImage image, String path) async {
    final s = await getSession();
    if (s == null) {
      throw const AniStreamException('Please sign in first to upload.');
    }
    final encoded = path.split('/').map(Uri.encodeComponent).join('/');
    final res = await _client.post(
      Uri.parse('$_base/storage/v1/object/avatars/$encoded'),
      headers: {
        ..._headers(token: s.accessToken),
        'Content-Type': image.mimeType,
        'x-upsert': 'false',
      },
      body: image.bytes,
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw AniStreamException(_err(res, 'Image upload failed'));
    }
    return path;
  }

  Future<void> _deleteFromAvatarsBucket(String path) async {
    final s = await getSession();
    if (s == null || path.trim().isEmpty) return;
    try {
      await _client.delete(
        Uri.parse('$_base/storage/v1/object/avatars'),
        headers: {
          ..._headers(token: s.accessToken),
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'prefixes': [path.trim()],
        }),
      );
    } catch (_) {}
  }

  Future<AuthSession> _updateUserMetadata(Map<String, dynamic> dataPatch) async {
    final s = await getSession();
    if (s == null) {
      throw const AniStreamException('Please sign in first.');
    }
    final res = await _client.put(
      Uri.parse('$_base/auth/v1/user'),
      headers: {
        ..._headers(token: s.accessToken),
        'Content-Type': 'application/json',
      },
      body: jsonEncode({'data': dataPatch}),
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw AniStreamException(_friendlyAuthError(res, 'Could not save profile'));
    }
    final userJson = jsonDecode(res.body) as Map<String, dynamic>;
    final updated = AuthSession.fromJson({
      'access_token': s.accessToken,
      'refresh_token': s.refreshToken,
      'expires_at': s.expiresAt,
      'user': userJson,
    });
    if (updated == null) {
      throw const AniStreamException('Failed to parse updated profile.');
    }
    await _saveSession(updated);
    return updated;
  }

  Future<AuthSession> updateProfileDetails({
    required String nickname,
    required String username,
    required String bio,
    String? presetAvatarUrl,
    String? presetCoverUrl,
  }) async {
    final cleanName = nickname.trim();
    final cleanUser = username.trim().replaceAll(RegExp(r'\s+'), '_');
    final cleanBio = bio.trim();
    final patch = <String, dynamic>{
      'full_name': cleanName,
      'name': cleanName,
      'username': cleanUser,
      'bio': cleanBio,
    };
    if (presetAvatarUrl != null) {
      patch['avatar_url'] = presetAvatarUrl;
      patch['avatar_path'] = null;
    }
    if (presetCoverUrl != null) {
      patch['cover_url'] = presetCoverUrl;
      patch['cover_path'] = null;
    }

    final updated = await _updateUserMetadata(patch);

    // Best-effort sync to public.profiles table (matches login.html)
    try {
      await _client.post(
        Uri.parse('$_base/rest/v1/profiles').replace(
          queryParameters: {'on_conflict': 'id'},
        ),
        headers: {
          ..._headers(token: updated.accessToken),
          'Content-Type': 'application/json',
          'Prefer': 'resolution=merge-duplicates',
        },
        body: jsonEncode({
          'id': updated.userId,
          'name': cleanName,
          'avatar_url': updated.avatarUrl,
          'updated_at': DateTime.now().toIso8601String(),
        }),
      );
    } catch (_) {}

    return updated;
  }

  Future<AuthSession> uploadAvatarImage(PickedImage image) async {
    final s = await getSession();
    if (s == null) throw const AniStreamException('Please sign in first.');
    final oldPath = s.avatarPath;
    final path =
        '${s.userId}/${DateTime.now().millisecondsSinceEpoch}.${image.extension}';
    await _uploadToAvatarsBucket(image, path);
    try {
      final updated = await _updateUserMetadata({
        'avatar_path': path,
      });
      _signedUrlCache.remove(path);
      if (oldPath != null && oldPath != path) {
        await _deleteFromAvatarsBucket(oldPath);
      }
      return updated;
    } catch (e) {
      await _deleteFromAvatarsBucket(path);
      rethrow;
    }
  }

  Future<AuthSession> uploadCoverImage(PickedImage image) async {
    final s = await getSession();
    if (s == null) throw const AniStreamException('Please sign in first.');
    final oldPath = s.coverPath;
    final path =
        '${s.userId}/cover-${DateTime.now().millisecondsSinceEpoch}.${image.extension}';
    await _uploadToAvatarsBucket(image, path);
    try {
      final updated = await _updateUserMetadata({
        'cover_path': path,
        'cover_url': null,
      });
      _signedUrlCache.remove(path);
      if (oldPath != null && oldPath != path) {
        await _deleteFromAvatarsBucket(oldPath);
      }
      return updated;
    } catch (e) {
      await _deleteFromAvatarsBucket(path);
      rethrow;
    }
  }

  Future<AuthSession> removeCover() async {
    final s = await getSession();
    if (s == null) throw const AniStreamException('Please sign in first.');
    final oldPath = s.coverPath;
    final updated = await _updateUserMetadata({
      'cover_path': null,
      'cover_url': null,
    });
    if (oldPath != null) {
      _signedUrlCache.remove(oldPath);
      await _deleteFromAvatarsBucket(oldPath);
    }
    return updated;
  }

  // ---------- RESILIENT HTTP & CACHE HELPERS ----------

  Future<http.Response> _getWithRetry(
    Uri uri, {
    Map<String, String>? headers,
    int maxRetries = 2,
  }) async {
    final rnd = Random();
    http.Response? lastRes;
    Object? lastErr;
    for (int attempt = 0; attempt <= maxRetries; attempt++) {
      try {
        final res = await _client
            .get(uri, headers: headers)
            .timeout(const Duration(seconds: 12));
        final retryable = res.statusCode == 429 ||
            res.statusCode == 502 ||
            res.statusCode == 503 ||
            res.statusCode == 504;
        if (!retryable || attempt == maxRetries) return res;
        lastRes = res;
      } catch (e) {
        if (attempt == maxRetries) rethrow;
        lastErr = e;
      }
      final baseDelay = 350 * (1 << attempt);
      final jitter = rnd.nextInt(450);
      await Future<void>.delayed(Duration(milliseconds: baseDelay + jitter));
    }
    if (lastRes != null) return lastRes;
    throw lastErr ?? const AniStreamException('Network request failed');
  }

  Future<String?> _readCacheRaw(String key, int ttlMs, {bool allowStale = false}) async {
    final raw = await NativeBridge.readPref(key);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        final ts = (decoded['ts'] as num?)?.toInt() ?? 0;
        final payload = decoded['data'] as String?;
        if (payload == null) return null;
        final age = DateTime.now().millisecondsSinceEpoch - ts;
        if (allowStale || age <= ttlMs) return payload;
      }
    } catch (_) {}
    return null;
  }

  Future<void> _writeCacheRaw(String key, String data) async {
    try {
      await NativeBridge.writePref(
        key,
        jsonEncode({
          'ts': DateTime.now().millisecondsSinceEpoch,
          'data': data,
        }),
      );
    } catch (_) {}
  }

  // ---------- CATALOG ----------

  Future<List<AnimeItem>> fetchAnimeList({bool forceRefresh = false}) async {
    if (!forceRefresh) {
      final cached = await _readCacheRaw(_animeCacheKey, _animeCacheTtlMs);
      if (cached != null) {
        try {
          final list = (jsonDecode(cached) as List)
              .whereType<Map<String, dynamic>>()
              .map(AnimeItem.fromJson)
              .where((a) => a.animeId.isNotEmpty)
              .toList();
          if (list.isNotEmpty) {
            lastLoadUsedCache = true;
            return list;
          }
        } catch (_) {}
      }
    }
    if (_animeInFlight != null) return _animeInFlight!;

    final future = () async {
      final uri = Uri.parse('$_base/rest/v1/anime').replace(
        queryParameters: {
          'select':
              'anime_id,title,thumbnail_url,banner_url,description,genre,season,language,status,created_at',
          'order': 'created_at.desc',
          'limit': '500',
        },
      );
      try {
        final res = await _getWithRetry(uri, headers: _headers());
        if (res.statusCode < 200 || res.statusCode >= 300) {
          throw AniStreamException(_err(res, 'Failed to load anime list'));
        }
        final data = jsonDecode(res.body);
        if (data is! List) return const <AnimeItem>[];
        final list = data
            .whereType<Map<String, dynamic>>()
            .map(AnimeItem.fromJson)
            .where((a) => a.animeId.isNotEmpty)
            .toList();
        lastLoadUsedCache = false;
        await _writeCacheRaw(
          _animeCacheKey,
          jsonEncode(list.map((e) => e.toJson()).toList()),
        );
        return list;
      } catch (e) {
        // Fallback to stale cache during traffic spikes / offline blips
        final stale = await _readCacheRaw(
          _animeCacheKey,
          _animeCacheTtlMs,
          allowStale: true,
        );
        if (stale != null) {
          try {
            final list = (jsonDecode(stale) as List)
                .whereType<Map<String, dynamic>>()
                .map(AnimeItem.fromJson)
                .where((a) => a.animeId.isNotEmpty)
                .toList();
            if (list.isNotEmpty) {
              lastLoadUsedCache = true;
              return list;
            }
          } catch (_) {}
        }
        rethrow;
      }
    }();

    _animeInFlight = future;
    try {
      return await future;
    } finally {
      _animeInFlight = null;
    }
  }

  Future<List<FanDubAnime>> fetchFanDubList({bool forceRefresh = false}) async {
    if (!forceRefresh) {
      final cached = await _readCacheRaw(_fanDubCacheKey, _fanDubCacheTtlMs);
      if (cached != null) {
        try {
          final list = (jsonDecode(cached) as List)
              .whereType<Map<String, dynamic>>()
              .map(FanDubAnime.fromJson)
              .toList();
          return list;
        } catch (_) {}
      }
    }
    if (_fanDubInFlight != null) return _fanDubInFlight!;

    final future = () async {
      final uri = Uri.parse('$_base/rest/v1/fan_dub_anime').replace(
        queryParameters: {
          'select': 'id,title,slug,thumbnail_url,banner_url,description,is_published,created_at',
          'is_published': 'eq.true',
          'order': 'created_at.desc',
        },
      );
      try {
        final res = await _getWithRetry(uri, headers: _headers());
        if (res.statusCode < 200 || res.statusCode >= 300) {
          throw AniStreamException(_err(res, 'Failed to load Fan Dub list'));
        }
        final data = jsonDecode(res.body);
        if (data is! List) return const <FanDubAnime>[];
        final list = data
            .whereType<Map<String, dynamic>>()
            .map(FanDubAnime.fromJson)
            .toList();
        await _writeCacheRaw(
          _fanDubCacheKey,
          jsonEncode(list.map((e) => e.toJson()).toList()),
        );
        return list;
      } catch (e) {
        final stale = await _readCacheRaw(
          _fanDubCacheKey,
          _fanDubCacheTtlMs,
          allowStale: true,
        );
        if (stale != null) {
          try {
            return (jsonDecode(stale) as List)
                .whereType<Map<String, dynamic>>()
                .map(FanDubAnime.fromJson)
                .toList();
          } catch (_) {}
        }
        rethrow;
      }
    }();

    _fanDubInFlight = future;
    try {
      return await future;
    } finally {
      _fanDubInFlight = null;
    }
  }

  /// Best-effort AniList GraphQL enrichment (zero load on Supabase, 30-min cache).
  Future<AnimeExtraInfo?> fetchAnimeExtraInfo(String rawTitle) async {
    final cleanTitle = rawTitle
        .replaceAll(RegExp(r'\b(season|s)\s*\d+\b', caseSensitive: false), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (cleanTitle.isEmpty) return null;
    final key = cleanTitle.toLowerCase();
    final cached = _extraInfoCache[key];
    if (cached != null && !cached.isExpired(_extraCacheTtlMs)) {
      return cached.value;
    }

    try {
      const query = r'''
        query ($search: String) {
          Media(search: $search, type: ANIME, sort: SEARCH_MATCH) {
            averageScore
            format
            seasonYear
            duration
            episodes
            source
            title { native }
            studios(isMain: true) { nodes { name } }
          }
        }
      ''';
      final res = await _client
          .post(
            Uri.parse('https://graphql.anilist.co'),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'query': query,
              'variables': {'search': cleanTitle},
            }),
          )
          .timeout(const Duration(seconds: 6));
      if (res.statusCode < 200 || res.statusCode >= 300) {
        _extraInfoCache[key] = _CachedEntry(null);
        return null;
      }
      final media = (jsonDecode(res.body) as Map<String, dynamic>?)?['data']
          as Map<String, dynamic>?;
      final m = media?['Media'] as Map<String, dynamic>?;
      if (m == null) {
        _extraInfoCache[key] = _CachedEntry(null);
        return null;
      }
      final studioNodes = (m['studios']?['nodes'] as List?) ?? const [];
      final studioName = studioNodes.isNotEmpty
          ? (studioNodes.first['name'] ?? '').toString().trim()
          : '';
      final info = AnimeExtraInfo(
        score: (m['averageScore'] as num?)?.toInt(),
        format: (m['format'] ?? '').toString().replaceAll('_', ' ').trim(),
        studio: studioName,
        year: (m['seasonYear'] as num?)?.toInt(),
        durationMinutes: (m['duration'] as num?)?.toInt(),
        totalEpisodes: (m['episodes'] as num?)?.toInt(),
        source: (m['source'] ?? '').toString().replaceAll('_', ' ').trim(),
        nativeTitle: (m['title']?['native'] ?? '').toString().trim(),
      );
      _extraInfoCache[key] = _CachedEntry(info.hasAnyData ? info : null);
      return info.hasAnyData ? info : null;
    } catch (_) {
      return null;
    }
  }

  Future<List<EpisodeGroup>> fetchEpisodesForAnime(
    AnimeItem anime, {
    bool forceRefresh = false,
  }) async {
    final cacheKey = 'an:${anime.animeId}';
    if (!forceRefresh) {
      final cached = _episodeCache[cacheKey];
      if (cached != null && !cached.isExpired(_episodeCacheTtlMs)) {
        return cached.value;
      }
    }
    final results = await Future.wait([
      _safeGet('episodes', {
        'select': 'episode_number,episode_title,video_url',
        'anime_id': 'eq.${anime.animeId}',
        'order': 'episode_number.asc',
        'limit': '500',
      }),
      _safeGet('language_episodes', {
        'select': 'language,season_number,episode_number,episode_title,stream_url',
        'anime_id': 'eq.${anime.animeId}',
        'order': 'season_number.asc,episode_number.asc',
        'limit': '500',
      }),
      _safeGet('episode_links', {
        'select': 'episode_number,quality,language,stream_url,download_url',
        'anime_name': 'eq.${anime.title}',
        'order': 'episode_number.asc',
        'limit': '500',
      }),
    ]);

    final merged = mergeEpisodeRows(
      episodesRows: results[0],
      langRows: results[1],
      linkRows: results[2],
    );
    _episodeCache[cacheKey] = _CachedEntry(merged);
    return merged;
  }

  /// Merges rows from `language_episodes`, `episode_links`, and `episodes`
  /// without duplicating episodes when tables disagree on `season_number`
  /// (e.g. legacy tables lack a season column while `language_episodes` has S19)
  /// or repeat identical / mirror stream URLs.
  static List<EpisodeGroup> mergeEpisodeRows({
    required List<Map<String, dynamic>> episodesRows,
    required List<Map<String, dynamic>> langRows,
    required List<Map<String, dynamic>> linkRows,
  }) {
    final langSeasons = <int>{};
    for (final row in langRows) {
      final epNum = _toIntStatic(row['episode_number']);
      final url = (row['stream_url'] ?? '').toString().trim();
      if (epNum <= 0 || url.isEmpty) continue;
      final sn = _toIntStatic(row['season_number'], fallback: 1);
      langSeasons.add(sn > 0 ? sn : 1);
    }
    // If all language_episodes belong to one season (e.g. S19), assume legacy
    // tables without a season column belong to that same season.
    final defaultSeason = langSeasons.length == 1 ? langSeasons.first : 1;

    final map = <String, _EpBuilder>{};
    final urlToKey = <String, String>{};

    String resolveKey({
      required int season,
      required int epNum,
      required String normUrl,
      required bool allowUrlMatch,
    }) {
      if (allowUrlMatch && normUrl.isNotEmpty) {
        final matched = urlToKey[normUrl];
        if (matched != null) return matched;
      }
      return 'S$season-E$epNum';
    }

    // 1. Authoritative season-aware rows from language_episodes
    for (final row in langRows) {
      final epNum = _toIntStatic(row['episode_number']);
      final rawSeason = _toIntStatic(row['season_number'], fallback: 1);
      final season = rawSeason > 0 ? rawSeason : 1;
      final url = (row['stream_url'] ?? '').toString().trim();
      if (epNum <= 0 || url.isEmpty) continue;
      final normUrl = normalizeStreamUrl(url);
      final key = 'S$season-E$epNum';
      final lang = (row['language'] ?? 'Multi').toString().trim();
      final title = (row['episode_title'] ?? '').toString().trim();
      final b = map.putIfAbsent(
        key,
        () => _EpBuilder(epNum, season, title.isNotEmpty ? title : 'Episode $epNum'),
      );
      b.addSource(EpisodeSource(
        label: lang.isNotEmpty ? lang : 'Server',
        streamUrl: url,
        language: lang,
        seasonNumber: season,
      ));
      if (normUrl.isNotEmpty) urlToKey.putIfAbsent(normUrl, () => key);
    }

    // 2. Quality/download links from episode_links (inherit defaultSeason and
    // merge by normalized stream URL if it already exists under another season)
    for (final row in linkRows) {
      final epNum = _toIntStatic(row['episode_number']);
      final url = (row['stream_url'] ?? '').toString().trim();
      if (epNum <= 0 || url.isEmpty) continue;
      final normUrl = normalizeStreamUrl(url);
      final key = resolveKey(
        season: defaultSeason,
        epNum: epNum,
        normUrl: normUrl,
        allowUrlMatch: true,
      );
      final lang = (row['language'] ?? '').toString().trim();
      final quality = (row['quality'] ?? '').toString().trim();
      final dl = (row['download_url'] ?? '').toString().trim();
      final existing = map[key];
      final b = existing ??
          map.putIfAbsent(
            key,
            () => _EpBuilder(epNum, defaultSeason, 'Episode $epNum'),
          );
      final labelParts = [
        if (lang.isNotEmpty) lang,
        if (quality.isNotEmpty) quality,
      ];
      b.addSource(EpisodeSource(
        label: labelParts.isNotEmpty ? labelParts.join(' · ') : 'HD Stream',
        streamUrl: url,
        downloadUrl: dl,
        language: lang,
        quality: quality,
        seasonNumber: b.season,
      ));
      if (normUrl.isNotEmpty) urlToKey.putIfAbsent(normUrl, () => key);
    }

    // 3. Legacy rows from episodes table
    for (final row in episodesRows) {
      final epNum = _toIntStatic(row['episode_number']);
      final url = (row['video_url'] ?? '').toString().trim();
      if (epNum <= 0 || url.isEmpty) continue;
      final normUrl = normalizeStreamUrl(url);
      final key = resolveKey(
        season: defaultSeason,
        epNum: epNum,
        normUrl: normUrl,
        allowUrlMatch: true,
      );
      final title = (row['episode_title'] ?? '').toString().trim();
      final b = map.putIfAbsent(
        key,
        () => _EpBuilder(
          epNum,
          defaultSeason,
          title.isNotEmpty ? title : 'Episode $epNum',
        ),
      );
      b.addSource(EpisodeSource(
        label: _isDirectVideoUrlStatic(url)
            ? 'Direct HD'
            : 'Server ${b.sources.length + 1}',
        streamUrl: url,
        downloadUrl: _isDirectVideoUrlStatic(url) ? url : '',
        seasonNumber: b.season,
      ));
      if (normUrl.isNotEmpty) urlToKey.putIfAbsent(normUrl, () => key);
    }

    final list = map.values.map((b) => b.build()).toList()
      ..sort((a, b) {
        final sc = a.seasonNumber.compareTo(b.seasonNumber);
        return sc != 0 ? sc : a.episodeNumber.compareTo(b.episodeNumber);
      });
    return list;
  }

  static String normalizeStreamUrl(String raw) {
    final trimmed = raw.trim().toLowerCase().replaceAll(RegExp(r'/+$'), '');
    if (trimmed.isEmpty) return '';
    return trimmed
        .replaceFirst('http://', 'https://')
        .replaceAll('mobomark2021.com', 'abyssplayer.com');
  }

  static int _toIntStatic(dynamic v, {int fallback = 0}) {
    if (v is num) return v.toInt();
    return int.tryParse((v ?? '').toString()) ?? fallback;
  }

  static bool _isDirectVideoUrlStatic(String url) {
    final lower = url.toLowerCase();
    return lower.contains('.mp4') ||
        lower.contains('.m3u8') ||
        lower.contains('workers.dev') ||
        lower.contains('onjrnm.vip');
  }

  Future<List<EpisodeGroup>> fetchFanDubEpisodes(
    String fanDubAnimeId, {
    bool forceRefresh = false,
  }) async {
    final cacheKey = 'fd:$fanDubAnimeId';
    if (!forceRefresh) {
      final cached = _episodeCache[cacheKey];
      if (cached != null && !cached.isExpired(_episodeCacheTtlMs)) {
        return cached.value;
      }
    }
    final rows = await _safeGet('fan_dub_episodes', {
      'select': 'episode_number,episode_title,stream_url,download_url',
      'anime_id': 'eq.$fanDubAnimeId',
      'order': 'episode_number.asc',
      'limit': '500',
    });
    final map = <int, EpisodeGroup>{};
    for (final row in rows) {
      final epNum = _toInt(row['episode_number']);
      final url = (row['stream_url'] ?? '').toString().trim();
      if (epNum <= 0 || url.isEmpty) continue;
      if (map.containsKey(epNum)) continue;
      final title = (row['episode_title'] ?? 'Episode $epNum').toString().trim();
      final dl = (row['download_url'] ?? '').toString().trim();
      map[epNum] = EpisodeGroup(
        episodeNumber: epNum,
        title: title.isNotEmpty ? title : 'Episode $epNum',
        sources: [
          EpisodeSource(
            label: 'Hindi Fan Dub',
            streamUrl: url,
            downloadUrl: dl,
            language: 'Hindi',
          ),
        ],
      );
    }
    final list = map.values.toList()
      ..sort((a, b) => a.episodeNumber.compareTo(b.episodeNumber));
    _episodeCache[cacheKey] = _CachedEntry(list);
    return list;
  }

  Future<List<Map<String, dynamic>>> _safeGet(
    String table,
    Map<String, String> params,
  ) async {
    try {
      final uri = Uri.parse('$_base/rest/v1/$table').replace(
        queryParameters: params,
      );
      final res = await _getWithRetry(uri, headers: _headers());
      if (res.statusCode < 200 || res.statusCode >= 300) return const [];
      final decoded = jsonDecode(res.body);
      if (decoded is List) {
        return decoded.whereType<Map<String, dynamic>>().toList();
      }
      return const [];
    } catch (_) {
      return const [];
    }
  }

  int _toInt(dynamic v, {int fallback = 0}) {
    if (v is num) return v.toInt();
    return int.tryParse((v ?? '').toString()) ?? fallback;
  }

  // ---------- LIKES ----------

  Future<LikeSnapshot> fetchLikes({bool forceRefresh = false}) async {
    final voter = await getVoterId();
    if (!forceRefresh) {
      final cached = await _readCacheRaw(_likesCacheKey, _likesCacheTtlMs);
      if (cached != null) {
        try {
          final d = jsonDecode(cached) as Map<String, dynamic>;
          final rawCounts = d['counts'] as Map<String, dynamic>? ?? const {};
          final rawLiked = (d['liked'] as List?) ?? const [];
          final cachedVoter = d['voter'] as String? ?? '';
          if (cachedVoter == voter) {
            return LikeSnapshot(
              counts: rawCounts.map((k, v) => MapEntry(k, (v as num).toInt())),
              likedIds: rawLiked.map((e) => e.toString()).toSet(),
            );
          }
        } catch (_) {}
      }
    }
    if (_likesInFlight != null) return _likesInFlight!;

    final future = () async {
      final counts = <String, int>{};
      final liked = <String>{};
      int offset = 0;
      const pageSize = 1000;
      bool fetchedAny = false;
      while (offset < 5000) {
        try {
          final res = await _getWithRetry(
            Uri.parse('$_base/rest/v1/anime_likes').replace(
              queryParameters: {'select': 'anime_id,voter_id'},
            ),
            headers: {
              ..._headers(),
              'Range': '$offset-${offset + pageSize - 1}',
            },
          );
          if (res.statusCode < 200 || res.statusCode >= 300) break;
          final data = jsonDecode(res.body);
          if (data is! List || data.isEmpty) break;
          fetchedAny = true;
          for (final row in data.whereType<Map<String, dynamic>>()) {
            final id = (row['anime_id'] ?? '').toString();
            counts[id] = (counts[id] ?? 0) + 1;
            if (row['voter_id'] == voter) liked.add(id);
          }
          if (data.length < pageSize) break;
          offset += pageSize;
        } catch (_) {
          break;
        }
      }
      if (fetchedAny) {
        await _writeCacheRaw(
          _likesCacheKey,
          jsonEncode({
            'voter': voter,
            'counts': counts,
            'liked': liked.toList(),
          }),
        );
        return LikeSnapshot(counts: counts, likedIds: liked);
      }
      // Fallback to stale cache on spike/offline
      final stale = await _readCacheRaw(
        _likesCacheKey,
        _likesCacheTtlMs,
        allowStale: true,
      );
      if (stale != null) {
        try {
          final d = jsonDecode(stale) as Map<String, dynamic>;
          final rawCounts = d['counts'] as Map<String, dynamic>? ?? const {};
          final rawLiked = (d['liked'] as List?) ?? const [];
          return LikeSnapshot(
            counts: rawCounts.map((k, v) => MapEntry(k, (v as num).toInt())),
            likedIds: rawLiked.map((e) => e.toString()).toSet(),
          );
        } catch (_) {}
      }
      return LikeSnapshot(counts: counts, likedIds: liked);
    }();

    _likesInFlight = future;
    try {
      return await future;
    } finally {
      _likesInFlight = null;
    }
  }

  Future<bool> toggleLike(String animeId, bool currentlyLiked) async {
    final voter = await getVoterId();
    final token = _session?.accessToken;
    if (currentlyLiked) {
      final res = await _client.delete(
        Uri.parse('$_base/rest/v1/anime_likes').replace(
          queryParameters: {
            'anime_id': 'eq.$animeId',
            'voter_id': 'eq.$voter',
          },
        ),
        headers: _headers(token: token),
      );
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw AniStreamException(_err(res, 'Failed to remove like'));
      }
      return false;
    } else {
      final res = await _client.post(
        Uri.parse('$_base/rest/v1/anime_likes'),
        headers: {..._headers(token: token), 'Content-Type': 'application/json'},
        body: jsonEncode({'anime_id': animeId, 'voter_id': voter}),
      );
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw AniStreamException(_err(res, 'Failed to save like'));
      }
      return true;
    }
  }

  // ---------- COMMENTS & THREADED REPLIES ----------

  Future<List<CommentItem>> fetchComments(String animeId) async {
    final rows = await _safeGet('anime_comments', {
      'select': '*',
      'anime_id': 'eq.$animeId',
      'order': 'created_at.desc',
      'limit': '200',
    });
    final items = <CommentItem>[];
    for (final r in rows) {
      final path = (r['user_avatar_path'] as String?)?.trim();
      String? signed;
      if (path != null && path.isNotEmpty) {
        signed = await resolveAvatarUrl(path, null);
      }
      items.add(CommentItem.fromJson(r, _base, resolvedSignedAvatar: signed));
    }
    return items;
  }

  Future<void> postComment({
    required String animeId,
    required String text,
    String? parentId,
    String? replyToName,
  }) async {
    final s = await getSession();
    if (s == null) {
      throw const AniStreamException(
        'Please sign in from the Profile icon to post a comment or reply.',
      );
    }
    final cleanText = text.trim();
    if (cleanText.isEmpty) {
      throw const AniStreamException('Comment cannot be empty.');
    }
    if (cleanText.length > 1000) {
      throw const AniStreamException(
        'Comment must be 1000 characters or fewer.',
      );
    }
    final formattedText = (parentId != null && replyToName != null)
        ? CommentItem.formatReplyText(
            parentId: parentId,
            replyToName: replyToName,
            text: cleanText,
          )
        : cleanText;

    final res = await _client.post(
      Uri.parse('$_base/rest/v1/anime_comments'),
      headers: {
        ..._headers(token: s.accessToken),
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'anime_id': animeId,
        'user_id': s.userId,
        'user_name': s.displayName,
        'user_avatar_path': s.avatarPath,
        'user_avatar_url': s.avatarPath != null ? null : s.avatarUrl,
        'comment_text': formattedText,
      }),
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw AniStreamException(_err(res, 'Failed to post comment'));
    }
  }

  Future<void> deleteComment(String commentId) async {
    final s = await getSession();
    if (s == null) {
      throw const AniStreamException('Please sign in to delete a comment.');
    }
    final uri = Uri.parse('$_base/rest/v1/anime_comments').replace(
      queryParameters: {
        'id': 'eq.$commentId',
        'user_id': 'eq.${s.userId}',
      },
    );
    final res = await _client.delete(
      uri,
      headers: {
        ..._headers(token: s.accessToken),
        'Prefer': 'return=representation',
      },
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw AniStreamException(_err(res, 'Failed to delete comment'));
    }
    try {
      final decoded = jsonDecode(res.body);
      if (decoded is List && decoded.isEmpty) {
        throw const AniStreamException(
          'Could not delete this comment (you can only delete your own comments).',
        );
      }
    } on AniStreamException {
      rethrow;
    } catch (_) {}
  }

  // ---------- WATCH HISTORY (Local + Supabase Sync) ----------

  Future<List<WatchHistoryItem>> loadWatchHistory() async {
    final local = <WatchHistoryItem>[];
    final raw = await NativeBridge.readPref(_localHistoryKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final d = jsonDecode(raw);
        if (d is List) {
          local.addAll(
            d.whereType<Map<String, dynamic>>().map(WatchHistoryItem.fromJson),
          );
        }
      } catch (_) {}
    }
    return local;
  }

  Future<void> saveWatchHistory(WatchHistoryItem item) async {
    final current = await loadWatchHistory();
    current.removeWhere((e) => e.animeId == item.animeId);
    current.insert(0, item);
    if (current.length > 30) current.removeRange(30, current.length);
    await NativeBridge.writePref(
      _localHistoryKey,
      jsonEncode(current.map((e) => e.toJson()).toList()),
    );

    final s = await getSession();
    if (s != null && !item.isFanDub) {
      try {
        await _client.post(
          Uri.parse('$_base/rest/v1/watch_history').replace(
            queryParameters: {'on_conflict': 'user_id,anime_id'},
          ),
          headers: {
            ..._headers(token: s.accessToken),
            'Content-Type': 'application/json',
            'Prefer': 'resolution=merge-duplicates',
          },
          body: jsonEncode({
            'user_id': s.userId,
            'anime_id': item.animeId,
            'anime_title': item.title,
            'anime_thumbnail': item.thumbnailUrl,
            'episode_number': item.episodeNumber,
            'watched_at': item.watchedAt,
            'watch_url':
                '${AppConfig.siteBaseUrl}/watch.html?id=${item.animeId}&ep=${item.episodeNumber}',
          }),
        );
      } catch (_) {}
    }
  }

  // ---------- OWNER ANALYTICS & LIVE REPORT ----------

  Future<OwnerReport?> loadCachedOwnerReport() async {
    final s = await getSession();
    if (s == null || !s.isOwner) return null;
    final raw = await NativeBridge.readPref(_ownerReportCacheKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return OwnerReport.fromJson(decoded, _base, usedCache: true);
      }
    } catch (_) {}
    return null;
  }

  Future<int?> _fetchExactCount(
    String table, {
    String? token,
    bool allowAnonFallback = true,
  }) async {
    final uri = Uri.parse('$_base/rest/v1/$table').replace(
      queryParameters: {'select': '*'},
    );

    Future<int?> requestWith(String? tok) async {
      final res = await _getWithRetry(
        uri,
        headers: {
          ..._headers(token: tok),
          'Prefer': 'count=exact',
          'Range': '0-0',
        },
        maxRetries: 1,
      );
      if (res.statusCode == 401 || res.statusCode == 403) return -1;
      if (res.statusCode < 200 || res.statusCode >= 300) return null;
      final cr = res.headers['content-range'] ?? res.headers['Content-Range'] ?? '';
      final slash = cr.lastIndexOf('/');
      if (slash != -1) {
        final raw = cr.substring(slash + 1).trim();
        final parsed = int.tryParse(raw);
        if (parsed != null) return parsed;
      }
      return null;
    }

    try {
      var count = await requestWith(token);
      if (count == -1 && allowAnonFallback && token != null && token.isNotEmpty) {
        count = await requestWith(null);
      }
      if (count != null && count >= 0) return count;
    } catch (_) {}
    return null;
  }

  Future<({
    int total,
    String latestTag,
    int latestDownloads,
    List<({String tag, int downloads})> breakdown,
    String status,
    String? error,
  })> _fetchReleaseDownloads() async {
    try {
      int total = 0;
      String latestTag = '';
      int latestDl = 0;
      final breakdown = <({String tag, int downloads})>[];
      String? nextUrl =
          'https://api.github.com/repos/${AppConfig.githubRepo}/releases?per_page=100';
      int pages = 0;

      while (nextUrl != null && pages < 5) {
        pages++;
        final res = await _client
            .get(
              Uri.parse(nextUrl),
              headers: const {
                'Accept': 'application/vnd.github+json',
                'User-Agent': 'AniStream-App',
                'Cache-Control': 'no-cache',
              },
            )
            .timeout(const Duration(seconds: 12));

        if (res.statusCode == 403 || res.statusCode == 429) {
          final remaining =
              res.headers['x-ratelimit-remaining'] ?? res.headers['X-RateLimit-Remaining'];
          final isLimit = res.statusCode == 429 || remaining == '0';
          return (
            total: 0,
            latestTag: '',
            latestDownloads: 0,
            breakdown: const <({String tag, int downloads})>[],
            status: isLimit ? 'rate_limited' : 'error',
            error: isLimit
                ? 'GitHub API rate limit reached on this network. Showing last saved download count.'
                : 'GitHub API temporarily blocked (HTTP ${res.statusCode}).',
          );
        }

        if (res.statusCode < 200 || res.statusCode >= 300) {
          return (
            total: 0,
            latestTag: '',
            latestDownloads: 0,
            breakdown: const <({String tag, int downloads})>[],
            status: 'error',
            error: 'GitHub API error (HTTP ${res.statusCode}).',
          );
        }

        final list = jsonDecode(res.body);
        if (list is! List) break;
        for (final rel in list.whereType<Map<String, dynamic>>()) {
          final tag = (rel['tag_name'] ?? '').toString();
          final assets = (rel['assets'] as List?) ?? const [];
          int relDl = 0;
          for (final a in assets.whereType<Map<String, dynamic>>()) {
            final name = (a['name'] ?? '').toString().toLowerCase();
            if (name.endsWith('.apk')) {
              relDl += (a['download_count'] as num?)?.toInt() ?? 0;
            }
          }
          if (latestTag.isEmpty && tag.isNotEmpty) {
            latestTag = tag;
            latestDl = relDl;
          }
          total += relDl;
          if (tag.isNotEmpty) {
            breakdown.add((tag: tag, downloads: relDl));
          }
        }

        final link = res.headers['link'] ?? res.headers['Link'] ?? '';
        final nextMatch = RegExp(r'<([^>]+)>;\s*rel="next"').firstMatch(link);
        nextUrl = nextMatch?.group(1);
      }

      return (
        total: total,
        latestTag: latestTag,
        latestDownloads: latestDl,
        breakdown: breakdown,
        status: 'live',
        error: null,
      );
    } catch (_) {
      return (
        total: 0,
        latestTag: '',
        latestDownloads: 0,
        breakdown: const <({String tag, int downloads})>[],
        status: 'error',
        error: 'Could not reach GitHub Releases right now. Check your connection and retry.',
      );
    }
  }

  Future<OwnerReport> fetchOwnerReport() async {
    final s = await getSession();
    if (s == null || !s.isOwner) {
      throw const AniStreamException(
        'Owner report is restricted to the owner account.',
      );
    }

    final cached = await loadCachedOwnerReport();

    final countsFuture = Future.wait<int?>([
      _fetchExactCount('anime', token: s.accessToken),
      _fetchExactCount('episodes', token: s.accessToken),
      _fetchExactCount('language_episodes', token: s.accessToken),
      _fetchExactCount('episode_links', token: s.accessToken),
      _fetchExactCount('fan_dub_anime', token: s.accessToken),
      _fetchExactCount('fan_dub_episodes', token: s.accessToken),
      _fetchExactCount('anime_likes', token: s.accessToken),
      _fetchExactCount('anime_comments', token: s.accessToken),
      _fetchExactCount('watch_history', token: s.accessToken, allowAnonFallback: false),
      _fetchExactCount('profiles', token: s.accessToken, allowAnonFallback: false),
    ]);

    final dlFuture = _fetchReleaseDownloads();

    final commentsFuture = _safeGet('anime_comments', {
      'select': '*',
      'order': 'created_at.desc',
      'limit': '30',
    });

    final likesFuture = () async {
      final counts = <String, int>{};
      final voters = <String>{};
      int offset = 0;
      const pageSize = 1000;
      bool fetchedAny = false;
      while (offset < 5000) {
        try {
          final res = await _getWithRetry(
            Uri.parse('$_base/rest/v1/anime_likes').replace(
              queryParameters: {'select': 'anime_id,voter_id'},
            ),
            headers: {
              ..._headers(),
              'Range': '$offset-${offset + pageSize - 1}',
            },
            maxRetries: 1,
          );
          if (res.statusCode < 200 || res.statusCode >= 300) break;
          final data = jsonDecode(res.body);
          if (data is! List || data.isEmpty) break;
          fetchedAny = true;
          for (final r in data.whereType<Map<String, dynamic>>()) {
            final aid = (r['anime_id'] ?? '').toString();
            final vid = (r['voter_id'] ?? '').toString();
            if (aid.isNotEmpty) counts[aid] = (counts[aid] ?? 0) + 1;
            if (vid.isNotEmpty) voters.add(vid);
          }
          if (data.length < pageSize) break;
          offset += pageSize;
        } catch (_) {
          break;
        }
      }
      final top = counts.entries
          .map((e) => (animeId: e.key, likes: e.value))
          .toList()
        ..sort((a, b) => b.likes.compareTo(a.likes));
      return (
        ok: fetchedAny,
        uniqueVoters: voters.length,
        top: top.take(5).toList(),
      );
    }();

    final watchersFuture = () async {
      final watchers = <String>{};
      try {
        final uri = Uri.parse('$_base/rest/v1/watch_history').replace(
          queryParameters: {'select': 'user_id', 'limit': '2000'},
        );
        final res = await _getWithRetry(
          uri,
          headers: _headers(token: s.accessToken),
          maxRetries: 1,
        );
        if (res.statusCode >= 200 && res.statusCode < 300) {
          final data = jsonDecode(res.body);
          if (data is List) {
            for (final r in data.whereType<Map<String, dynamic>>()) {
              final uid = (r['user_id'] ?? '').toString();
              if (uid.isNotEmpty) watchers.add(uid);
            }
          }
        }
      } catch (_) {}
      return watchers.length;
    }();

    final usersFuture = () async {
      final users = <RegisteredUserSummary>[];
      try {
        final uri = Uri.parse('$_base/rest/v1/profiles').replace(
          queryParameters: {
            'select': 'id,name,avatar_url,updated_at',
            'order': 'updated_at.desc',
            'limit': '50',
          },
        );
        final res = await _getWithRetry(
          uri,
          headers: _headers(token: s.accessToken),
          maxRetries: 1,
        );
        if (res.statusCode >= 200 && res.statusCode < 300) {
          final data = jsonDecode(res.body);
          if (data is List) {
            for (final r in data.whereType<Map<String, dynamic>>()) {
              users.add(RegisteredUserSummary.fromJson(r));
            }
          }
        }
      } catch (_) {}
      return users;
    }();

    final results = await Future.wait<dynamic>([
      countsFuture,
      dlFuture,
      commentsFuture,
      likesFuture,
      watchersFuture,
      usersFuture,
    ]);

    final counts = results[0] as List<int?>;
    final dl = results[1] as ({
      int total,
      String latestTag,
      int latestDownloads,
      List<({String tag, int downloads})> breakdown,
      String status,
      String? error,
    });
    final commentRows = results[2] as List<Map<String, dynamic>>;
    final likesStats = results[3] as ({
      bool ok,
      int uniqueVoters,
      List<({String animeId, int likes})> top,
    });
    final uniqueWatchers = results[4] as int;
    final recentUsers = results[5] as List<RegisteredUserSummary>;

    final comments = commentRows
        .map((r) => CommentItem.fromJson(r, _base))
        .toList();

    final dlFailed = dl.status != 'live';
    final useCachedDownloads = dlFailed && cached != null && cached.totalDownloads > 0;
    final totalDownloads = useCachedDownloads ? cached.totalDownloads : dl.total;
    final latestTag = useCachedDownloads ? cached.latestReleaseTag : dl.latestTag;
    final latestDl = useCachedDownloads
        ? cached.latestReleaseDownloads
        : dl.latestDownloads;
    final breakdown = useCachedDownloads ? cached.releaseBreakdown : dl.breakdown;
    final dlStatus = useCachedDownloads ? 'cached' : dl.status;

    final report = OwnerReport(
      generatedAt: DateTime.now(),
      totalDownloads: totalDownloads,
      latestReleaseTag: latestTag,
      latestReleaseDownloads: latestDl,
      releaseBreakdown: breakdown,
      totalAnime: counts[0] ?? cached?.totalAnime ?? 0,
      totalEpisodes: counts[1] ?? cached?.totalEpisodes ?? 0,
      totalLangEpisodes: counts[2] ?? cached?.totalLangEpisodes ?? 0,
      totalEpisodeLinks: counts[3] ?? cached?.totalEpisodeLinks ?? 0,
      totalFanDubAnime: counts[4] ?? cached?.totalFanDubAnime ?? 0,
      totalFanDubEpisodes: counts[5] ?? cached?.totalFanDubEpisodes ?? 0,
      totalLikes: counts[6] ?? cached?.totalLikes ?? 0,
      uniqueLikers: likesStats.ok
          ? likesStats.uniqueVoters
          : (cached?.uniqueLikers ?? 0),
      totalComments: counts[7] ?? cached?.totalComments ?? 0,
      recentComments: comments.isNotEmpty
          ? comments
          : (cached?.recentComments ?? const []),
      totalEpisodeWatches: counts[8] ?? cached?.totalEpisodeWatches ?? 0,
      uniqueWatchers: uniqueWatchers > 0
          ? uniqueWatchers
          : (cached?.uniqueWatchers ?? 0),
      totalRegisteredUsers: (counts[9] != null && counts[9]! > 0)
          ? counts[9]!
          : (recentUsers.isNotEmpty
              ? recentUsers.length
              : (cached?.totalRegisteredUsers ?? 0)),
      topLikedAnime: likesStats.ok
          ? likesStats.top
          : (cached?.topLikedAnime ?? const []),
      recentUsers: recentUsers.isNotEmpty
          ? recentUsers
          : (cached?.recentUsers ?? const []),
      downloadsStatus: dlStatus,
      downloadsError: dl.error,
      usedCache: useCachedDownloads,
    );

    if (dl.status == 'live' || report.totalAnime > 0) {
      await NativeBridge.writePref(
        _ownerReportCacheKey,
        jsonEncode(report.toJson()),
      );
    }

    return report;
  }
}

class _EpBuilder {
  _EpBuilder(this.number, this.season, this.title);
  final int number;
  final int season;
  final String title;
  final List<EpisodeSource> sources = [];
  final Map<String, int> _seenNormUrls = {};

  void addSource(EpisodeSource s) {
    final norm = SupabaseService.normalizeStreamUrl(s.streamUrl);
    final existingIdx = _seenNormUrls[norm];
    if (existingIdx == null) {
      _seenNormUrls[norm] = sources.length;
      sources.add(s);
      return;
    }
    final cur = sources[existingIdx];
    final nextDl = cur.downloadUrl.isNotEmpty ? cur.downloadUrl : s.downloadUrl;
    final nextQual = cur.quality.isNotEmpty ? cur.quality : s.quality;
    final nextLang = cur.language.isNotEmpty ? cur.language : s.language;
    if (nextDl != cur.downloadUrl ||
        nextQual != cur.quality ||
        nextLang != cur.language) {
      sources[existingIdx] = EpisodeSource(
        label: cur.label,
        streamUrl: cur.streamUrl,
        downloadUrl: nextDl,
        language: nextLang,
        quality: nextQual,
        seasonNumber: cur.seasonNumber,
      );
    }
  }

  EpisodeGroup build() => EpisodeGroup(
        episodeNumber: number,
        seasonNumber: season,
        title: title,
        sources: sources,
      );
}

class _CachedEntry<T> {
  _CachedEntry(this.value) : createdAtMs = DateTime.now().millisecondsSinceEpoch;
  final T value;
  final int createdAtMs;

  bool isExpired(int ttlMs) =>
      DateTime.now().millisecondsSinceEpoch - createdAtMs > ttlMs;
}
