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
    this.adminReply,
    this.avatarUrl,
  });

  final String id;
  final String animeId;
  final String userName;
  final String commentText;
  final String createdAt;
  final String? adminReply;
  final String? avatarUrl;

  factory CommentItem.fromJson(Map<String, dynamic> json, String supabaseUrl) {
    final directAvatar = json['user_avatar_url'] as String?;
    final avatarPath = json['user_avatar_path'] as String?;
    String? resolved;
    if (directAvatar != null && directAvatar.trim().isNotEmpty) {
      resolved = directAvatar.trim();
    } else if (avatarPath != null && avatarPath.trim().isNotEmpty) {
      resolved = '$supabaseUrl/storage/v1/object/public/avatars/${avatarPath.trim()}';
    }
    return CommentItem(
      id: (json['id'] ?? '').toString(),
      animeId: (json['anime_id'] ?? '').toString(),
      userName: (json['user_name'] ?? 'Anime Fan').toString(),
      commentText: (json['comment_text'] ?? '').toString(),
      createdAt: (json['created_at'] ?? '').toString(),
      adminReply: (json['admin_reply'] as String?)?.trim().isEmpty == true
          ? null
          : json['admin_reply'] as String?,
      avatarUrl: resolved,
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
  });

  final String accessToken;
  final String refreshToken;
  final int expiresAt;
  final String userId;
  final String email;
  final String displayName;

  bool get isExpiringSoon =>
      expiresAt <= (DateTime.now().millisecondsSinceEpoch ~/ 1000) + 60;

  Map<String, dynamic> toJson() => {
        'access_token': accessToken,
        'refresh_token': refreshToken,
        'expires_at': expiresAt,
        'user_id': userId,
        'email': email,
        'display_name': displayName,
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
    final displayName = (json['display_name'] as String?) ??
        (meta?['full_name'] as String?) ??
        (meta?['name'] as String?) ??
        email.split('@').first;
    final expiresIn = (json['expires_in'] as num?)?.toInt() ?? 3600;
    final expiresAt = (json['expires_at'] as num?)?.toInt() ??
        ((DateTime.now().millisecondsSinceEpoch ~/ 1000) + expiresIn);
    return AuthSession(
      accessToken: accessToken,
      refreshToken: refreshToken,
      expiresAt: expiresAt,
      userId: userId,
      email: email,
      displayName: displayName.isEmpty ? 'Anime Fan' : displayName,
    );
  }
}
