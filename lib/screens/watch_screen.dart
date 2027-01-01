import 'package:material_ui/material_ui.dart';

import '../config.dart';
import '../download_service.dart';
import '../models.dart';
import '../native_bridge.dart';
import '../supabase_service.dart';
import '../widgets/glass_widgets.dart';
import '../widgets/player_view.dart';
import '../widgets/recommended_section.dart';
import 'anime_details_screen.dart';
import 'downloads_screen.dart';
import 'offline_player_screen.dart';

class WatchScreen extends StatefulWidget {
  const WatchScreen({
    super.key,
    required this.anime,
    required this.episodes,
    required this.initialIndex,
    required this.supabase,
    required this.onHistoryUpdated,
    this.isFanDub = false,
    this.allAnime = const [],
    this.likeCounts = const {},
    this.likedIds = const {},
    this.onToggleLikeForAnime,
  });

  final AnimeItem anime;
  final List<EpisodeGroup> episodes;
  final int initialIndex;
  final SupabaseService supabase;
  final VoidCallback onHistoryUpdated;
  final bool isFanDub;
  final List<AnimeItem> allAnime;
  final Map<String, int> likeCounts;
  final Set<String> likedIds;
  final Future<bool> Function(AnimeItem anime)? onToggleLikeForAnime;

  @override
  State<WatchScreen> createState() => _WatchScreenState();
}

class _WatchScreenState extends State<WatchScreen> {
  static const int _episodesPerPage = 12;
  late int _episodeIndex;
  late int _episodePage;
  int _sourceIndex = 0;
  bool _isFullscreen = false;
  AniPlayerController? _playerController;
  String _engine = '';
  String _playerState = 'loading';
  String? _playerMessage;
  List<PlayerTrack> _audioTracks = const [];
  List<PlayerTrack> _subtitleTracks = const [];

  EpisodeGroup get _currentEpisode => widget.episodes[_episodeIndex];
  EpisodeSource get _currentSource =>
      _currentEpisode.sources[_sourceIndex.clamp(0, _currentEpisode.sources.length - 1)];

  @override
  void initState() {
    super.initState();
    _episodeIndex = widget.initialIndex.clamp(0, widget.episodes.length - 1);
    _episodePage = _episodeIndex ~/ _episodesPerPage;
    DownloadService.instance.init();
    DownloadService.instance.addFeedbackListener(_onDownloadFeedback);
    _recordHistory();
  }

  @override
  void dispose() {
    DownloadService.instance.removeFeedbackListener(_onDownloadFeedback);
    if (_isFullscreen) {
      NativeBridge.setFullscreenMode(false);
    }
    super.dispose();
  }

  void _onDownloadFeedback(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? const Color(0xFFB91C1C) : null,
      ),
    );
  }

  Future<void> _recordHistory() async {
    await widget.supabase.saveWatchHistory(
      WatchHistoryItem(
        animeId: widget.anime.animeId,
        title: widget.anime.title,
        thumbnailUrl: widget.anime.thumbnailUrl,
        episodeNumber: _currentEpisode.episodeNumber,
        watchedAt: DateTime.now().toIso8601String(),
        isFanDub: widget.isFanDub,
      ),
    );
    widget.onHistoryUpdated();
  }

  void _resetPlayerTracks() {
    _playerController = null;
    _engine = '';
    _playerState = 'loading';
    _playerMessage = null;
    _audioTracks = const [];
    _subtitleTracks = const [];
  }

  void _onPlayerStateChanged(String state, String? message) {
    if (!mounted) return;
    setState(() {
      _playerState = state;
      _playerMessage = message;
    });
  }

  Future<void> _reloadPlayer() async {
    setState(() {
      _playerState = 'loading';
      _playerMessage = null;
    });
    await _playerController?.reload();
  }

  Future<void> _switchMirror() async {
    setState(() {
      _playerState = 'loading';
      _playerMessage = 'Switching mirror...';
    });
    await _playerController?.switchMirror();
  }

  void _selectEpisode(int index) {
    if (index < 0 || index >= widget.episodes.length) return;
    setState(() {
      _episodeIndex = index;
      _sourceIndex = 0;
      _resetPlayerTracks();
    });
    _recordHistory();
  }

  void _onTracksChanged(
    String engine,
    List<PlayerTrack> audioTracks,
    List<PlayerTrack> subtitleTracks,
  ) {
    if (!mounted) return;
    setState(() {
      _engine = engine;
      _audioTracks = audioTracks;
      _subtitleTracks = subtitleTracks;
    });
  }

  Future<void> _selectAudio(PlayerTrack track) async {
    await _playerController?.selectAudioTrack(track);
  }

  Future<void> _selectSubtitle(PlayerTrack? track) async {
    await _playerController?.selectSubtitleTrack(track);
  }

  Future<void> _openExternalPlayer() async {
    final url = _currentSource.streamUrl;
    if (url.isEmpty) return;
    await NativeBridge.openUrl(url);
  }

  Future<void> _downloadCurrent() async {
    final service = DownloadService.instance;
    final existing = service.findForEpisode(
      animeId: widget.anime.animeId,
      seasonNumber: _currentEpisode.seasonNumber,
      episodeNumber: _currentEpisode.episodeNumber,
    );
    if (existing != null) {
      await showModalBottomSheet<void>(
        context: context,
        builder: (sheetCtx) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(
                  Icons.play_circle_fill_rounded,
                  color: Color(AppConfig.accent),
                ),
                title: const Text('Play Offline'),
                subtitle: Text('${existing.seasonEpisodeLabel} · ${existing.formattedSize}'),
                onTap: () {
                  Navigator.of(sheetCtx).pop();
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => OfflinePlayerScreen(episode: existing),
                    ),
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.download_done_rounded),
                title: const Text('Open Downloads'),
                onTap: () {
                  Navigator.of(sheetCtx).pop();
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const DownloadsScreen()),
                  );
                },
              ),
              ListTile(
                leading: const Icon(
                  Icons.delete_outline_rounded,
                  color: Color(AppConfig.accent2),
                ),
                title: const Text(
                  'Delete Private Download',
                  style: TextStyle(color: Color(AppConfig.accent2)),
                ),
                onTap: () async {
                  Navigator.of(sheetCtx).pop();
                  await service.deleteDownload(existing.id);
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Offline episode deleted.')),
                  );
                },
              ),
            ],
          ),
        ),
      );
      return;
    }

    final active = service.activeForEpisode(
      animeId: widget.anime.animeId,
      seasonNumber: _currentEpisode.seasonNumber,
      episodeNumber: _currentEpisode.episodeNumber,
    );
    if (active != null) {
      await service.cancelDownload(active.meta.id);
      return;
    }

    final err = await service.startDownload(
      anime: widget.anime,
      episode: _currentEpisode,
      source: _currentSource,
      isFanDub: widget.isFanDub,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          err ?? 'Downloading privately inside AniStream (Profile → Downloads).',
        ),
        backgroundColor: err != null ? const Color(0xFFB91C1C) : null,
      ),
    );
  }

  void _toggleFullscreen(bool enabled) {
    if (_isFullscreen == enabled) return;
    setState(() => _isFullscreen = enabled);
    NativeBridge.setFullscreenMode(enabled);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = Color(isDark ? AppConfig.bgDark : AppConfig.bgLight);
    final card = Color(isDark ? AppConfig.cardDark : AppConfig.cardLight);
    final surface = Color(isDark ? AppConfig.surfaceDark : AppConfig.surfaceLight);
    final textColor = Color(isDark ? AppConfig.textDark : AppConfig.textLight);
    final muted = Color(isDark ? AppConfig.mutedDark : AppConfig.mutedLight);
    final line = Color(isDark ? AppConfig.lineDark : AppConfig.lineLight);

    final anySubSelected = _subtitleTracks.any((t) => t.selected);
    final isAbyssStream = _currentSource.streamUrl.toLowerCase().contains('abyss') ||
        _currentSource.streamUrl.toLowerCase().contains('mobomark') ||
        _currentSource.streamUrl.toLowerCase().contains('short.i');

    final playerBox = Container(
      color: Colors.black,
      child: Stack(
        fit: StackFit.expand,
        children: [
          AniPlayerView(
            streamUrl: _currentSource.streamUrl,
            onFullscreenChanged: _toggleFullscreen,
            onControllerReady: (c) => _playerController = c,
            onTracksChanged: _onTracksChanged,
            onStateChanged: _onPlayerStateChanged,
          ),
          if (_playerState == 'error')
            ColoredBox(
              color: Colors.black.withValues(alpha: 0.78),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.wifi_off_rounded,
                      color: Colors.white70,
                      size: 32,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _playerMessage ?? 'Playback stalled. Tap Reload.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        GlassButton(
                          label: 'Reload',
                          icon: Icons.refresh_rounded,
                          primary: true,
                          fontSize: 12,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 7,
                          ),
                          onPressed: _reloadPlayer,
                        ),
                        if (isAbyssStream) ...[
                          const SizedBox(width: 8),
                          GlassButton(
                            label: 'Switch Mirror',
                            icon: Icons.swap_horiz_rounded,
                            fontSize: 12,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 7,
                            ),
                            onPressed: _switchMirror,
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            )
          else if (_playerState == 'loading' && _engine == 'iframe')
            IgnorePointer(
              child: Container(
                color: Colors.black.withValues(alpha: 0.35),
                alignment: Alignment.center,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(
                      width: 28,
                      height: 28,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: Color(AppConfig.accent),
                      ),
                    ),
                    if (_playerMessage != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        _playerMessage!,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          if (_isFullscreen)
            Positioned(
              top: 12,
              left: 12,
              child: IconButton(
                onPressed: () => _toggleFullscreen(false),
                icon: const Icon(Icons.fullscreen_exit_rounded, color: Colors.white),
                style: IconButton.styleFrom(
                  backgroundColor: Colors.black.withValues(alpha: 0.6),
                ),
              ),
            ),
        ],
      ),
    );

    return PopScope(
      canPop: !_isFullscreen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _isFullscreen) _toggleFullscreen(false);
      },
      child: Scaffold(
        backgroundColor: _isFullscreen ? Colors.black : bg,
        body: SafeArea(
          top: !_isFullscreen,
          bottom: !_isFullscreen,
          left: !_isFullscreen,
          right: !_isFullscreen,
          child: Column(
            children: [
              // Compact native top bar (hidden in fullscreen without destroying player!)
              if (!_isFullscreen)
                Container(
                  height: 50,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  decoration: BoxDecoration(
                    color: surface,
                    border: Border(bottom: BorderSide(color: line)),
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        icon: Icon(Icons.arrow_back_rounded, color: textColor),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.anime.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: textColor,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              _audioTracks.length > 1
                                  ? 'Episode ${_currentEpisode.episodeNumber} · ${_audioTracks.length} Audio Tracks'
                                  : 'Episode ${_currentEpisode.episodeNumber} · ${_engine == 'exoplayer' ? 'HD Multi-Audio Player' : 'Ad-Free Player'}',
                              style: const TextStyle(
                                color: Color(AppConfig.accent2),
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Fullscreen',
                        icon: Icon(Icons.fullscreen_rounded, color: textColor),
                        onPressed: () => _toggleFullscreen(true),
                      ),
                    ],
                  ),
                ),

              // Single stable player slot — toggling fullscreen NEVER destroys/reloads the video!
              if (_isFullscreen)
                Expanded(child: playerBox)
              else
                AspectRatio(
                  aspectRatio: 16 / 9,
                  child: playerBox,
                ),

              // Controls & Episode List
              if (!_isFullscreen)
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
                    children: [
                      // Prev / Next / Reload / Mirror / Download / External Player bar
                      Row(
                        children: [
                          Expanded(
                            child: GlassButton(
                              label: 'Prev',
                              icon: Icons.skip_previous_rounded,
                              expand: true,
                              fontSize: 13,
                              borderRadius: 12,
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              onPressed: _episodeIndex > 0
                                  ? () => _selectEpisode(_episodeIndex - 1)
                                  : null,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: GlassButton(
                              label: 'Next',
                              icon: Icons.skip_next_rounded,
                              primary: true,
                              expand: true,
                              fontSize: 13,
                              borderRadius: 12,
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              onPressed: _episodeIndex < widget.episodes.length - 1
                                  ? () => _selectEpisode(_episodeIndex + 1)
                                  : null,
                            ),
                          ),
                          const SizedBox(width: 8),
                          GlassIconButton(
                            icon: Icons.refresh_rounded,
                            tooltip: 'Reload player',
                            size: 40,
                            iconSize: 19,
                            onPressed: _reloadPlayer,
                          ),
                          if (isAbyssStream) ...[
                            const SizedBox(width: 8),
                            GlassIconButton(
                              icon: Icons.swap_horiz_rounded,
                              tooltip: 'Switch mirror',
                              size: 40,
                              iconSize: 19,
                              onPressed: _switchMirror,
                            ),
                          ],
                          if (_currentSource.downloadUrl.isNotEmpty ||
                              DownloadService.isSupportedDirectUrl(_currentSource.streamUrl)) ...[
                        const SizedBox(width: 8),
                        ListenableBuilder(
                          listenable: DownloadService.instance,
                          builder: (context, _) {
                            final svc = DownloadService.instance;
                            final saved = svc.findForEpisode(
                              animeId: widget.anime.animeId,
                              seasonNumber: _currentEpisode.seasonNumber,
                              episodeNumber: _currentEpisode.episodeNumber,
                            );
                            final active = svc.activeForEpisode(
                              animeId: widget.anime.animeId,
                              seasonNumber: _currentEpisode.seasonNumber,
                              episodeNumber: _currentEpisode.episodeNumber,
                            );
                            if (active != null) {
                              return Stack(
                                alignment: Alignment.center,
                                children: [
                                  GlassIconButton(
                                    icon: Icons.close_rounded,
                                    tooltip: 'Cancel download (${active.progressLabel})',
                                    size: 40,
                                    iconSize: 16,
                                    onPressed: _downloadCurrent,
                                  ),
                                  IgnorePointer(
                                    child: SizedBox(
                                      width: 34,
                                      height: 34,
                                      child: CircularProgressIndicator(
                                        value: active.progress,
                                        strokeWidth: 2.3,
                                        color: const Color(AppConfig.accent),
                                      ),
                                    ),
                                  ),
                                ],
                              );
                            }
                            return GlassIconButton(
                              icon: saved != null
                                  ? Icons.download_done_rounded
                                  : Icons.download_rounded,
                              iconColor: saved != null
                                  ? const Color(0xFF10B981)
                                  : null,
                              tooltip: saved != null
                                  ? 'Downloaded (tap to play offline)'
                                  : 'Save privately in app',
                              size: 40,
                              iconSize: 20,
                              onPressed: _downloadCurrent,
                            );
                          },
                        ),
                      ],
                      if (_engine == 'exoplayer') ...[
                        const SizedBox(width: 8),
                        GlassIconButton(
                          icon: Icons.open_in_new_rounded,
                          tooltip: 'Open in external player',
                          size: 40,
                          iconSize: 19,
                          onPressed: _openExternalPlayer,
                        ),
                      ],
                    ],
                  ),

                  // Live Multi-Audio Track Switcher (ExoPlayer)
                  if (_audioTracks.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        const Icon(
                          Icons.audiotrack_rounded,
                          size: 16,
                          color: Color(AppConfig.accent2),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Audio Language (${_audioTracks.length})',
                          style: TextStyle(
                            color: textColor,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _audioTracks.map((track) {
                        return ChoiceChip(
                          label: Text(track.label),
                          selected: track.selected,
                          showCheckmark: false,
                          onSelected: (_) => _selectAudio(track),
                          selectedColor: const Color(AppConfig.accent),
                          backgroundColor: card,
                          labelStyle: TextStyle(
                            color: track.selected ? Colors.white : muted,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                          side: BorderSide(
                            color: track.selected
                                ? const Color(AppConfig.accent)
                                : line,
                          ),
                        );
                      }).toList(),
                    ),
                  ] else if (_engine == 'iframe') ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: card,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: line),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.volume_up_rounded,
                            size: 16,
                            color: Color(AppConfig.accent2),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Multi-audio: Switch audio language using the audio / gear (⚙) icon inside the player.',
                              style: TextStyle(
                                color: muted,
                                fontSize: 11.8,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  // Live Embedded Subtitle Track Switcher (ExoPlayer)
                  if (_subtitleTracks.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        const Icon(
                          Icons.subtitles_rounded,
                          size: 16,
                          color: Color(AppConfig.accent2),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Subtitles (${_subtitleTracks.length})',
                          style: TextStyle(
                            color: textColor,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ChoiceChip(
                          label: const Text('Off'),
                          selected: !anySubSelected,
                          showCheckmark: false,
                          onSelected: (_) => _selectSubtitle(null),
                          selectedColor: const Color(AppConfig.accent),
                          backgroundColor: card,
                          labelStyle: TextStyle(
                            color: !anySubSelected ? Colors.white : muted,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                          side: BorderSide(
                            color: !anySubSelected
                                ? const Color(AppConfig.accent)
                                : line,
                          ),
                        ),
                        ..._subtitleTracks.map((track) {
                          return ChoiceChip(
                            label: Text(track.label),
                            selected: track.selected,
                            showCheckmark: false,
                            onSelected: (_) => _selectSubtitle(track),
                            selectedColor: const Color(AppConfig.accent),
                            backgroundColor: card,
                            labelStyle: TextStyle(
                              color: track.selected ? Colors.white : muted,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                            side: BorderSide(
                              color: track.selected
                                  ? const Color(AppConfig.accent)
                                  : line,
                            ),
                          );
                        }),
                      ],
                    ),
                  ],

                  // Server / Quality / Language switcher
                  if (_currentEpisode.sources.length > 1) ...[
                    const SizedBox(height: 14),
                    Text(
                      'Servers / Languages',
                      style: TextStyle(
                        color: textColor,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: List.generate(_currentEpisode.sources.length, (i) {
                        final src = _currentEpisode.sources[i];
                        final active = i == _sourceIndex;
                        return ChoiceChip(
                          label: Text(src.label),
                          selected: active,
                          showCheckmark: false,
                          onSelected: (_) => setState(() {
                            _sourceIndex = i;
                            _resetPlayerTracks();
                          }),
                          selectedColor: const Color(AppConfig.accent),
                          backgroundColor: card,
                          labelStyle: TextStyle(
                            color: active ? Colors.white : muted,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                          side: BorderSide(
                            color: active ? const Color(AppConfig.accent) : line,
                          ),
                        );
                      }),
                    ),
                  ],

                  const SizedBox(height: 18),
                  Builder(
                    builder: (_) {
                      final totalEps = widget.episodes.length;
                      final totalPages =
                          (totalEps + _episodesPerPage - 1) ~/ _episodesPerPage;
                      final safePage = totalPages <= 0
                          ? 0
                          : _episodePage.clamp(0, totalPages - 1);
                      final startIdx = safePage * _episodesPerPage;
                      final endIdx = (startIdx + _episodesPerPage).clamp(0, totalEps);
                      final hasMultiSeason = widget.episodes
                              .map((e) => e.seasonNumber)
                              .toSet()
                              .length >
                          1;

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'All Episodes ($totalEps)',
                                  style: TextStyle(
                                    color: textColor,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              if (totalPages > 1)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: card,
                                    borderRadius: BorderRadius.circular(99),
                                    border: Border.all(color: line),
                                  ),
                                  child: Text(
                                    'Page ${safePage + 1} / $totalPages',
                                    style: TextStyle(
                                      color: muted,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          if (totalPages > 1) ...[
                            const SizedBox(height: 10),
                            SizedBox(
                              height: 34,
                              child: ListView.separated(
                                scrollDirection: Axis.horizontal,
                                itemCount: totalPages,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(width: 7),
                                itemBuilder: (_, p) {
                                  final pStart = p * _episodesPerPage + 1;
                                  final pEnd =
                                      ((p + 1) * _episodesPerPage).clamp(1, totalEps);
                                  final selected = p == safePage;
                                  return GestureDetector(
                                    onTap: () => setState(() => _episodePage = p),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                      ),
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: selected
                                            ? const Color(AppConfig.accent)
                                            : card,
                                        borderRadius: BorderRadius.circular(99),
                                        border: Border.all(
                                          color: selected
                                              ? const Color(AppConfig.accent)
                                              : line,
                                        ),
                                      ),
                                      child: Text(
                                        '$pStart–$pEnd',
                                        style: TextStyle(
                                          color: selected
                                              ? Colors.white
                                              : textColor,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ],
                          const SizedBox(height: 10),
                          ...List.generate(endIdx - startIdx, (offset) {
                            final i = startIdx + offset;
                            final ep = widget.episodes[i];
                            final active = i == _episodeIndex;
                            final epLabel = hasMultiSeason
                                ? 'Season ${ep.seasonNumber} · Episode ${ep.episodeNumber}'
                                : 'Episode ${ep.episodeNumber}';
                            final badgeText = hasMultiSeason
                                ? 'S${ep.seasonNumber} E${ep.episodeNumber}'
                                : 'EP ${ep.episodeNumber}';
                            final cleanTitle = ep.title.trim();
                            final showSubTitle = cleanTitle.isNotEmpty &&
                                cleanTitle != '${ep.episodeNumber}' &&
                                cleanTitle.toLowerCase() !=
                                    'episode ${ep.episodeNumber}';

                            return Padding(
                              padding: const EdgeInsets.only(bottom: 9),
                              child: Material(
                                color: active
                                    ? const Color(AppConfig.accent)
                                        .withValues(alpha: isDark ? 0.16 : 0.10)
                                    : card,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  side: BorderSide(
                                    color: active
                                        ? const Color(AppConfig.accent)
                                            .withValues(alpha: 0.7)
                                        : line,
                                    width: active ? 1.2 : 1,
                                  ),
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: InkWell(
                                  onTap: () => _selectEpisode(i),
                                  child: Padding(
                                    padding: const EdgeInsets.all(8),
                                    child: Row(
                                      children: [
                                        ClipRRect(
                                          borderRadius:
                                              BorderRadius.circular(8),
                                          child: SizedBox(
                                            width: 108,
                                            height: 62,
                                            child: Stack(
                                              fit: StackFit.expand,
                                              children: [
                                                if (widget
                                                    .anime.thumbnailUrl.isNotEmpty)
                                                  Image.network(
                                                    widget.anime.thumbnailUrl,
                                                    fit: BoxFit.cover,
                                                    errorBuilder: (_, _, _) =>
                                                        const ColoredBox(
                                                      color: Color(
                                                        AppConfig.surface2Dark,
                                                      ),
                                                      child: Icon(
                                                        Icons.movie_rounded,
                                                        color: Colors.white38,
                                                      ),
                                                    ),
                                                  )
                                                else
                                                  const ColoredBox(
                                                    color: Color(
                                                      AppConfig.surface2Dark,
                                                    ),
                                                    child: Icon(
                                                      Icons.movie_rounded,
                                                      color: Colors.white38,
                                                    ),
                                                  ),
                                                Positioned(
                                                  right: 4,
                                                  bottom: 4,
                                                  child: Container(
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                      horizontal: 5,
                                                      vertical: 1.5,
                                                    ),
                                                    decoration: BoxDecoration(
                                                      color: Colors.black
                                                          .withValues(
                                                        alpha: 0.75,
                                                      ),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                        4,
                                                      ),
                                                    ),
                                                    child: Text(
                                                      active
                                                          ? 'PLAYING'
                                                          : badgeText,
                                                      style: TextStyle(
                                                        color: active
                                                            ? const Color(
                                                                AppConfig
                                                                    .accent2,
                                                              )
                                                            : Colors.white,
                                                        fontSize: 9.2,
                                                        fontWeight:
                                                            FontWeight.w800,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                epLabel,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  color: active
                                                      ? const Color(
                                                          AppConfig.accent2,
                                                        )
                                                      : textColor,
                                                  fontSize: 14,
                                                  fontWeight: FontWeight.w800,
                                                ),
                                              ),
                                              const SizedBox(height: 3),
                                              Text(
                                                showSubTitle
                                                    ? cleanTitle
                                                    : '${ep.sources.length} server${ep.sources.length == 1 ? '' : 's'} available',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  color: muted,
                                                  fontSize: 11.6,
                                                  fontWeight: FontWeight.w500,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        Icon(
                                          active
                                              ? Icons.equalizer_rounded
                                              : Icons
                                                  .play_circle_outline_rounded,
                                          color: active
                                              ? const Color(AppConfig.accent)
                                              : muted,
                                          size: 24,
                                        ),
                                        const SizedBox(width: 4),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }),
                          if (totalPages > 1) ...[
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                Expanded(
                                  child: GlassButton(
                                    label: 'Prev Page',
                                    icon: Icons.chevron_left_rounded,
                                    expand: true,
                                    fontSize: 12.2,
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 9,
                                    ),
                                    onPressed: safePage > 0
                                        ? () => setState(
                                              () => _episodePage = safePage - 1,
                                            )
                                        : null,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: GlassButton(
                                    label: 'Next Page',
                                    icon: Icons.chevron_right_rounded,
                                    expand: true,
                                    fontSize: 12.2,
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 9,
                                    ),
                                    onPressed: safePage < totalPages - 1
                                        ? () => setState(
                                              () => _episodePage = safePage + 1,
                                            )
                                        : null,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      );
                    },
                  ),

                  if (widget.allAnime.isNotEmpty) ...[
                    const SizedBox(height: 24),
                    RecommendedAnimeSection(
                      items: buildRecommendedAnime(
                        current: widget.anime,
                        allAnime: widget.allAnime,
                        likeCounts: widget.likeCounts,
                        limit: 12,
                      ),
                      likeCounts: widget.likeCounts,
                      likedIds: widget.likedIds,
                      onOpenAnime: (target) {
                        if (_isFullscreen) {
                          NativeBridge.setFullscreenMode(false);
                        }
                        Navigator.of(context).pushReplacement(
                          MaterialPageRoute(
                            builder: (_) => AnimeDetailsScreen(
                              anime: target,
                              supabase: widget.supabase,
                              isLiked: widget.likedIds.contains(target.animeId),
                              likeCount: widget.likeCounts[target.animeId] ?? 0,
                              onToggleLike: widget.onToggleLikeForAnime != null
                                  ? () => widget.onToggleLikeForAnime!(target)
                                  : () async =>
                                      widget.likedIds.contains(target.animeId),
                              onHistoryUpdated: widget.onHistoryUpdated,
                              allAnime: widget.allAnime,
                              likeCounts: widget.likeCounts,
                              likedIds: widget.likedIds,
                              onToggleLikeForAnime: widget.onToggleLikeForAnime,
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }
}
