import 'package:material_ui/material_ui.dart';

import '../config.dart';
import '../models.dart';
import '../widgets/anime_card.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({
    super.key,
    required this.animeList,
    required this.likeCounts,
    required this.likedIds,
    required this.onOpenAnime,
  });

  final List<AnimeItem> animeList;
  final Map<String, int> likeCounts;
  final Set<String> likedIds;
  final void Function(AnimeItem anime) onOpenAnime;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final TextEditingController _ctrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  List<AnimeItem> get _results {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return widget.animeList;
    return widget.animeList.where((a) {
      return a.title.toLowerCase().contains(q) ||
          a.genre.toLowerCase().contains(q) ||
          a.language.toLowerCase().contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = Color(isDark ? AppConfig.textDark : AppConfig.textLight);
    final mutedColor = Color(isDark ? AppConfig.mutedDark : AppConfig.mutedLight);
    final surface = Color(isDark ? AppConfig.surface2Dark : AppConfig.surfaceLight);
    final line = Color(isDark ? AppConfig.lineDark : AppConfig.lineLight);
    final results = _results;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
          child: TextField(
            controller: _ctrl,
            onChanged: (v) => setState(() => _query = v),
            style: TextStyle(color: textColor, fontSize: 14.5),
            cursorColor: const Color(AppConfig.accent),
            decoration: InputDecoration(
              hintText: 'Anime search karein (title, genre, Hindi)...',
              hintStyle: TextStyle(color: mutedColor, fontSize: 13.5),
              prefixIcon: const Icon(
                Icons.search_rounded,
                color: Color(AppConfig.accent),
              ),
              suffixIcon: _query.isNotEmpty
                  ? IconButton(
                      icon: Icon(Icons.close_rounded, color: mutedColor),
                      onPressed: () {
                        _ctrl.clear();
                        setState(() => _query = '');
                      },
                    )
                  : null,
              filled: true,
              fillColor: surface,
              contentPadding: const EdgeInsets.symmetric(vertical: 12),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: line),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(
                  color: Color(AppConfig.accent),
                  width: 1.5,
                ),
              ),
            ),
          ),
        ),
        Expanded(
          child: results.isEmpty
              ? Center(
                  child: Text(
                    'Koi anime nahi mila.',
                    style: TextStyle(color: mutedColor, fontSize: 14.5),
                  ),
                )
              : GridView.builder(
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 12,
                    childAspectRatio: 0.60,
                  ),
                  itemCount: results.length,
                  itemBuilder: (context, i) {
                    final anime = results[i];
                    return AnimeCard(
                      anime: anime,
                      likeCount: widget.likeCounts[anime.animeId] ?? 0,
                      isLiked: widget.likedIds.contains(anime.animeId),
                      onTap: () => widget.onOpenAnime(anime),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
