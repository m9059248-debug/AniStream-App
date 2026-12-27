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
  AnimeExtraInfo? _extraInfo;
  late bool _liked;
  late int _likeCount;

  final TextEditingController _commentCtrl = TextEditingController();
  final TextEditingController _replyCtrl = TextEditingController();
  bool _postingComment = false;
  bool _postingReply = false;
  String? _activeReplyParentId;
  String? _activeReplyToName;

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
    _replyCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    try {
      final eps = widget.isFanDub
          ? await widget.supabase.fetchFanDubEpisodes(widget.anime.animeId)
          : await widget.supabase.fetchEpisodesForAnime(widget.anime);
      if (mounted) {
        setState(() {
          _episodes = eps;
          _loadingEpisodes = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingEpisodes = false);
    }

    // Best-effort cached AniList overview enrichment (zero Supabase load)
    widget.supabase.fetchAnimeExtraInfo(widget.anime.title).then((info) {
      if (mounted && info != null) {
        setState(() => _extraInfo = info);
      }
    });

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

  void _startReply({required String rootParentId, required String replyToName}) {
    setState(() {
      _activeReplyParentId = rootParentId;
      _activeReplyToName = replyToName;
      _replyCtrl.clear();
    });
  }

  void _cancelReply() {
    setState(() {
      _activeReplyParentId = null;
      _activeReplyToName = null;
      _replyCtrl.clear();
    });
  }

  Future<void> _postReply() async {
    final parentId = _activeReplyParentId;
    final replyTo = _activeReplyToName;
    final text = _replyCtrl.text.trim();
    if (parentId == null || replyTo == null || text.isEmpty) return;

    setState(() => _postingReply = true);
    try {
      await widget.supabase.postComment(
        animeId: widget.anime.animeId,
        text: text,
        parentId: parentId,
        replyToName: replyTo,
      );
      final fresh = await widget.supabase.fetchComments(widget.anime.animeId);
      if (mounted) {
        setState(() {
          _comments = fresh;
          _activeReplyParentId = null;
          _activeReplyToName = null;
          _replyCtrl.clear();
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('@$replyTo ko reply post ho gaya!')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    } finally {
      if (mounted) setState(() => _postingReply = false);
    }
  }

  Future<void> _confirmDeleteComment(CommentItem comment) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Comment delete karein?'),
        content: Text(
          comment.isReply
              ? 'Kya aap apna yeh reply delete karna chahte hain?'
              : 'Kya aap apna yeh comment delete karna chahte hain?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text(
              'Delete',
              style: TextStyle(color: Color(AppConfig.accent2)),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.supabase.deleteComment(comment.id);
      final fresh = await widget.supabase.fetchComments(widget.anime.animeId);
      if (!mounted) return;
      setState(() {
        _comments = fresh;
        if (_activeReplyParentId == comment.id) {
          _activeReplyParentId = null;
          _activeReplyToName = null;
        }
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Comment delete ho gaya!')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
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

    final displayLanguages = parseDisplayLanguages(
      widget.anime.language,
      _episodes.expand((e) => e.sources).map((s) => s.language),
    );
    final seasonCount = _episodes.map((e) => e.seasonNumber).toSet().length;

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
                                  for (final lang in parseDisplayLanguages(
                                    widget.anime.language,
                                    _episodes
                                        .expand((e) => e.sources)
                                        .map((s) => s.language),
                                  ))
                                    _Pill(label: lang),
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
                            ? 'Watch Episode'
                            : (_loadingEpisodes
                                ? 'Loading Episodes...'
                                : 'No Episodes'),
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

            // Synopsis / Storyline & Genres (always visible, website-style)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 12),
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
                      const SizedBox(height: 12),
                    ],
                    if (widget.anime.description.trim().isNotEmpty)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: card,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: line),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 3.5,
                                  height: 15,
                                  decoration: BoxDecoration(
                                    color: const Color(AppConfig.accent),
                                    borderRadius: BorderRadius.circular(99),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  'Storyline / Synopsis',
                                  style: TextStyle(
                                    color: textColor,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              widget.anime.description.trim(),
                              style: TextStyle(
                                color: muted,
                                fontSize: 13.5,
                                height: 1.55,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),

            // Website-style Complete Anime Overview & Metrics (no bulky episode list here;
            // tapping "Watch Episode" opens WatchScreen with full episode/server controls)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 2, 14, 14),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: card,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: line),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 3.5,
                            height: 15,
                            decoration: BoxDecoration(
                              color: const Color(AppConfig.accent),
                              borderRadius: BorderRadius.circular(99),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Anime Overview & Details',
                            style: TextStyle(
                              color: textColor,
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _OverviewTile(
                            label: 'Format',
                            value: _extraInfo?.format.isNotEmpty == true
                                ? _extraInfo!.format
                                : (widget.anime.isMovie ? 'Movie' : 'TV Series'),
                            surface: surface,
                            textColor: textColor,
                            muted: muted,
                            line: line,
                          ),
                          if (widget.anime.status.trim().isNotEmpty)
                            _OverviewTile(
                              label: 'Status',
                              value: widget.anime.status.trim(),
                              surface: surface,
                              textColor: textColor,
                              muted: muted,
                              line: line,
                            ),
                          _OverviewTile(
                            label: 'Episodes',
                            value: _loadingEpisodes
                                ? 'Loading...'
                                : (_episodes.isNotEmpty
                                    ? '${_episodes.length}${seasonCount > 1 ? ' ($seasonCount Seasons)' : ''}'
                                    : (_extraInfo?.totalEpisodes != null
                                        ? '${_extraInfo!.totalEpisodes}'
                                        : 'Coming Soon')),
                            surface: surface,
                            textColor: textColor,
                            muted: muted,
                            line: line,
                          ),
                          if (displayLanguages.isNotEmpty)
                            _OverviewTile(
                              label: 'Audio',
                              value: displayLanguages.join(', '),
                              surface: surface,
                              textColor: textColor,
                              muted: muted,
                              line: line,
                            ),
                          if (widget.anime.season.trim().isNotEmpty)
                            _OverviewTile(
                              label: 'Season',
                              value: widget.anime.season.trim(),
                              surface: surface,
                              textColor: textColor,
                              muted: muted,
                              line: line,
                            ),
                          if (_extraInfo?.score != null)
                            _OverviewTile(
                              label: 'Rating',
                              value: '${_extraInfo!.score}%',
                              surface: surface,
                              textColor: textColor,
                              muted: muted,
                              line: line,
                            ),
                          if (_extraInfo?.year != null)
                            _OverviewTile(
                              label: 'Release Year',
                              value: '${_extraInfo!.year}',
                              surface: surface,
                              textColor: textColor,
                              muted: muted,
                              line: line,
                            ),
                          if (_extraInfo?.durationMinutes != null)
                            _OverviewTile(
                              label: 'Duration',
                              value: '${_extraInfo!.durationMinutes} min / ep',
                              surface: surface,
                              textColor: textColor,
                              muted: muted,
                              line: line,
                            ),
                          if (_extraInfo?.studio.isNotEmpty == true)
                            _OverviewTile(
                              label: 'Studio',
                              value: _extraInfo!.studio,
                              surface: surface,
                              textColor: textColor,
                              muted: muted,
                              line: line,
                            ),
                          if (_extraInfo?.source.isNotEmpty == true)
                            _OverviewTile(
                              label: 'Source',
                              value: _extraInfo!.source,
                              surface: surface,
                              textColor: textColor,
                              muted: muted,
                              line: line,
                            ),
                          if (!widget.isFanDub)
                            _OverviewTile(
                              label: 'Likes',
                              value: '$_likeCount',
                              surface: surface,
                              textColor: textColor,
                              muted: muted,
                              line: line,
                            ),
                          if (_extraInfo?.nativeTitle.isNotEmpty == true)
                            _OverviewTile(
                              label: 'Native Title',
                              value: _extraInfo!.nativeTitle,
                              surface: surface,
                              textColor: textColor,
                              muted: muted,
                              line: line,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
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
                Builder(
                  builder: (_) {
                    final existingIds = _comments.map((c) => c.id).toSet();
                    final topLevel = <CommentItem>[];
                    final repliesByParent = <String, List<CommentItem>>{};
                    for (final c in _comments) {
                      if (c.isReply && existingIds.contains(c.parentId)) {
                        repliesByParent
                            .putIfAbsent(c.parentId!, () => [])
                            .add(c);
                      } else {
                        topLevel.add(c);
                      }
                    }
                    // Show replies oldest-first inside each thread
                    for (final list in repliesByParent.values) {
                      list.sort((a, b) => a.createdAt.compareTo(b.createdAt));
                    }

                    return SliverPadding(
                      padding: const EdgeInsets.fromLTRB(14, 4, 14, 28),
                      sliver: SliverList.separated(
                        itemCount: topLevel.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (_, i) {
                          final root = topLevel[i];
                          final replies = repliesByParent[root.id] ?? const [];
                          return _buildCommentThread(
                            root: root,
                            replies: replies,
                            card: card,
                            surface: surface,
                            textColor: textColor,
                            muted: muted,
                            line: line,
                          );
                        },
                      ),
                    );
                  },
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

  Widget _buildCommentAvatar(CommentItem c, {double radius = 14}) {
    final normalized =
        c.avatarUrl != null ? normalizeAvatarDisplayUrl(c.avatarUrl!) : null;
    final letter = c.userName.trim().isNotEmpty
        ? c.userName.trim()[0].toUpperCase()
        : 'A';

    Widget fallback() => ColoredBox(
          color: const Color(AppConfig.accent).withValues(alpha: 0.28),
          child: Center(
            child: Text(
              letter,
              style: TextStyle(
                color: Colors.white,
                fontSize: radius * 0.85,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        );

    return ClipOval(
      child: SizedBox(
        width: radius * 2,
        height: radius * 2,
        child: normalized != null && normalized.startsWith('http')
            ? Image.network(
                normalized,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => fallback(),
              )
            : fallback(),
      ),
    );
  }

  Widget _buildReplyChip({
    required VoidCallback onTap,
    required Color muted,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(99),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.reply_rounded, size: 13.5, color: muted),
            const SizedBox(width: 3),
            Text(
              'Reply',
              style: TextStyle(
                color: muted,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCommentThread({
    required CommentItem root,
    required List<CommentItem> replies,
    required Color card,
    required Color surface,
    required Color textColor,
    required Color muted,
    required Color line,
  }) {
    final isReplyingHere = _activeReplyParentId == root.id;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _buildCommentAvatar(root, radius: 14),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  root.userName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: textColor,
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                ),
              ),
              if (root.relativeTime.isNotEmpty)
                Text(
                  root.relativeTime,
                  style: TextStyle(color: muted, fontSize: 11),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            root.body,
            style: TextStyle(
              color: textColor.withValues(alpha: 0.88),
              fontSize: 13.2,
              height: 1.42,
            ),
          ),
          const SizedBox(height: 5),
          Row(
            children: [
              _buildReplyChip(
                onTap: () => _startReply(
                  rootParentId: root.id,
                  replyToName: root.userName,
                ),
                muted: muted,
              ),
              if (root.canDelete(widget.supabase.currentSession?.userId)) ...[
                const SizedBox(width: 8),
                InkWell(
                  borderRadius: BorderRadius.circular(99),
                  onTap: () => _confirmDeleteComment(root),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.delete_outline_rounded,
                          size: 13.5,
                          color: Color(AppConfig.accent2),
                        ),
                        SizedBox(width: 3),
                        Text(
                          'Delete',
                          style: TextStyle(
                            color: Color(AppConfig.accent2),
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              if (replies.isNotEmpty) ...[
                const SizedBox(width: 10),
                Text(
                  '${replies.length} ${replies.length == 1 ? 'reply' : 'replies'}',
                  style: const TextStyle(
                    color: Color(AppConfig.accent2),
                    fontSize: 11.2,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ],
          ),
          if (root.adminReply != null) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(AppConfig.accent).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(9),
                border: Border.all(
                  color: const Color(AppConfig.accent).withValues(alpha: 0.35),
                ),
              ),
              child: Text(
                'Admin Reply: ${root.adminReply}',
                style: TextStyle(
                  color: textColor,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
          if (replies.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              margin: const EdgeInsets.only(left: 10),
              padding: const EdgeInsets.only(left: 11),
              decoration: BoxDecoration(
                border: Border(
                  left: BorderSide(
                    color: const Color(AppConfig.accent).withValues(alpha: 0.45),
                    width: 2,
                  ),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (int idx = 0; idx < replies.length; idx++) ...[
                    if (idx > 0) const SizedBox(height: 10),
                    _buildReplyItem(
                      rootId: root.id,
                      reply: replies[idx],
                      textColor: textColor,
                      muted: muted,
                    ),
                  ],
                ],
              ),
            ),
          ],
          if (isReplyingHere) ...[
            const SizedBox(height: 10),
            _buildInlineReplyBox(
              replyTo: _activeReplyToName ?? root.userName,
              surface: surface,
              textColor: textColor,
              muted: muted,
              line: line,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildReplyItem({
    required String rootId,
    required CommentItem reply,
    required Color textColor,
    required Color muted,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            _buildCommentAvatar(reply, radius: 11),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                reply.userName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: textColor,
                  fontWeight: FontWeight.w700,
                  fontSize: 12.2,
                ),
              ),
            ),
            if (reply.relativeTime.isNotEmpty)
              Text(
                reply.relativeTime,
                style: TextStyle(color: muted, fontSize: 10.5),
              ),
          ],
        ),
        const SizedBox(height: 4),
        Text.rich(
          TextSpan(
            children: [
              if (reply.replyToName != null && reply.replyToName!.isNotEmpty)
                TextSpan(
                  text: '@${reply.replyToName} ',
                  style: const TextStyle(
                    color: Color(AppConfig.accent2),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              TextSpan(
                text: reply.body,
                style: TextStyle(
                  color: textColor.withValues(alpha: 0.85),
                ),
              ),
            ],
            style: const TextStyle(fontSize: 12.6, height: 1.38),
          ),
        ),
        const SizedBox(height: 3),
        Row(
          children: [
            _buildReplyChip(
              onTap: () => _startReply(
                rootParentId: rootId,
                replyToName: reply.userName,
              ),
              muted: muted,
            ),
            if (reply.canDelete(widget.supabase.currentSession?.userId)) ...[
              const SizedBox(width: 8),
              InkWell(
                borderRadius: BorderRadius.circular(99),
                onTap: () => _confirmDeleteComment(reply),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.delete_outline_rounded,
                        size: 13,
                        color: Color(AppConfig.accent2),
                      ),
                      SizedBox(width: 3),
                      Text(
                        'Delete',
                        style: TextStyle(
                          color: Color(AppConfig.accent2),
                          fontSize: 11.2,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }

  Widget _buildInlineReplyBox({
    required String replyTo,
    required Color surface,
    required Color textColor,
    required Color muted,
    required Color line,
  }) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(
          color: const Color(AppConfig.accent).withValues(alpha: 0.4),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'Replying to @$replyTo',
                style: const TextStyle(
                  color: Color(AppConfig.accent2),
                  fontSize: 11.2,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              GestureDetector(
                onTap: _cancelReply,
                child: Icon(Icons.close_rounded, size: 16, color: muted),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _replyCtrl,
                  autofocus: true,
                  style: TextStyle(color: textColor, fontSize: 13),
                  decoration: InputDecoration(
                    hintText: '@$replyTo ko reply likhein...',
                    hintStyle: TextStyle(color: muted, fontSize: 12.2),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(9),
                      borderSide: BorderSide(color: line),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(9),
                      borderSide: BorderSide(color: line),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(9),
                      borderSide: const BorderSide(
                        color: Color(AppConfig.accent),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              IconButton(
                onPressed: _postingReply ? null : _postReply,
                icon: _postingReply
                    ? const SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(
                        Icons.send_rounded,
                        color: Colors.white,
                        size: 17,
                      ),
                style: IconButton.styleFrom(
                  backgroundColor: const Color(AppConfig.accent),
                  minimumSize: const Size(36, 36),
                  padding: EdgeInsets.zero,
                ),
              ),
            ],
          ),
        ],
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

class _OverviewTile extends StatelessWidget {
  const _OverviewTile({
    required this.label,
    required this.value,
    required this.surface,
    required this.textColor,
    required this.muted,
    required this.line,
  });

  final String label;
  final String value;
  final Color surface;
  final Color textColor;
  final Color muted;
  final Color line;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 102),
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label.toUpperCase(),
            style: TextStyle(
              color: muted,
              fontSize: 9.8,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              color: textColor,
              fontSize: 12.6,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}
