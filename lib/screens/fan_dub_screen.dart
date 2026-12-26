import 'package:material_ui/material_ui.dart';

import '../config.dart';
import '../models.dart';
import '../widgets/anime_card.dart';

class FanDubScreen extends StatelessWidget {
  const FanDubScreen({
    super.key,
    required this.items,
    required this.loading,
    required this.onRefresh,
    required this.onOpenFanDub,
  });

  final List<FanDubAnime> items;
  final bool loading;
  final Future<void> Function() onRefresh;
  final void Function(FanDubAnime anime) onOpenFanDub;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = Color(isDark ? AppConfig.textDark : AppConfig.textLight);
    final mutedColor = Color(isDark ? AppConfig.mutedDark : AppConfig.mutedLight);

    if (loading && items.isEmpty) {
      return const Center(
        child: CircularProgressIndicator(color: Color(AppConfig.accent)),
      );
    }

    return RefreshIndicator(
      color: const Color(AppConfig.accent),
      onRefresh: onRefresh,
      child: items.isEmpty
          ? ListView(
              children: [
                const SizedBox(height: 120),
                const Icon(
                  Icons.record_voice_over_rounded,
                  size: 54,
                  color: Color(AppConfig.accent),
                ),
                const SizedBox(height: 12),
                Text(
                  'Abhi koi Fan Dub anime nahi hai.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: mutedColor, fontSize: 15),
                ),
              ],
            )
          : CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Hindi Fan Dub',
                          style: TextStyle(
                            color: textColor,
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Fans dwara Hindi dub kiye gaye special anime.',
                          style: TextStyle(color: mutedColor, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 96),
                  sliver: SliverGrid(
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                      childAspectRatio: 0.68,
                    ),
                    delegate: SliverChildBuilderDelegate(
                      (context, i) {
                        final fd = items[i];
                        return AnimeCard(
                          anime: fd.toAnimeItem(),
                          badgeText: 'FAN DUB',
                          onTap: () => onOpenFanDub(fd),
                        );
                      },
                      childCount: items.length,
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
