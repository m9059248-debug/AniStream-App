import 'package:material_ui/material_ui.dart';

import '../config.dart';
import '../download_service.dart';
import '../models.dart';
import 'offline_player_screen.dart';

/// Displays all privately downloaded episodes and active downloads inside AniStream.
/// Files stored here are sandboxed inside the app and never visible outside AniStream.
class DownloadsScreen extends StatelessWidget {
  const DownloadsScreen({super.key});

  Future<void> _confirmDeleteAll(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear all downloads?'),
        content: const Text(
          'This will permanently delete all offline episodes stored inside AniStream.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text(
              'Delete All',
              style: TextStyle(color: Color(AppConfig.accent2)),
            ),
          ),
        ],
      ),
    );
    if (ok == true) {
      await DownloadService.instance.deleteAll();
    }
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

    return ListenableBuilder(
      listenable: DownloadService.instance,
      builder: (context, _) {
        final service = DownloadService.instance;
        final active = service.activeDownloads;
        final completed = service.downloads;

        return Scaffold(
          backgroundColor: bg,
          appBar: AppBar(
            backgroundColor: surface,
            foregroundColor: textColor,
            elevation: 0,
            title: const Text(
              'Downloads',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
            ),
            actions: [
              if (completed.isNotEmpty)
                IconButton(
                  tooltip: 'Delete all downloads',
                  icon: const Icon(Icons.delete_sweep_rounded),
                  onPressed: () => _confirmDeleteAll(context),
                ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 28),
            children: [
              // Privacy & Storage banner
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: card,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: const Color(0xFF10B981).withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF10B981).withValues(alpha: 0.14),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.lock_rounded,
                        size: 18,
                        color: Color(0xFF10B981),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Private In-App Storage · ${service.formattedTotalSize}',
                            style: TextStyle(
                              color: textColor,
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Downloaded episodes stay hidden inside AniStream and never appear in Gallery or File Manager.',
                            style: TextStyle(
                              color: muted,
                              fontSize: 11.4,
                              height: 1.3,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              if (active.isNotEmpty) ...[
                const SizedBox(height: 18),
                Text(
                  'Downloading (${active.length})',
                  style: TextStyle(
                    color: textColor,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                ...active.map(
                  (a) => Container(
                    margin: const EdgeInsets.only(bottom: 10),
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
                            Expanded(
                              child: Text(
                                '${a.meta.title} · ${a.meta.seasonEpisodeLabel}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: textColor,
                                  fontSize: 13.2,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Cancel download',
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(
                                Icons.close_rounded,
                                size: 19,
                                color: Color(AppConfig.accent2),
                              ),
                              onPressed: () => service.cancelDownload(a.meta.id),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(99),
                          child: LinearProgressIndicator(
                            value: a.progress,
                            minHeight: 5,
                            backgroundColor: line,
                            color: const Color(AppConfig.accent),
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          a.progressLabel,
                          style: TextStyle(color: muted, fontSize: 11.2),
                        ),
                      ],
                    ),
                  ),
                ),
              ],

              const SizedBox(height: 18),
              Text(
                'Saved Episodes (${completed.length})',
                style: TextStyle(
                  color: textColor,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 10),

              if (completed.isEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 34,
                  ),
                  decoration: BoxDecoration(
                    color: card,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: line),
                  ),
                  child: Column(
                    children: [
                      Icon(
                        Icons.download_for_offline_outlined,
                        size: 46,
                        color: muted.withValues(alpha: 0.7),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'No offline episodes yet',
                        style: TextStyle(
                          color: textColor,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Tap the Download button on any episode while watching to save it privately here.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: muted,
                          fontSize: 12.4,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                )
              else
                ...completed.map(
                  (ep) => DownloadedEpisodeTile(
                    episode: ep,
                    cardColor: card,
                    textColor: textColor,
                    mutedColor: muted,
                    lineColor: line,
                    onPlay: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => OfflinePlayerScreen(episode: ep),
                        ),
                      );
                    },
                    onDelete: () => service.deleteDownload(ep.id),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class DownloadedEpisodeTile extends StatelessWidget {
  const DownloadedEpisodeTile({
    super.key,
    required this.episode,
    required this.cardColor,
    required this.textColor,
    required this.mutedColor,
    required this.lineColor,
    required this.onPlay,
    required this.onDelete,
  });

  final DownloadedEpisode episode;
  final Color cardColor;
  final Color textColor;
  final Color mutedColor;
  final Color lineColor;
  final VoidCallback onPlay;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: lineColor),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(13),
        onTap: onPlay,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(
                  width: 50,
                  height: 66,
                  child: episode.thumbnailUrl.isNotEmpty
                      ? Image.network(
                          episode.thumbnailUrl,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => const ColoredBox(
                            color: Color(AppConfig.surface2Dark),
                            child: Icon(
                              Icons.movie_rounded,
                              color: Colors.white54,
                              size: 22,
                            ),
                          ),
                        )
                      : const ColoredBox(
                          color: Color(AppConfig.surface2Dark),
                          child: Icon(
                            Icons.movie_rounded,
                            color: Colors.white54,
                            size: 22,
                          ),
                        ),
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      episode.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: textColor,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${episode.seasonEpisodeLabel} · ${episode.formattedSize}',
                      style: const TextStyle(
                        color: Color(AppConfig.accent2),
                        fontSize: 11.8,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        const Icon(
                          Icons.lock_rounded,
                          size: 11.5,
                          color: Color(0xFF10B981),
                        ),
                        const SizedBox(width: 3),
                        Expanded(
                          child: Text(
                            episode.quality.isNotEmpty
                                ? 'App-only · ${episode.quality}'
                                : 'App-only · Offline ready',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: mutedColor,
                              fontSize: 10.8,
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
                tooltip: 'Play offline',
                onPressed: onPlay,
                icon: const Icon(
                  Icons.play_circle_fill_rounded,
                  color: Color(AppConfig.accent),
                  size: 28,
                ),
              ),
              IconButton(
                tooltip: 'Delete download',
                onPressed: onDelete,
                icon: Icon(
                  Icons.delete_outline_rounded,
                  color: mutedColor,
                  size: 20,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
