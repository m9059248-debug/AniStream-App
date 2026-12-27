import 'package:material_ui/material_ui.dart';

import '../config.dart';
import '../download_service.dart';
import '../models.dart';
import '../native_bridge.dart';
import '../widgets/player_view.dart';

/// Plays a privately downloaded episode strictly inside AniStream using native ExoPlayer.
/// Works 100% offline including embedded multi-audio tracks and subtitles.
class OfflinePlayerScreen extends StatefulWidget {
  const OfflinePlayerScreen({
    super.key,
    required this.episode,
  });

  final DownloadedEpisode episode;

  @override
  State<OfflinePlayerScreen> createState() => _OfflinePlayerScreenState();
}

class _OfflinePlayerScreenState extends State<OfflinePlayerScreen> {
  bool _isFullscreen = false;
  AniPlayerController? _playerController;
  List<PlayerTrack> _audioTracks = const [];
  List<PlayerTrack> _subtitleTracks = const [];

  @override
  void dispose() {
    if (_isFullscreen) {
      NativeBridge.setFullscreenMode(false);
    }
    super.dispose();
  }

  void _toggleFullscreen(bool enabled) {
    if (_isFullscreen == enabled) return;
    setState(() => _isFullscreen = enabled);
    NativeBridge.setFullscreenMode(enabled);
  }

  void _onTracksChanged(
    String engine,
    List<PlayerTrack> audioTracks,
    List<PlayerTrack> subtitleTracks,
  ) {
    if (!mounted) return;
    setState(() {
      _audioTracks = audioTracks;
      _subtitleTracks = subtitleTracks;
    });
  }

  Future<void> _confirmDelete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete downloaded episode?'),
        content: Text(
          'Remove "${widget.episode.title} — ${widget.episode.seasonEpisodeLabel}" from AniStream private storage?',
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
    if (ok != true) return;
    await DownloadService.instance.deleteDownload(widget.episode.id);
    if (!mounted) return;
    Navigator.of(context).pop();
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
    final fileUri = Uri.file(widget.episode.filePath).toString();
    final anySubSelected = _subtitleTracks.any((t) => t.selected);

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
                  streamUrl: fileUri,
                  onFullscreenChanged: _toggleFullscreen,
                  onControllerReady: (c) => _playerController = c,
                  onTracksChanged: _onTracksChanged,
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
            Container(
              height: 52,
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
                          widget.episode.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: textColor,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Row(
                          children: [
                            Container(
                              margin: const EdgeInsets.only(right: 6),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFF10B981).withValues(alpha: 0.18),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: const Text(
                                'OFFLINE',
                                style: TextStyle(
                                  color: Color(0xFF10B981),
                                  fontSize: 9,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                            Expanded(
                              child: Text(
                                '${widget.episode.seasonEpisodeLabel} · ${widget.episode.formattedSize}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Color(AppConfig.accent2),
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Delete download',
                    icon: Icon(Icons.delete_outline_rounded, color: muted),
                    onPressed: _confirmDelete,
                  ),
                  IconButton(
                    tooltip: 'Fullscreen',
                    icon: Icon(Icons.fullscreen_rounded, color: textColor),
                    onPressed: () => _toggleFullscreen(true),
                  ),
                ],
              ),
            ),

            AspectRatio(
              aspectRatio: 16 / 9,
              child: ColoredBox(
                color: Colors.black,
                child: AniPlayerView(
                  streamUrl: fileUri,
                  onFullscreenChanged: _toggleFullscreen,
                  onControllerReady: (c) => _playerController = c,
                  onTracksChanged: _onTracksChanged,
                ),
              ),
            ),

            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
                children: [
                  Container(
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
                            const Icon(
                              Icons.lock_rounded,
                              size: 16,
                              color: Color(0xFF10B981),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Private In-App Episode',
                              style: TextStyle(
                                color: textColor,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        Text(
                          'Stored exclusively inside AniStream private storage. Hidden from Gallery, Downloads, and other apps.',
                          style: TextStyle(
                            color: muted,
                            fontSize: 12,
                            height: 1.35,
                          ),
                        ),
                        if (widget.episode.episodeTitle.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text(
                            'Episode Title: ${widget.episode.episodeTitle}',
                            style: TextStyle(
                              color: textColor,
                              fontSize: 12.2,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),

                  if (_audioTracks.isNotEmpty) ...[
                    const SizedBox(height: 16),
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
                          onSelected: (_) =>
                              _playerController?.selectAudioTrack(track),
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
                  ],

                  if (_subtitleTracks.isNotEmpty) ...[
                    const SizedBox(height: 16),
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
                          onSelected: (_) =>
                              _playerController?.selectSubtitleTrack(null),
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
                            onSelected: (_) =>
                                _playerController?.selectSubtitleTrack(track),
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
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
