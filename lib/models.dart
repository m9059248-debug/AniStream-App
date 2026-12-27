import 'config.dart';

/// Converts DiceBear SVG URLs to PNG so Flutter's native image decoder renders them,
/// and rejects non-HTTP(S) schemes for safety.
String normalizeAvatarDisplayUrl(String url) {
  final trimmed = url.trim();
  final lower = trimmed.toLowerCase();
  if (!lower.startsWith('https://') && !lower.startsWith('http://')) {
    return '';
  }
  if (lower.contains('api.dicebear.com/') && lower.contains('/svg')) {
    var updated = trimmed.replaceFirst(RegExp(r'/svg', caseSensitive: false), '/png');
    if (!updated.contains('size=')) {
      updated += updated.contains('?') ? '&size=256' : '?size=256';
    }
    return updated;
  }
  return trimmed;
}

/// Parses messy language strings (e.g. "Hindi-English-Japenese") plus loaded
/// episode languages into clean, deduplicated pills.
List<String> parseDisplayLanguages(
  String raw, [
  Iterable<String> episodeLanguages = const [],
]) {
  final result = <String>[];
  final seen = <String>{};

  void addNormalized(String token) {
    final clean = token
        .replaceAll(RegExp(r'#\w+'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (clean.isEmpty) return;
    final lower = clean.toLowerCase();

    final mapped = <String>[];
    if (lower.contains('hindi')) mapped.add('Hindi');
    if (lower.contains('english') || lower == 'eng') mapped.add('English');
    if (lower.contains('japan') ||
        lower.contains('japn') ||
        lower.contains('japen') ||
        lower == 'jpn' ||
        lower == 'sub') {
      mapped.add('Japanese');
    }
    if (lower.contains('tamil')) mapped.add('Tamil');
    if (lower.contains('telugu') || lower.contains('telglu')) {
      mapped.add('Telugu');
    }
    if (lower.contains('multi')) mapped.add('Multi Audio');

    if (mapped.isEmpty) {
      if (lower.length >= 3 && lower.length <= 18) {
        final titled = clean[0].toUpperCase() + clean.substring(1);
        if (seen.add(lower)) result.add(titled);
      }
      return;
    }

    for (final m in mapped) {
      if (seen.add(m.toLowerCase())) result.add(m);
    }
  }

  for (final lang in episodeLanguages) {
    for (final part in lang.split(RegExp(r'[,/|&-]+'))) {
      addNormalized(part);
    }
  }
  for (final part in raw.split(RegExp(r'[,/|&-]+'))) {
    addNormalized(part);
  }
  return result;
}

class AnimeItem {
  const AnimeItem({
    required this.animeId,
    required this.title,
    required this.thumbnailUrl,
    required this.bannerUrl,
    required this.description,
    required this.genre,
    required this.season,
    required this.language,
    required this.status,
    required this.createdAt,
  });

  final String animeId;
  final String title;
  final String thumbnailUrl;
  final String bannerUrl;
  final String description;
  final String genre;
  final String season;
  final String language;
  final String status;
  final String createdAt;

  String get displayBanner =>
      bannerUrl.trim().isNotEmpty ? bannerUrl.trim() : thumbnailUrl.trim();

  List<String> get genres => genre
      .split(',')
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toList();

  bool get isHindi => language.toLowerCase().contains('hindi');

  /// Matches website index.html isMovie(anime) logic.
  bool get isMovie =>
      season.toLowerCase().contains('movie') ||
      genre.toLowerCase().contains('movie');

  bool get isOngoing =>
      !isMovie && status.trim().toLowerCase() == 'ongoing';

  Map<String, dynamic> toJson() => {
        'anime_id': animeId,
        'title': title,
        'thumbnail_url': thumbnailUrl,
        'banner_url': bannerUrl,
        'description': description,
        'genre': genre,
        'season': season,
        'language': language,
        'status': status,
        'created_at': createdAt,
      };

  factory AnimeItem.fromJson(Map<String, dynamic> json) {
    return AnimeItem(
      animeId: (json['anime_id'] ?? json['id'] ?? '').toString(),
      title: (json['title'] ?? 'Untitled').toString(),
      thumbnailUrl: (json['thumbnail_url'] ?? '').toString(),
      bannerUrl: (json['banner_url'] ?? '').toString(),
      description: (json['description'] ?? '').toString(),
      genre: (json['genre'] ?? '').toString(),
      season: (json['season'] ?? '').toString(),
      language: (json['language'] ?? '').toString(),
      status: (json['status'] ?? '').toString(),
      createdAt: (json['created_at'] ?? '').toString(),
    );
  }
}

/// Optional extra metadata fetched from AniList (zero load on Supabase).
class AnimeExtraInfo {
  const AnimeExtraInfo({
    this.score,
    this.format = '',
    this.studio = '',
    this.year,
    this.durationMinutes,
    this.totalEpisodes,
    this.source = '',
    this.nativeTitle = '',
  });

  final int? score;
  final String format;
  final String studio;
  final int? year;
  final int? durationMinutes;
  final int? totalEpisodes;
  final String source;
  final String nativeTitle;

  bool get hasAnyData =>
      score != null ||
      format.isNotEmpty ||
      studio.isNotEmpty ||
      year != null ||
      durationMinutes != null ||
      source.isNotEmpty ||
      nativeTitle.isNotEmpty;
}

class EpisodeSource {
  const EpisodeSource({
    required this.label,
    required this.streamUrl,
    this.downloadUrl = '',
    this.language = '',
    this.quality = '',
    this.seasonNumber = 1,
  });

  final String label;
  final String streamUrl;
  final String downloadUrl;
  final String language;
  final String quality;
  final int seasonNumber;
}

class EpisodeGroup {
  const EpisodeGroup({
    required this.episodeNumber,
    required this.title,
    required this.sources,
    this.seasonNumber = 1,
  });

  final int episodeNumber;
  final String title;
  final int seasonNumber;
  final List<EpisodeSource> sources;

  EpisodeSource get primarySource => sources.first;
}

class FanDubAnime {
  const FanDubAnime({
    required this.id,
    required this.title,
    required this.slug,
    required this.thumbnailUrl,
    required this.bannerUrl,
    required this.description,
    required this.createdAt,
  });

  final String id;
  final String title;
  final String slug;
  final String thumbnailUrl;
  final String bannerUrl;
  final String description;
  final String createdAt;

  String get displayBanner =>
      bannerUrl.trim().isNotEmpty ? bannerUrl.trim() : thumbnailUrl.trim();

  AnimeItem toAnimeItem() => AnimeItem(
        animeId: id,
        title: title,
        thumbnailUrl: thumbnailUrl,
        bannerUrl: bannerUrl,
        description: description,
        genre: 'Fan Dub',
        season: 'Hindi Fan Dub',
        language: 'Hindi',
        status: 'Fan Dub',
        createdAt: createdAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'slug': slug,
        'thumbnail_url': thumbnailUrl,
        'banner_url': bannerUrl,
        'description': description,
        'created_at': createdAt,
      };

  factory FanDubAnime.fromJson(Map<String, dynamic> json) {
    return FanDubAnime(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? 'Fan Dub Anime').toString(),
      slug: (json['slug'] ?? '').toString(),
      thumbnailUrl: (json['thumbnail_url'] ?? '').toString(),
      bannerUrl: (json['banner_url'] ?? '').toString(),
      description: (json['description'] ?? '').toString(),
      createdAt: (json['created_at'] ?? '').toString(),
    );
  }
}

class CommentItem {
  const CommentItem({
    required this.id,
    required this.animeId,
    required this.userName,
    required this.commentText,
    required this.createdAt,
    this.userId = '',
    this.adminReply,
    this.avatarUrl,
    this.avatarPath,
    this.parentId,
    this.replyToName,
    this.displayText,
  });

  static final RegExp replyPrefixRegex = RegExp(
    r'^\[reply:([^:\]]+):@([^\]]+)\]\s*(.*)$',
    dotAll: true,
  );

  final String id;
  final String animeId;
  final String userName;
  final String commentText;
  final String createdAt;
  final String userId;
  final String? adminReply;
  final String? avatarUrl;
  final String? avatarPath;
  final String? parentId;
  final String? replyToName;
  final String? displayText;

  bool get isReply => parentId != null && parentId!.isNotEmpty;
  String get body => displayText ?? commentText;
  bool canDelete(String? currentUserId) =>
      currentUserId != null &&
      currentUserId.isNotEmpty &&
      userId.isNotEmpty &&
      userId == currentUserId;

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

  static String formatReplyText({
    required String parentId,
    required String replyToName,
    required String text,
  }) {
    final cleanName = replyToName.replaceAll(']', '').replaceAll(':', ' ').trim();
    return '[reply:$parentId:@$cleanName] ${text.trim()}';
  }

  factory CommentItem.fromJson(
    Map<String, dynamic> json,
    String supabaseUrl, {
    String? resolvedSignedAvatar,
  }) {
    final rawText = (json['comment_text'] ?? '').toString();
    final replyMatch = replyPrefixRegex.firstMatch(rawText);
    final parentId = replyMatch?.group(1)?.trim();
    final replyToName = replyMatch?.group(2)?.trim();
    final cleanBody = replyMatch != null
        ? (replyMatch.group(3) ?? '').trim()
        : rawText;

    final directAvatar = json['user_avatar_url'] as String?;
    final avatarPath = (json['user_avatar_path'] as String?)?.trim();
    String? resolved;
    if (resolvedSignedAvatar != null && resolvedSignedAvatar.isNotEmpty) {
      resolved = resolvedSignedAvatar;
    } else if (directAvatar != null && directAvatar.trim().isNotEmpty) {
      final norm = normalizeAvatarDisplayUrl(directAvatar.trim());
      resolved = norm.isNotEmpty ? norm : null;
    } else if (avatarPath != null && avatarPath.isNotEmpty) {
      resolved = '$supabaseUrl/storage/v1/object/public/avatars/$avatarPath';
    }
    return CommentItem(
      id: (json['id'] ?? '').toString(),
      animeId: (json['anime_id'] ?? '').toString(),
      userName: (json['user_name'] ?? 'Anime Fan').toString(),
      commentText: rawText,
      createdAt: (json['created_at'] ?? '').toString(),
      userId: (json['user_id'] ?? '').toString().trim(),
      adminReply: (json['admin_reply'] as String?)?.trim().isEmpty == true
          ? null
          : json['admin_reply'] as String?,
      avatarUrl: resolved,
      avatarPath: (avatarPath != null && avatarPath.isNotEmpty) ? avatarPath : null,
      parentId: parentId,
      replyToName: replyToName,
      displayText: cleanBody,
    );
  }
}

class WatchHistoryItem {
  const WatchHistoryItem({
    required this.animeId,
    required this.title,
    required this.thumbnailUrl,
    required this.episodeNumber,
    required this.watchedAt,
    this.isFanDub = false,
  });

  final String animeId;
  final String title;
  final String thumbnailUrl;
  final int episodeNumber;
  final String watchedAt;
  final bool isFanDub;

  Map<String, dynamic> toJson() => {
        'anime_id': animeId,
        'anime_title': title,
        'anime_thumbnail': thumbnailUrl,
        'episode_number': episodeNumber,
        'watched_at': watchedAt,
        'is_fan_dub': isFanDub,
      };

  factory WatchHistoryItem.fromJson(Map<String, dynamic> json) {
    return WatchHistoryItem(
      animeId: (json['anime_id'] ?? '').toString(),
      title: (json['anime_title'] ?? 'Anime').toString(),
      thumbnailUrl: (json['anime_thumbnail'] ?? '').toString(),
      episodeNumber: (json['episode_number'] is num)
          ? (json['episode_number'] as num).toInt()
          : (int.tryParse((json['episode_number'] ?? '1').toString()) ?? 1),
      watchedAt: (json['watched_at'] ?? '').toString(),
      isFanDub: json['is_fan_dub'] == true,
    );
  }
}

class AuthSession {
  const AuthSession({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresAt,
    required this.userId,
    required this.email,
    required this.displayName,
    this.username = '',
    this.bio = '',
    this.avatarPath,
    this.avatarUrl,
    this.coverPath,
    this.coverUrl,
    this.joinedAt = '',
  });

  final String accessToken;
  final String refreshToken;
  final int expiresAt;
  final String userId;
  final String email;
  final String displayName;
  final String username;
  final String bio;
  final String? avatarPath;
  final String? avatarUrl;
  final String? coverPath;
  final String? coverUrl;
  final String joinedAt;

  bool get isExpiringSoon =>
      expiresAt <= (DateTime.now().millisecondsSinceEpoch ~/ 1000) + 60;

  bool get isOwner =>
      email.trim().toLowerCase() == AppConfig.ownerEmail.trim().toLowerCase();

  AuthSession copyWith({
    String? accessToken,
    String? refreshToken,
    int? expiresAt,
    String? displayName,
    String? username,
    String? bio,
    String? avatarPath,
    String? avatarUrl,
    String? coverPath,
    String? coverUrl,
    bool clearAvatarPath = false,
    bool clearAvatarUrl = false,
    bool clearCoverPath = false,
    bool clearCoverUrl = false,
  }) {
    return AuthSession(
      accessToken: accessToken ?? this.accessToken,
      refreshToken: refreshToken ?? this.refreshToken,
      expiresAt: expiresAt ?? this.expiresAt,
      userId: userId,
      email: email,
      displayName: displayName ?? this.displayName,
      username: username ?? this.username,
      bio: bio ?? this.bio,
      avatarPath: clearAvatarPath ? null : (avatarPath ?? this.avatarPath),
      avatarUrl: clearAvatarUrl ? null : (avatarUrl ?? this.avatarUrl),
      coverPath: clearCoverPath ? null : (coverPath ?? this.coverPath),
      coverUrl: clearCoverUrl ? null : (coverUrl ?? this.coverUrl),
      joinedAt: joinedAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'access_token': accessToken,
        'refresh_token': refreshToken,
        'expires_at': expiresAt,
        'user_id': userId,
        'email': email,
        'display_name': displayName,
        'username': username,
        'bio': bio,
        'avatar_path': avatarPath,
        'avatar_url': avatarUrl,
        'cover_path': coverPath,
        'cover_url': coverUrl,
        'joined_at': joinedAt,
      };

  static AuthSession? fromJson(Map<String, dynamic> json) {
    final accessToken = json['access_token'] as String?;
    final refreshToken = json['refresh_token'] as String?;
    final user = json['user'] as Map<String, dynamic>?;
    final userId = (json['user_id'] as String?) ?? (user?['id'] as String?);
    if (accessToken == null || refreshToken == null || userId == null) {
      return null;
    }
    final email = (json['email'] as String?) ?? (user?['email'] as String?) ?? '';
    final meta = user?['user_metadata'] as Map<String, dynamic>?;
    final rawName = (json['display_name'] as String?) ??
        (meta?['full_name'] as String?) ??
        (meta?['name'] as String?) ??
        (meta?['username'] as String?) ??
        email.split('@').first;
    final username = (json['username'] as String?) ??
        (meta?['username'] as String?) ??
        '';
    final bio = (json['bio'] as String?) ?? (meta?['bio'] as String?) ?? '';
    final avatarPath = (json['avatar_path'] as String?) ??
        (meta?['avatar_path'] as String?);
    final avatarUrl = (json['avatar_url'] as String?) ??
        (meta?['avatar_url'] as String?) ??
        (meta?['picture'] as String?);
    final coverPath = (json['cover_path'] as String?) ??
        (meta?['cover_path'] as String?);
    final coverUrl = (json['cover_url'] as String?) ??
        (meta?['cover_url'] as String?);
    final joinedAt = (json['joined_at'] as String?) ??
        (user?['created_at'] as String?) ??
        '';
    final expiresIn = (json['expires_in'] as num?)?.toInt() ?? 3600;
    final expiresAt = (json['expires_at'] as num?)?.toInt() ??
        ((DateTime.now().millisecondsSinceEpoch ~/ 1000) + expiresIn);
    return AuthSession(
      accessToken: accessToken,
      refreshToken: refreshToken,
      expiresAt: expiresAt,
      userId: userId,
      email: email,
      displayName: rawName.trim().isEmpty ? 'Anime Fan' : rawName.trim(),
      username: username.trim(),
      bio: bio.trim(),
      avatarPath: (avatarPath != null && avatarPath.trim().isNotEmpty)
          ? avatarPath.trim()
          : null,
      avatarUrl: (avatarUrl != null && avatarUrl.trim().isNotEmpty)
          ? avatarUrl.trim()
          : null,
      coverPath: (coverPath != null && coverPath.trim().isNotEmpty)
          ? coverPath.trim()
          : null,
      coverUrl: (coverUrl != null && coverUrl.trim().isNotEmpty)
          ? coverUrl.trim()
          : null,
      joinedAt: joinedAt,
    );
  }
}

/// Real live app analytics aggregated from Supabase & GitHub Releases API.
class OwnerReport {
  const OwnerReport({
    required this.generatedAt,
    required this.totalDownloads,
    required this.latestReleaseTag,
    required this.latestReleaseDownloads,
    required this.releaseBreakdown,
    required this.totalAnime,
    required this.totalEpisodes,
    required this.totalLangEpisodes,
    required this.totalEpisodeLinks,
    required this.totalFanDubAnime,
    required this.totalFanDubEpisodes,
    required this.totalLikes,
    required this.uniqueLikers,
    required this.totalComments,
    required this.recentComments,
    required this.totalEpisodeWatches,
    required this.uniqueWatchers,
    required this.totalRegisteredUsers,
    required this.topLikedAnime,
  });

  final DateTime generatedAt;
  final int totalDownloads;
  final String latestReleaseTag;
  final int latestReleaseDownloads;
  final List<({String tag, int downloads})> releaseBreakdown;
  final int totalAnime;
  final int totalEpisodes;
  final int totalLangEpisodes;
  final int totalEpisodeLinks;
  final int totalFanDubAnime;
  final int totalFanDubEpisodes;
  final int totalLikes;
  final int uniqueLikers;
  final int totalComments;
  final List<CommentItem> recentComments;
  final int totalEpisodeWatches;
  final int uniqueWatchers;
  final int totalRegisteredUsers;
  final List<({String animeId, int likes})> topLikedAnime;
}
