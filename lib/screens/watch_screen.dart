import 'package:material_ui/material_ui.dart';

import '../config.dart';
import '../models.dart';
import '../native_bridge.dart';
import '../supabase_service.dart';
import '../widgets/player_view.dart';

class WatchScreen extends StatefulWidget {
  const WatchScreen({
    super.key,
    required this.anime,
    required this.episodes,
    required this.initialIndex,
    required this.supabase,
    required this.onHistoryUpdated,
    this.isFanDub = false,
  });

  final AnimeItem anime;
  final List<EpisodeGroup> episodes;
  final int initialIndex;
  final SupabaseService supabase;
  final VoidCallback onHistoryUpdated;
  final bool isFanDub;

  @override
  State<WatchScreen> createState() => _WatchScreenState();
}

class _WatchScreenState extends State<WatchScreen> {
  late int _episodeIndex;
  int _sourceIndex = 0;
  bool _isFullscreen = false;

  EpisodeGroup get _currentEpisode => widget.episodes[_episodeIndex];
  EpisodeSource get _currentSource =>
      _currentEpisode.sources[_sourceIndex.clamp(0, _currentEpisode.sources.length - 1)];

  @override
  void initState() {
    super.initState();
    _episodeIndex = widget.initialIndex.clamp(0, widget.episodes.length - 1);
    _recordHistory();
  }

  @override
  void dispose() {
    if (_isFullscreen) {
      NativeBridge.setFullscreenMode(false);
    }
    super.dispose();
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

  void _selectEpisode(int index) {
    if (index < 0 || index >= widget.episodes.length) return;
    setState(() {
      _episodeIndex = index;
      _sourceIndex = 0;
    });
    _recordHistory();
  }

  Future<void> _downloadCurrent() async {
    final dlUrl = _currentSource.downloadUrl.isNotEmpty
        ? _currentSource.downloadUrl
        : _currentSource.streamUrl;
    if (dlUrl.isEmpty) return;
    final cleanTitle = widget.anime.title.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    try {
      await NativeBridge.downloadFile(
        url: dlUrl,
        fileName: '${cleanTitle}_EP${_currentEpisode.episodeNumber}.mp4',
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Download shuru ho gaya!')),
      );
    } catch (_) {
      await NativeBridge.openUrl(dlUrl);
    }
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

    if (_isFullscreen) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _toggleFullscreen(false);
        },
        child: Scaffold(
          backgroundColor: Colors.black,
          body: Stack(
            children: [
              Positioned.fill(
                child: AniPlayerView(
                  streamUrl: _currentSource.streamUrl,
                  onFullscreenChanged: _toggleFullscreen,
                ),
              ),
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
        ),
      );
    }

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: Column(
          children: [
            // Compact native top bar (never overlaps status bar/time/charging!)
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
                          'Episode ${_currentEpisode.episodeNumber} · Ad-Free Player',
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

            // 16:9 Hardened Ad-Free Video Player
            AspectRatio(
              aspectRatio: 16 / 9,
              child: Container(
                color: Colors.black,
                child: AniPlayerView(
                  streamUrl: _currentSource.streamUrl,
                  onFullscreenChanged: _toggleFullscreen,
                ),
              ),
            ),

            // Controls & Episode List
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
                children: [
                  // Prev / Next / Download bar
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _episodeIndex > 0
                              ? () => _selectEpisode(_episodeIndex - 1)
                              : null,
                          icon: const Icon(Icons.skip_previous_rounded, size: 18),
                          label: const Text('Prev', style: TextStyle(fontSize: 12.5)),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: textColor,
                            side: BorderSide(color: line),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: _episodeIndex < widget.episodes.length - 1
                              ? () => _selectEpisode(_episodeIndex + 1)
                              : null,
                          icon: const Icon(Icons.skip_next_rounded, size: 18),
                          label: const Text('Next', style: TextStyle(fontSize: 12.5)),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(AppConfig.accent),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                      ),
                      if (_currentSource.downloadUrl.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        IconButton(
                          tooltip: 'Download',
                          onPressed: _downloadCurrent,
                          icon: const Icon(
                            Icons.download_rounded,
                            color: Colors.white,
                          ),
                          style: IconButton.styleFrom(
                            backgroundColor: const Color(AppConfig.surface2Dark),
                            side: BorderSide(color: line),
                          ),
                        ),
                      ],
                    ],
                  ),

                  // Server / Language switcher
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
                          onSelected: (_) => setState(() => _sourceIndex = i),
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
                  Text(
                    'All Episodes (${widget.episodes.length})',
                    style: TextStyle(
                      color: textColor,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: List.generate(widget.episodes.length, (i) {
                      final ep = widget.episodes[i];
                      final active = i == _episodeIndex;
                      return GestureDetector(
                        onTap: () => _selectEpisode(i),
                        child: Container(
                          width: 54,
                          height: 42,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: active ? const Color(AppConfig.accent) : card,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: active
                                  ? const Color(AppConfig.accent)
                                  : line,
                            ),
                          ),
                          child: Text(
                            '${ep.episodeNumber}',
                            style: TextStyle(
                              color: active ? Colors.white : textColor,
                              fontWeight: FontWeight.w800,
                              fontSize: 13.5,
                            ),
                          ),
                        ),
                      );
                    }),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
