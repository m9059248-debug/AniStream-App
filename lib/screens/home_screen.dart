import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../config.dart';
import '../models.dart';
import '../widgets/anime_card.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.animeList,
    required this.likeCounts,
    required this.likedIds,
    required this.watchHistory,
    required this.loading,
    required this.error,
    required this.onRefresh,
    required this.onOpenAnime,
    required this.onToggleLike,
    required this.onOpenSearch,
  });

  final List<AnimeItem> animeList;
  final Map<String, int> likeCounts;
  final Set<String> likedIds;
  final List<WatchHistoryItem> watchHistory;
  final bool loading;
  final String? error;
  final Future<void> Function() onRefresh;
  final void Function(AnimeItem anime) onOpenAnime;
  final void Function(AnimeItem anime) onToggleLike;
  final VoidCallback onOpenSearch;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final PageController _heroController = PageController();
  int _heroIndex = 0;
  String _selectedGenre = 'All';
  Timer? _heroTimer;

  List<AnimeItem> get _heroItems {
    final withBanner = widget.animeList
        .where((a) => a.bannerUrl.trim().isNotEmpty)
        .take(6)
        .toList();
    if (withBanner.isNotEmpty) return withBanner;
    return widget.animeList.take(5).toList();
  }

  List<String> get _genres {
    final counts = <String, int>{};
    for (final a in widget.animeList) {
      for (final g in a.genres) {
        counts[g] = (counts[g] ?? 0) + 1;
      }
    }
    final sorted = counts.keys.toList()
      ..sort((a, b) => (counts[b] ?? 0).compareTo(counts[a] ?? 0));
    return ['All', ...sorted.take(10)];
  }

  List<AnimeItem> get _filteredAnime {
    if (_selectedGenre == 'All') return widget.animeList;
    return widget.animeList
        .where((a) => a.genres.any(
              (g) => g.toLowerCase() == _selectedGenre.toLowerCase(),
            ))
        .toList();
  }

  @override
  void initState() {
    super.initState();
    _heroTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      final count = _heroItems.length;
      if (count <= 1 || !_heroController.hasClients) return;
      final next = (_heroIndex + 1) % count;
      _heroController.animateToPage(
        next,
        duration: const Duration(milliseconds: 420),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  void dispose() {
    _heroTimer?.cancel();
    _heroController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = Color(isDark ? AppConfig.textDark : AppConfig.textLight);
    final mutedColor = Color(isDark ? AppConfig.mutedDark : AppConfig.mutedLight);

    if (widget.loading && widget.animeList.isEmpty) {
      return const Center(
        child: CircularProgressIndicator(color: Color(AppConfig.accent)),
      );
    }

    if (widget.error != null && widget.animeList.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Image.asset('assets/icon.png', width: 64, height: 64),
              const SizedBox(height: 14),
              Text(
                'Data load nahi hua',
                style: TextStyle(
                  color: textColor,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                widget.error!,
                textAlign: TextAlign.center,
                style: TextStyle(color: mutedColor, fontSize: 13),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: widget.onRefresh,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(AppConfig.accent),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 28,
                    vertical: 12,
                  ),
                ),
                child: const Text(
                  'Retry',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final heroItems = _heroItems;
    final filtered = _filteredAnime;
    final trending = [...widget.animeList]
      ..sort((a, b) =>
          (widget.likeCounts[b.animeId] ?? 0)
              .compareTo(widget.likeCounts[a.animeId] ?? 0));

    return RefreshIndicator(
      color: const Color(AppConfig.accent),
      backgroundColor: Color(isDark ? AppConfig.surfaceDark : AppConfig.surfaceLight),
      onRefresh: widget.onRefresh,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          // Hero Carousel
          if (heroItems.isNotEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
                child: _buildHero(heroItems),
              ),
            ),

          // Continue Watching
          if (widget.watchHistory.isNotEmpty) ...[
            SliverToBoxAdapter(
              child: _SectionHeader(
                title: 'Continue Watching',
                textColor: textColor,
              ),
            ),
            SliverToBoxAdapter(
              child: SizedBox(
                height: 108,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  itemCount: widget.watchHistory.take(10).length,
                  separatorBuilder: (_, _) => const SizedBox(width: 10),
                  itemBuilder: (context, i) {
                    final h = widget.watchHistory[i];
                    final match = widget.animeList
                        .where((a) => a.animeId == h.animeId)
                        .firstOrNull;
                    return GestureDetector(
                      onTap: () {
                        if (match != null) widget.onOpenAnime(match);
                      },
                      child: Container(
                        width: 210,
                        decoration: BoxDecoration(
                          color: Color(isDark ? AppConfig.cardDark : AppConfig.cardLight),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: Color(isDark ? AppConfig.lineDark : AppConfig.lineLight),
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Row(
                          children: [
                            SizedBox(
                              width: 74,
                              height: 108,
                              child: h.thumbnailUrl.isNotEmpty
                                  ? Image.network(
                                      h.thumbnailUrl,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, _, _) => const ColoredBox(
                                        color: Color(AppConfig.surface2Dark),
                                      ),
                                    )
                                  : const ColoredBox(
                                      color: Color(AppConfig.surface2Dark),
                                    ),
                            ),
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.all(10),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      h.title,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: textColor,
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 7,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(AppConfig.accent)
                                            .withValues(alpha: 0.16),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        'EP ${h.episodeNumber}',
                                        style: const TextStyle(
                                          color: Color(AppConfig.accent2),
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ],

          // Trending Horizontal Row
          if (trending.isNotEmpty) ...[
            SliverToBoxAdapter(
              child: _SectionHeader(
                title: 'Trending Now',
                textColor: textColor,
              ),
            ),
            SliverToBoxAdapter(
              child: SizedBox(
                height: 214,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  itemCount: trending.take(12).length,
                  separatorBuilder: (_, _) => const SizedBox(width: 10),
                  itemBuilder: (context, i) {
                    final anime = trending[i];
                    return SizedBox(
                      width: 128,
                      child: AnimeCard(
                        anime: anime,
                        badgeText: '#${i + 1}',
                        likeCount: widget.likeCounts[anime.animeId] ?? 0,
                        isLiked: widget.likedIds.contains(anime.animeId),
                        onTap: () => widget.onOpenAnime(anime),
                      ),
                    );
                  },
                ),
              ),
            ),
          ],

          // Genre Chips
          SliverToBoxAdapter(
            child: _SectionHeader(
              title: 'Browse Anime',
              textColor: textColor,
              trailing: Text(
                '${filtered.length} titles',
                style: TextStyle(color: mutedColor, fontSize: 12),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: SizedBox(
              height: 36,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                itemCount: _genres.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, i) {
                  final g = _genres[i];
                  final selected = g == _selectedGenre;
                  return ChoiceChip(
                    label: Text(g),
                    selected: selected,
                    onSelected: (_) => setState(() => _selectedGenre = g),
                    showCheckmark: false,
                    labelStyle: TextStyle(
                      color: selected ? Colors.white : mutedColor,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                    selectedColor: const Color(AppConfig.accent),
                    backgroundColor: Color(
                      isDark ? AppConfig.surface2Dark : AppConfig.surfaceLight,
                    ),
                    side: BorderSide(
                      color: selected
                          ? const Color(AppConfig.accent)
                          : Color(isDark ? AppConfig.lineDark : AppConfig.lineLight),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(999),
                    ),
                    visualDensity: VisualDensity.compact,
                  );
                },
              ),
            ),
          ),

          // All Anime Grid
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                crossAxisSpacing: 10,
                mainAxisSpacing: 12,
                childAspectRatio: 0.60,
              ),
              delegate: SliverChildBuilderDelegate(
                (context, i) {
                  final anime = filtered[i];
                  return AnimeCard(
                    anime: anime,
                    likeCount: widget.likeCounts[anime.animeId] ?? 0,
                    isLiked: widget.likedIds.contains(anime.animeId),
                    onTap: () => widget.onOpenAnime(anime),
                  );
                },
                childCount: filtered.length,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHero(List<AnimeItem> items) {
    return SizedBox(
      height: 204,
      child: Stack(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: PageView.builder(
              controller: _heroController,
              itemCount: items.length,
              onPageChanged: (i) => setState(() => _heroIndex = i),
              itemBuilder: (context, i) {
                final anime = items[i];
                final liked = widget.likedIds.contains(anime.animeId);
                return GestureDetector(
                  onTap: () => widget.onOpenAnime(anime),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Image.network(
                        anime.displayBanner,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const ColoredBox(
                          color: Color(AppConfig.surface2Dark),
                        ),
                      ),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.black.withValues(alpha: 0.12),
                              Colors.black.withValues(alpha: 0.88),
                            ],
                          ),
                        ),
                      ),
                      Positioned(
                        left: 14,
                        right: 14,
                        bottom: 14,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (anime.isHindi)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(AppConfig.accent),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: const Text(
                                  'HINDI DUB',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            const SizedBox(height: 6),
                            Text(
                              anime.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                height: 1.15,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                ElevatedButton.icon(
                                  onPressed: () => widget.onOpenAnime(anime),
                                  icon: const Icon(Icons.play_arrow_rounded, size: 18),
                                  label: const Text(
                                    'Watch Now',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(AppConfig.accent),
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 8,
                                    ),
                                    minimumSize: const Size(0, 34),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                IconButton(
                                  onPressed: () => widget.onToggleLike(anime),
                                  icon: Icon(
                                    liked
                                        ? Icons.favorite_rounded
                                        : Icons.favorite_border_rounded,
                                    color: liked
                                        ? const Color(AppConfig.accent2)
                                        : Colors.white,
                                    size: 20,
                                  ),
                                  style: IconButton.styleFrom(
                                    backgroundColor:
                                        Colors.white.withValues(alpha: 0.16),
                                    minimumSize: const Size(36, 36),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          // Dots indicator
          Positioned(
            right: 14,
            bottom: 16,
            child: Row(
              children: List.generate(items.length, (i) {
                final active = i == _heroIndex;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  margin: const EdgeInsets.only(left: 4),
                  width: active ? 16 : 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: active
                        ? const Color(AppConfig.accent)
                        : Colors.white.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(999),
                  ),
                );
              }),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    required this.textColor,
    this.trailing,
  });

  final String title;
  final Color textColor;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 18, 14, 10),
      child: Row(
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
                fontSize: 15.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}
