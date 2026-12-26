import 'package:material_ui/material_ui.dart';

import '../config.dart';
import '../models.dart';
import '../widgets/anime_card.dart';

class CatalogScreen extends StatefulWidget {
  const CatalogScreen({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.emptyText,
    required this.items,
    required this.likeCounts,
    required this.likedIds,
    required this.loading,
    required this.onRefresh,
    required this.onOpenAnime,
    this.badgeBuilder,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final String emptyText;
  final List<AnimeItem> items;
  final Map<String, int> likeCounts;
  final Set<String> likedIds;
  final bool loading;
  final Future<void> Function() onRefresh;
  final void Function(AnimeItem anime) onOpenAnime;
  final String? Function(AnimeItem anime)? badgeBuilder;

  @override
  State<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends State<CatalogScreen> {
  String _selectedGenre = 'All';

  List<String> get _genres {
    final counts = <String, int>{};
    for (final a in widget.items) {
      for (final g in a.genres) {
        counts[g] = (counts[g] ?? 0) + 1;
      }
    }
    final sorted = counts.keys.toList()
      ..sort((a, b) => (counts[b] ?? 0).compareTo(counts[a] ?? 0));
    return ['All', ...sorted.take(8)];
  }

  List<AnimeItem> get _filtered {
    if (_selectedGenre == 'All') return widget.items;
    return widget.items
        .where((a) => a.genres.any(
              (g) => g.toLowerCase() == _selectedGenre.toLowerCase(),
            ))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = Color(isDark ? AppConfig.textDark : AppConfig.textLight);
    final muted = Color(isDark ? AppConfig.mutedDark : AppConfig.mutedLight);
    final line = Color(isDark ? AppConfig.lineDark : AppConfig.lineLight);

    if (widget.loading && widget.items.isEmpty) {
      return const Center(
        child: CircularProgressIndicator(color: Color(AppConfig.accent)),
      );
    }

    final list = _filtered;

    return RefreshIndicator(
      color: const Color(AppConfig.accent),
      onRefresh: widget.onRefresh,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: const Color(AppConfig.accent).withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(
                        color: const Color(0xFFFF7896).withValues(alpha: 0.45),
                      ),
                    ),
                    child: Icon(
                      widget.icon,
                      color: const Color(AppConfig.accent2),
                      size: 19,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.title,
                          style: TextStyle(
                            color: textColor,
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          widget.subtitle,
                          style: TextStyle(color: muted, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : Colors.black.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: line),
                    ),
                    child: Text(
                      '${list.length}',
                      style: TextStyle(
                        color: textColor,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          if (_genres.length > 2)
            SliverToBoxAdapter(
              child: SizedBox(
                height: 44,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(14, 6, 14, 2),
                  itemCount: _genres.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (_, i) {
                    final g = _genres[i];
                    final selected = g == _selectedGenre;
                    return GestureDetector(
                      onTap: () => setState(() => _selectedGenre = g),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        padding: const EdgeInsets.symmetric(horizontal: 13),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: selected
                              ? const Color(AppConfig.accent)
                                  .withValues(alpha: 0.56)
                              : (isDark
                                  ? Colors.white.withValues(alpha: 0.08)
                                  : Colors.white.withValues(alpha: 0.72)),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: selected
                                ? const Color(0xFFFF7896).withValues(alpha: 0.65)
                                : line,
                          ),
                        ),
                        child: Text(
                          g,
                          style: TextStyle(
                            color: selected ? Colors.white : muted,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),

          if (list.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 72, horizontal: 24),
                child: Text(
                  widget.emptyText,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: muted, fontSize: 14),
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 96),
              sliver: SliverGrid(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 12,
                  childAspectRatio: 0.60,
                ),
                delegate: SliverChildBuilderDelegate(
                  (context, i) {
                    final anime = list[i];
                    return AnimeCard(
                      anime: anime,
                      badgeText: widget.badgeBuilder?.call(anime),
                      likeCount: widget.likeCounts[anime.animeId] ?? 0,
                      isLiked: widget.likedIds.contains(anime.animeId),
                      onTap: () => widget.onOpenAnime(anime),
                    );
                  },
                  childCount: list.length,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
