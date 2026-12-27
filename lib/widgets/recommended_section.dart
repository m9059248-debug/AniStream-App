import 'package:material_ui/material_ui.dart';

import '../config.dart';
import '../models.dart';
import 'anime_card.dart';

/// Ranks candidate anime by genre overlap, format (movie/series), language,
/// status, like count, and recency, returning up to [limit] recommendations
/// (excluding [current] itself).
List<AnimeItem> buildRecommendedAnime({
  required AnimeItem current,
  required List<AnimeItem> allAnime,
  Map<String, int> likeCounts = const {},
  int limit = 12,
}) {
  final currentGenres =
      current.genres.map((g) => g.toLowerCase()).toSet();
  final currentLangs = current.language
      .split(',')
      .map((l) => l.trim().toLowerCase())
      .where((l) => l.isNotEmpty)
      .toSet();
  final currentStatus = current.status.trim().toLowerCase();

  final candidates = allAnime
      .where((a) => a.animeId != current.animeId)
      .toList();

  final scored = <_ScoredAnime>[];
  for (final a in candidates) {
    int score = 0;

    // Matching genres carry highest weight
    for (final g in a.genres) {
      if (currentGenres.contains(g.toLowerCase())) {
        score += 5;
      }
    }

    // Same format (movie recommends movie, series recommends series)
    if (a.isMovie == current.isMovie) {
      score += 4;
    }

    // Matching language tokens (Hindi, English, etc.)
    for (final l in a.language.split(',')) {
      final token = l.trim().toLowerCase();
      if (token.isNotEmpty && currentLangs.contains(token)) {
        score += 2;
      }
    }

    // Same airing status
    if (currentStatus.isNotEmpty &&
        a.status.trim().toLowerCase() == currentStatus) {
      score += 1;
    }

    scored.add(_ScoredAnime(
      anime: a,
      score: score,
      likes: likeCounts[a.animeId] ?? 0,
    ));
  }

  scored.sort((a, b) {
    final sc = b.score.compareTo(a.score);
    if (sc != 0) return sc;
    final lc = b.likes.compareTo(a.likes);
    if (lc != 0) return lc;
    return b.anime.createdAt.compareTo(a.anime.createdAt);
  });

  return scored.take(limit).map((e) => e.anime).toList();
}

class _ScoredAnime {
  const _ScoredAnime({
    required this.anime,
    required this.score,
    required this.likes,
  });

  final AnimeItem anime;
  final int score;
  final int likes;
}

/// Reusable single-row horizontal poster strip (`| | | | | |`) shown at the
/// bottom of Details & Watch screens.
class RecommendedAnimeSection extends StatelessWidget {
  const RecommendedAnimeSection({
    super.key,
    required this.items,
    required this.likeCounts,
    required this.likedIds,
    required this.onOpenAnime,
    this.title = 'Recommended for You',
  });

  final List<AnimeItem> items;
  final Map<String, int> likeCounts;
  final Set<String> likedIds;
  final void Function(AnimeItem anime) onOpenAnime;
  final String title;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = Color(isDark ? AppConfig.textDark : AppConfig.textLight);
    final line = Color(isDark ? AppConfig.lineDark : AppConfig.lineLight);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 3.5,
              height: 16,
              decoration: BoxDecoration(
                color: const Color(AppConfig.accent),
                borderRadius: BorderRadius.circular(99),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  color: textColor,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : Colors.black.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: line),
              ),
              child: Text(
                '${items.length}',
                style: TextStyle(
                  color: textColor,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 204,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 1),
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (_, i) {
              final anime = items[i];
              return SizedBox(
                width: 118,
                child: AnimeCard(
                  anime: anime,
                  badgeText: anime.isMovie
                      ? 'MOVIE'
                      : (anime.isOngoing ? 'ONGOING' : null),
                  likeCount: likeCounts[anime.animeId] ?? 0,
                  isLiked: likedIds.contains(anime.animeId),
                  onTap: () => onOpenAnime(anime),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
