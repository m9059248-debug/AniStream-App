import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../config.dart';
import '../models.dart';

const String _ownerRlsSql = '''
-- Run once in Supabase Dashboard > SQL Editor to unlock global Views & Users counts for the owner account only:
CREATE POLICY "owner_read_all_profiles" ON public.profiles
  FOR SELECT USING ((auth.jwt() ->> 'email') = '${AppConfig.ownerEmail}');

CREATE POLICY "owner_read_all_watch_history" ON public.watch_history
  FOR SELECT USING ((auth.jwt() ->> 'email') = '${AppConfig.ownerEmail}');
''';

/// Full live Owner Analytics & App Report card shown ONLY inside the
/// authenticated owner account (`AppConfig.ownerEmail`).
class OwnerDashboardCard extends StatelessWidget {
  const OwnerDashboardCard({
    super.key,
    required this.report,
    required this.loading,
    required this.error,
    required this.allAnime,
    required this.onRefresh,
    required this.onOpenAnime,
  });

  final OwnerReport? report;
  final bool loading;
  final String? error;
  final List<AnimeItem> allAnime;
  final VoidCallback onRefresh;
  final void Function(AnimeItem anime) onOpenAnime;

  AnimeItem? _findAnime(String id) {
    for (final a in allAnime) {
      if (a.animeId == id) return a;
    }
    return null;
  }

  String _formatTime(DateTime dt) {
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    final ss = dt.second.toString().padLeft(2, '0');
    return '$hh:$mm:$ss';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final card = Color(isDark ? AppConfig.cardDark : AppConfig.cardLight);
    final surface = Color(isDark ? AppConfig.surface2Dark : AppConfig.surfaceLight);
    final textColor = Color(isDark ? AppConfig.textDark : AppConfig.textLight);
    final muted = Color(isDark ? AppConfig.mutedDark : AppConfig.mutedLight);
    final line = Color(isDark ? AppConfig.lineDark : AppConfig.lineLight);
    const gold = Color(0xFFFFB703);

    final badgeColor = report?.downloadsStatus == 'live'
        ? const Color(0xFF10B981)
        : (report?.downloadsStatus == 'cached'
            ? const Color(0xFFF59E0B)
            : const Color(AppConfig.accent2));
    final badgeLabel = report == null
        ? 'SYNC'
        : (report!.downloadsStatus == 'live'
            ? 'LIVE'
            : (report!.downloadsStatus == 'cached' ? 'CACHED' : 'RETRY'));

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: gold.withValues(alpha: isDark ? 0.50 : 0.65),
          width: 1.2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: gold.withValues(alpha: 0.16),
                ),
                child: const Icon(
                  Icons.insights_rounded,
                  color: gold,
                  size: 19,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          'Owner App Report',
                          style: TextStyle(
                            color: textColor,
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: badgeColor.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Text(
                            badgeLabel,
                            style: TextStyle(
                              color: badgeColor,
                              fontSize: 9.5,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                    Text(
                      report != null
                          ? 'Updated ${_formatTime(report!.generatedAt)} · Supabase & GitHub'
                          : 'Loading live analytics...',
                      style: TextStyle(color: muted, fontSize: 11),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Refresh report',
                onPressed: loading ? null : onRefresh,
                icon: loading
                    ? const SizedBox(
                        width: 17,
                        height: 17,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: gold,
                        ),
                      )
                    : const Icon(Icons.refresh_rounded, color: gold, size: 21),
              ),
            ],
          ),

          if (error != null) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: const Color(AppConfig.accent2).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: const Color(AppConfig.accent2).withValues(alpha: 0.35),
                ),
              ),
              child: Text(
                error!,
                style: const TextStyle(
                  color: Color(AppConfig.accent2),
                  fontSize: 11.8,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],

          if (report == null && error == null) ...[
            const SizedBox(height: 20),
            const Center(
              child: CircularProgressIndicator(color: gold),
            ),
            const SizedBox(height: 12),
          ] else if (report != null) ...[
            if (report!.downloadsError != null &&
                report!.downloadsError!.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: const Color(0xFFF59E0B).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: const Color(0xFFF59E0B).withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.info_outline_rounded,
                      size: 15,
                      color: Color(0xFFF59E0B),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        report!.downloadsError!,
                        style: TextStyle(
                          color: isDark
                              ? const Color(0xFFFCD34D)
                              : const Color(0xFF92400E),
                          fontSize: 11.2,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 14),

            // 6 Main KPI cards
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
              childAspectRatio: 2.0,
              children: [
                _KpiTile(
                  icon: Icons.download_rounded,
                  label: 'APK Downloads',
                  value: report!.downloadsStatus != 'live' &&
                          !report!.usedCache &&
                          report!.totalDownloads == 0
                      ? '—'
                      : '${report!.totalDownloads}',
                  sub: report!.latestReleaseTag.isNotEmpty
                      ? '${report!.latestReleaseTag}: ${report!.latestReleaseDownloads} · GitHub'
                      : 'GitHub Releases count',
                  accent: const Color(0xFF3B82F6),
                  surface: surface,
                  textColor: textColor,
                  muted: muted,
                  line: line,
                ),
                _KpiTile(
                  icon: Icons.favorite_rounded,
                  label: 'Total Likes',
                  value: '${report!.totalLikes}',
                  sub: '${report!.uniqueLikers} unique fans',
                  accent: const Color(AppConfig.accent2),
                  surface: surface,
                  textColor: textColor,
                  muted: muted,
                  line: line,
                ),
                _KpiTile(
                  icon: Icons.forum_rounded,
                  label: 'Comments',
                  value: '${report!.totalComments}',
                  sub: '${report!.recentComments.length} loaded below',
                  accent: const Color(0xFF10B981),
                  surface: surface,
                  textColor: textColor,
                  muted: muted,
                  line: line,
                ),
                _KpiTile(
                  icon: Icons.play_circle_filled_rounded,
                  label: 'Episodes',
                  value: '${report!.totalEpisodes + report!.totalFanDubEpisodes}',
                  sub: '${report!.totalLangEpisodes} multi-lang · ${report!.totalEpisodeLinks} links',
                  accent: const Color(0xFF8B5CF6),
                  surface: surface,
                  textColor: textColor,
                  muted: muted,
                  line: line,
                ),
                _KpiTile(
                  icon: Icons.movie_filter_rounded,
                  label: 'Total Anime',
                  value: '${report!.totalAnime + report!.totalFanDubAnime}',
                  sub: '${report!.totalAnime} main · ${report!.totalFanDubAnime} fan dub',
                  accent: const Color(0xFFF59E0B),
                  surface: surface,
                  textColor: textColor,
                  muted: muted,
                  line: line,
                ),
                _KpiTile(
                  icon: Icons.visibility_rounded,
                  label: 'Episode Views',
                  value: report!.totalEpisodeWatches > 0
                      ? '${report!.totalEpisodeWatches}'
                      : 'RLS',
                  sub: report!.totalEpisodeWatches > 0
                      ? '${report!.uniqueWatchers} watchers'
                      : 'Enable SQL policy',
                  accent: const Color(0xFF06B6D4),
                  surface: surface,
                  textColor: textColor,
                  muted: muted,
                  line: line,
                ),
              ],
            ),

            // Registered users / RLS note
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
              decoration: BoxDecoration(
                color: surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: line),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    report!.totalRegisteredUsers > 0
                        ? 'Registered profiles visible: ${report!.totalRegisteredUsers} · Episode watch rows visible: ${report!.totalEpisodeWatches}'
                        : 'Note: GitHub counts APK downloads from Releases (shared/sideloaded APKs cannot be tracked). Global "profiles" & "watch_history" counts require enabling the owner-only RLS SQL policy in Supabase.',
                    style: TextStyle(color: muted, fontSize: 11.2, height: 1.35),
                  ),
                  if (report!.totalRegisteredUsers == 0 ||
                      report!.totalEpisodeWatches == 0) ...[
                    const SizedBox(height: 6),
                    InkWell(
                      borderRadius: BorderRadius.circular(6),
                      onTap: () async {
                        await Clipboard.setData(
                          const ClipboardData(text: _ownerRlsSql),
                        );
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Owner RLS SQL copied! Paste it in Supabase SQL Editor.',
                            ),
                          ),
                        );
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: const [
                            Icon(
                              Icons.copy_rounded,
                              size: 13.5,
                              color: gold,
                            ),
                            SizedBox(width: 5),
                            Text(
                              'Copy Owner RLS SQL',
                              style: TextStyle(
                                color: gold,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),

            // Top 5 Liked Anime
            if (report!.topLikedAnime.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(
                'Top Liked Anime',
                style: TextStyle(
                  color: textColor,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              Builder(
                builder: (_) {
                  final maxLikes = report!.topLikedAnime.first.likes
                      .clamp(1, 9999999);
                  return Column(
                    children: report!.topLikedAnime.take(5).map((entry) {
                      final anime = _findAnime(entry.animeId);
                      final ratio = (entry.likes / maxLikes).clamp(0.05, 1.0);
                      return InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: anime != null ? () => onOpenAnime(anime) : null,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      anime?.title ?? entry.animeId,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: textColor,
                                        fontSize: 12.2,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    '${entry.likes} ♥',
                                    style: const TextStyle(
                                      color: Color(AppConfig.accent2),
                                      fontSize: 11.8,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(99),
                                child: LinearProgressIndicator(
                                  value: ratio,
                                  minHeight: 5,
                                  backgroundColor: line,
                                  color: const Color(AppConfig.accent),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  );
                },
              ),
            ],

            // Release Download Breakdown
            if (report!.releaseBreakdown.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(
                'APK Downloads by Version',
                style: TextStyle(
                  color: textColor,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: report!.releaseBreakdown.take(8).map((r) {
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: surface,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: line),
                    ),
                    child: Text(
                      '${r.tag}: ${r.downloads}',
                      style: TextStyle(
                        color: textColor,
                        fontSize: 11.2,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],

            // Logged-in Users Report (Owner-only via RLS)
            if (report!.recentUsers.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(
                'Logged-in Users (${report!.totalRegisteredUsers})',
                style: TextStyle(
                  color: textColor,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              ...report!.recentUsers.take(15).map((u) {
                final initial = u.name.trim().isNotEmpty
                    ? u.name.trim()[0].toUpperCase()
                    : 'U';
                return Container(
                  margin: const EdgeInsets.only(bottom: 7),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: surface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: line),
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 15,
                        backgroundColor: const Color(AppConfig.accent).withValues(alpha: 0.2),
                        backgroundImage: u.avatarUrl.startsWith('http')
                            ? NetworkImage(u.avatarUrl)
                            : null,
                        child: u.avatarUrl.startsWith('http')
                            ? null
                            : Text(
                                initial,
                                style: const TextStyle(
                                  color: Color(AppConfig.accent2),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          u.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: textColor,
                            fontSize: 12.6,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (u.relativeTime.isNotEmpty)
                        Text(
                          u.relativeTime,
                          style: TextStyle(color: muted, fontSize: 10.6),
                        ),
                    ],
                  ),
                );
              }),
            ],

            // Recent Comments Report
            const SizedBox(height: 16),
            Text(
              'Comments Report (${report!.totalComments} total)',
              style: TextStyle(
                color: textColor,
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            if (report!.recentComments.isEmpty)
              Text(
                'No comments yet.',
                style: TextStyle(color: muted, fontSize: 12.2),
              )
            else
              ...report!.recentComments.take(15).map((c) {
                final anime = _findAnime(c.animeId);
                return InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: anime != null ? () => onOpenAnime(anime) : null,
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 7),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: surface,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: line),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                c.userName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: textColor,
                                  fontSize: 12.4,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            if (c.isReply)
                              Container(
                                margin: const EdgeInsets.only(right: 6),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                  vertical: 1.5,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(AppConfig.accent)
                                      .withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: const Text(
                                  'REPLY',
                                  style: TextStyle(
                                    color: Color(AppConfig.accent2),
                                    fontSize: 8.8,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            if (c.relativeTime.isNotEmpty)
                              Text(
                                c.relativeTime,
                                style: TextStyle(color: muted, fontSize: 10.5),
                              ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          anime?.title ?? c.animeId,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xFF06B6D4),
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          c.body,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: textColor.withValues(alpha: 0.85),
                            fontSize: 12.2,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
          ],
        ],
      ),
    );
  }
}

class _KpiTile extends StatelessWidget {
  const _KpiTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.sub,
    required this.accent,
    required this.surface,
    required this.textColor,
    required this.muted,
    required this.line,
  });

  final IconData icon;
  final String label;
  final String value;
  final String sub;
  final Color accent;
  final Color surface;
  final Color textColor;
  final Color muted;
  final Color line;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: accent),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: muted,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            value,
            style: TextStyle(
              color: textColor,
              fontSize: 18,
              fontWeight: FontWeight.w800,
              height: 1.1,
            ),
          ),
          Text(
            sub,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: muted, fontSize: 9.8),
          ),
        ],
      ),
    );
  }
}
