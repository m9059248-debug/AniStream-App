import 'package:material_ui/material_ui.dart';

import '../config.dart';
import '../models.dart';
import '../supabase_service.dart';
import '../widgets/glass_widgets.dart';
import '../widgets/recommended_section.dart';
import 'watch_screen.dart';

class AnimeDetailsScreen extends StatefulWidget {
  const AnimeDetailsScreen({
    super.key,
    required this.anime,
    required this.supabase,
    required this.isLiked,
    required this.likeCount,
    required this.onToggleLike,
    required this.onHistoryUpdated,
    this.isFanDub = false,
    this.allAnime = const [],
    this.likeCounts = const {},
    this.likedIds = const {},
    this.onToggleLikeForAnime,
  });

  final AnimeItem anime;
  final SupabaseService supabase;
  final bool isLiked;
  final int likeCount;
  final Future<bool> Function() onToggleLike;
  final VoidCallback onHistoryUpdated;
  final bool isFanDub;
  final List<AnimeItem> allAnime;
  final Map<String, int> likeCounts;
  final Set<String> likedIds;
  final Future<bool> Function(AnimeItem anime)? onToggleLikeForAnime;

  @override
  State<AnimeDetailsScreen> createState() => _AnimeDetailsScreenState();
}

class _AnimeDetailsScreenState extends State<AnimeDetailsScreen> {
  List<EpisodeGroup> _episodes = const [];
  List<CommentItem> _comments = const [];
  bool _loadingEpisodes = true;
  bool _loadingComments = true;
  bool _expandedDesc = false;
  late bool _liked;
  late int _likeCount;
  int _selectedSeason = 1;

  final TextEditingController _commentCtrl = TextEditingController();
  bool _postingComment = false;

  @override
  void initState() {
    super.initState();
    _liked = widget.isLiked;
    _likeCount = widget.likeCount;
    _loadData();
  }

  @override
  void dispose() {
    _commentCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    try {
      final eps = widget.isFanDub
          ? await widget.supabase.fetchFanDubEpisodes(widget.anime.animeId)
          : await widget.supabase.fetchEpisodesForAnime(widget.anime);
      if (mounted) {
        final seasons = eps.map((e) => e.seasonNumber).toSet().toList()..sort();
        setState(() {
          _episodes = eps;
          if (seasons.isNotEmpty && !seasons.contains(_selectedSeason)) {
            _selectedSeason = seasons.first;
          }
          _loadingEpisodes = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingEpisodes = false);
    }

    if (!widget.isFanDub) {
      try {
        final comments = await widget.supabase.fetchComments(widget.anime.animeId);
        if (mounted) {
          setState(() {
            _comments = comments;
            _loadingComments = false;
          });
        }
      } catch (_) {
        if (mounted) setState(() => _loadingComments = false);
      }
    } else {
      if (mounted) setState(() => _loadingComments = false);
    }
  }

  Future<void> _handleLike() async {
    try {
      final nowLiked = await widget.onToggleLike();
      if (!mounted) return;
      setState(() {
        if (nowLiked != _liked) {
          _liked = nowLiked;
          _likeCount = (_likeCount + (nowLiked ? 1 : -1)).clamp(0, 999999);
        }
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    }
  }

  Future<void> _postComment() async {
    final text = _commentCtrl.text.trim();
    if (text.isEmpty) return;
    setState(() => _postingComment = true);
    try {
      await widget.supabase.postComment(
        animeId: widget.anime.animeId,
        text: text,
      );
      _commentCtrl.clear();
      final fresh = await widget.supabase.fetchComments(widget.anime.animeId);
      if (mounted) {
        setState(() => _comments = fresh);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Comment post ho gaya!')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    } finally {
      if (mounted) setState(() => _postingComment = false);
    }
  }

  void _openEpisode(int index) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => WatchScreen(
          anime: widget.anime,
          episodes: _episodes,
          initialIndex: index,
          supabase: widget.supabase,
          isFanDub: widget.isFanDub,
          onHistoryUpdated: widget.onHistoryUpdated,
          allAnime: widget.allAnime,
          likeCounts: widget.likeCounts,
          likedIds: widget.likedIds,
          onToggleLikeForAnime: widget.onToggleLikeForAnime,
        ),
      ),
    );
  }

  void _openRecommended(AnimeItem target) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AnimeDetailsScreen(
          anime: target,
          supabase: widget.supabase,
          isLiked: widget.likedIds.contains(target.animeId),
          likeCount: widget.likeCounts[target.animeId] ?? 0,
          onToggleLike: widget.onToggleLikeForAnime != null
              ? () => widget.onToggleLikeForAnime!(target)
              : () async => widget.likedIds.contains(target.animeId),
          onHistoryUpdated: widget.onHistoryUpdated,
          allAnime: widget.allAnime,
          likeCounts: widget.likeCounts,
          likedIds: widget.likedIds,
          onToggleLikeForAnime: widget.onToggleLikeForAnime,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = Color(isDark ? AppConfig.bgDark : AppConfig.bgLight);
    final surface = Color(isDark ? AppConfig.surfaceDark : AppConfig.surfaceLight);
    final card = Color(isDark ? AppConfig.cardDark : AppConfig.cardLight);
    final textColor = Color(isDark ? AppConfig.textDark : AppConfig.textLight);
    final muted = Color(isDark ? AppConfig.mutedDark : AppConfig.mutedLight);
    final line = Color(isDark ? AppConfig.lineDark : AppConfig.lineLight);

    final seasons = _episodes.map((e) => e.seasonNumber).toSet().toList()..sort();
    final seasonEpisodes = seasons.length <= 1
        ? _episodes
        : _episodes.where((e) => e.seasonNumber == _selectedSeason).toList();

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            // Compact mobile top bar + backdrop
            SliverToBoxAdapter(
              child: Stack(
                children: [
                  SizedBox(
                    height: 220,
                    width: double.infinity,
                    child: widget.anime.displayBanner.isNotEmpty
                        ? Image.network(
                            widget.anime.displayBanner,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => const ColoredBox(
                              color: Color(AppConfig.surface2Dark),
                            ),
                          )
                        : const ColoredBox(color: Color(AppConfig.surface2Dark)),
                  ),
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.black.withValues(alpha: 0.4),
                            bg,
                          ],
                          stops: const [0.0, 1.0],
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 10,
                    left: 12,
                    child: GlassIconButton(
                      icon: Icons.arrow_back_rounded,
                      iconColor: Colors.white,
                      size: 38,
                      iconSize: 20,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ),
                  Positioned(
                    left: 14,
                    right: 14,
                    bottom: 8,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: SizedBox(
                            width: 88,
                            height: 126,
                            child: widget.anime.thumbnailUrl.isNotEmpty
                                ? Image.network(
                                    widget.anime.thumbnailUrl,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, _, _) => const ColoredBox(
                                      color: Color(AppConfig.surface2Dark),
                                    ),
                                  )
                                : const ColoredBox(
                                    color: Color(AppConfig.surface2Dark),
                                  ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                widget.anime.title,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: textColor,
                                  fontSize: 19,
                                  fontWeight: FontWeight.w800,
                                  height: 1.18,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                children: [
                                  if (widget.anime.status.isNotEmpty)
                                    _Pill(
                                      label: widget.anime.status,
                                      filled: true,
                                    ),
                                  if (widget.anime.season.isNotEmpty)
                                    _Pill(label: widget.anime.season),
                                  if (widget.anime.language.isNotEmpty)
                                    _Pill(label: widget.anime.language),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // CTA Row
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: GlassButton(
                        label: _episodes.isNotEmpty
                            ? 'Watch EP ${_episodes.first.episodeNumber}'
                            : (_loadingEpisodes ? 'Loading...' : 'No Episodes'),
                        icon: Icons.play_arrow_rounded,
                        primary: true,
                        expand: true,
                        fontSize: 14.5,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        onPressed:
                            _episodes.isNotEmpty ? () => _openEpisode(0) : null,
                      ),
                    ),
                    if (!widget.isFanDub) ...[
                      const SizedBox(width: 10),
                      GlassButton(
                        label: '$_likeCount',
                        icon: _liked
                            ? Icons.favorite_rounded
                            : Icons.favorite_border_rounded,
                        primary: _liked,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        onPressed: _handleLike,
                      ),
                    ],
                  ],
                ),
              ),
            ),

            // Genres & Description
            if (widget.anime.genres.isNotEmpty ||
                widget.anime.description.trim().isNotEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (widget.anime.genres.isNotEmpty) ...[
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: widget.anime.genres
                              .map((g) => _Pill(label: g))
                              .toList(),
                        ),
                        const SizedBox(height: 10),
                      ],
                      if (widget.anime.description.trim().isNotEmpty)
                        GestureDetector(
                          onTap: () =>
                              setState(() => _expandedDesc = !_expandedDesc),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                widget.anime.description.trim(),
                                maxLines: _expandedDesc ? null : 3,
                                overflow: _expandedDesc
                                    ? TextOverflow.visible
                                    : TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: muted,
                                  fontSize: 13.5,
                                  height: 1.5,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                _expandedDesc ? 'Show less' : 'Read more',
                                style: const TextStyle(
                                  color: Color(AppConfig.accent2),
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),

            // Episodes Header + Season tabs
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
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
                    Text(
                      'Episodes (${_episodes.length})',
                      style: TextStyle(
                        color: textColor,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            if (seasons.length > 1)
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 36,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    itemCount: seasons.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (_, i) {
                      final s = seasons[i];
                      final active = s == _selectedSeason;
                      return ChoiceChip(
                        label: Text('Season $s'),
                        selected: active,
                        showCheckmark: false,
                        onSelected: (_) => setState(() => _selectedSeason = s),
                        selectedColor: const Color(AppConfig.accent),
                        labelStyle: TextStyle(
                          color: active ? Colors.white : muted,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                        backgroundColor: surface,
                        side: BorderSide(
                          color: active ? const Color(AppConfig.accent) : line,
                        ),
                      );
                    },
                  ),
                ),
              ),

            if (_loadingEpisodes)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(
                    child: CircularProgressIndicator(color: Color(AppConfig.accent)),
                  ),
                ),
              )
            else if (seasonEpisodes.isEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Text(
                    'Abhi koi episode upload nahi hua hai.',
                    style: TextStyle(color: muted, fontSize: 14),
                  ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 16),
                sliver: SliverList.separated(
                  itemCount: seasonEpisodes.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, i) {
                    final ep = seasonEpisodes[i];
                    final fullIdx = _episodes.indexOf(ep);
                    return Material(
                      color: card,
                      borderRadius: BorderRadius.circular(12),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => _openEpisode(fullIdx),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 11,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: line),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 42,
                                height: 38,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: const Color(AppConfig.accent)
                                      .withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  '${ep.episodeNumber}',
                                  style: const TextStyle(
                                    color: Color(AppConfig.accent2),
                                    fontWeight: FontWeight.w800,
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      ep.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: textColor,
                                        fontSize: 13.8,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${ep.sources.length} server${ep.sources.length > 1 ? 's' : ''}'
                                      '${ep.primarySource.language.isNotEmpty ? ' · ${ep.primarySource.language}' : ''}',
                                      style: TextStyle(
                                        color: muted,
                                        fontSize: 11.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const Icon(
                                Icons.play_circle_fill_rounded,
                                color: Color(AppConfig.accent),
                                size: 30,
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),

            // Comments section
            if (!widget.isFanDub) ...[
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Comments (${_comments.length})',
                        style: TextStyle(
                          color: textColor,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _commentCtrl,
                              style: TextStyle(color: textColor, fontSize: 13.5),
                              decoration: InputDecoration(
                                hintText: 'Comment likhein...',
                                hintStyle: TextStyle(color: muted, fontSize: 13),
                                filled: true,
                                fillColor: surface,
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 11,
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: BorderSide(color: line),
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: BorderSide(color: line),
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: const BorderSide(
                                    color: Color(AppConfig.accent),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton(
                            onPressed: _postingComment ? null : _postComment,
                            icon: _postingComment
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(Icons.send_rounded, color: Colors.white),
                            style: IconButton.styleFrom(
                              backgroundColor: const Color(AppConfig.accent),
                              minimumSize: const Size(44, 44),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              if (!_loadingComments && _comments.isEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 4, 14, 28),
                    child: Text(
                      'Abhi koi comment nahi hai. Pehla comment aap karein!',
                      style: TextStyle(color: muted, fontSize: 13),
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 28),
                  sliver: SliverList.separated(
                    itemCount: _comments.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (_, i) {
                      final c = _comments[i];
                      return Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: card,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: line),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                CircleAvatar(
                                  radius: 13,
                                  backgroundColor: const Color(AppConfig.accent)
                                      .withValues(alpha: 0.25),
                                  backgroundImage: c.avatarUrl != null
                                      ? NetworkImage(c.avatarUrl!)
                                      : null,
                                  child: c.avatarUrl == null
                                      ? Text(
                                          c.userName.isNotEmpty
                                              ? c.userName[0].toUpperCase()
                                              : 'A',
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 12,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        )
                                      : null,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  c.userName,
                                  style: TextStyle(
                                    color: textColor,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              c.commentText,
                              style: TextStyle(
                                color: muted,
                                fontSize: 13,
                                height: 1.4,
                              ),
                            ),
                            if (c.adminReply != null) ...[
                              const SizedBox(height: 8),
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: const Color(AppConfig.accent)
                                      .withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: const Color(AppConfig.accent)
                                        .withValues(alpha: 0.35),
                                  ),
                                ),
                                child: Text(
                                  'Admin Reply: ${c.adminReply}',
                                  style: TextStyle(
                                    color: textColor,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      );
                    },
                  ),
                ),
            ],

            if (widget.allAnime.isNotEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 32),
                  child: RecommendedAnimeSection(
                    items: buildRecommendedAnime(
                      current: widget.anime,
                      allAnime: widget.allAnime,
                      likeCounts: widget.likeCounts,
                      limit: 12,
                    ),
                    likeCounts: widget.likeCounts,
                    likedIds: widget.likedIds,
                    onOpenAnime: _openRecommended,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.label, this.filled = false});
  final String label;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: filled
            ? const Color(AppConfig.accent)
            : Color(isDark ? AppConfig.surface2Dark : AppConfig.surfaceLight),
        borderRadius: BorderRadius.circular(6),
        border: filled
            ? null
            : Border.all(
                color: Color(isDark ? AppConfig.lineDark : AppConfig.lineLight),
              ),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: filled
              ? Colors.white
              : Color(isDark ? AppConfig.mutedDark : AppConfig.mutedLight),
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
