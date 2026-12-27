import 'package:material_ui/material_ui.dart';

import '../config.dart';
import '../notification_service.dart';

class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({
    super.key,
    required this.onCheckNow,
    required this.onOpenNotification,
  });

  final Future<int> Function() onCheckNow;
  final void Function(AppNotificationItem item) onOpenNotification;

  ({IconData icon, Color color, String badge}) _styleFor(String type) {
    switch (type) {
      case 'new_episode':
        return (
          icon: Icons.play_circle_filled_rounded,
          color: const Color(0xFF8B5CF6),
          badge: 'EPISODE',
        );
      case 'comment_reply':
        return (
          icon: Icons.reply_rounded,
          color: const Color(0xFF10B981),
          badge: 'REPLY',
        );
      case 'app_update':
        return (
          icon: Icons.system_update_rounded,
          color: const Color(0xFFF59E0B),
          badge: 'UPDATE',
        );
      default:
        return (
          icon: Icons.movie_filter_rounded,
          color: const Color(AppConfig.accent2),
          badge: 'NEW ANIME',
        );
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
      listenable: NotificationService.instance,
      builder: (context, _) {
        final svc = NotificationService.instance;
        final items = svc.items;

        return Scaffold(
          backgroundColor: bg,
          appBar: AppBar(
            backgroundColor: surface,
            foregroundColor: textColor,
            elevation: 0,
            title: const Text(
              'Notifications',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
            ),
            actions: [
              IconButton(
                tooltip: 'Check now',
                icon: svc.checking
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Color(AppConfig.accent),
                        ),
                      )
                    : const Icon(Icons.refresh_rounded),
                onPressed: svc.checking
                    ? null
                    : () async {
                        final count = await onCheckNow();
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              count > 0
                                  ? '$count new notification${count == 1 ? '' : 's'} found!'
                                  : 'You are all caught up!',
                            ),
                          ),
                        );
                      },
              ),
              if (items.any((e) => !e.read))
                IconButton(
                  tooltip: 'Mark all read',
                  icon: const Icon(Icons.done_all_rounded),
                  onPressed: svc.markAllAsRead,
                ),
              if (items.isNotEmpty)
                IconButton(
                  tooltip: 'Clear all',
                  icon: const Icon(Icons.delete_sweep_rounded),
                  onPressed: svc.clearAll,
                ),
            ],
          ),
          body: RefreshIndicator(
            color: const Color(AppConfig.accent),
            onRefresh: () async {
              await onCheckNow();
            },
            child: items.isEmpty
                ? ListView(
                    padding: const EdgeInsets.fromLTRB(24, 90, 24, 30),
                    children: [
                      Icon(
                        Icons.notifications_none_rounded,
                        size: 56,
                        color: muted.withValues(alpha: 0.7),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'No notifications yet',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: textColor,
                          fontSize: 16.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Alerts for new anime, new episodes, comment replies, and app updates will appear here.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: muted,
                          fontSize: 12.8,
                          height: 1.4,
                        ),
                      ),
                    ],
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 28),
                    itemCount: items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 9),
                    itemBuilder: (context, i) {
                      final item = items[i];
                      final style = _styleFor(item.type);
                      return InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () {
                          svc.markAsRead(item.id);
                          onOpenNotification(item);
                        },
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: item.read
                                ? card
                                : style.color.withValues(alpha: isDark ? 0.14 : 0.08),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: item.read
                                  ? line
                                  : style.color.withValues(alpha: 0.45),
                            ),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: style.color.withValues(alpha: 0.16),
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  style.icon,
                                  color: style.color,
                                  size: 19,
                                ),
                              ),
                              const SizedBox(width: 11),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 1.5,
                                          ),
                                          decoration: BoxDecoration(
                                            color: style.color.withValues(alpha: 0.16),
                                            borderRadius: BorderRadius.circular(4),
                                          ),
                                          child: Text(
                                            style.badge,
                                            style: TextStyle(
                                              color: style.color,
                                              fontSize: 9,
                                              fontWeight: FontWeight.w900,
                                              letterSpacing: 0.4,
                                            ),
                                          ),
                                        ),
                                        const Spacer(),
                                        if (item.relativeTime.isNotEmpty)
                                          Text(
                                            item.relativeTime,
                                            style: TextStyle(
                                              color: muted,
                                              fontSize: 10.6,
                                            ),
                                          ),
                                        if (!item.read) ...[
                                          const SizedBox(width: 6),
                                          Container(
                                            width: 7,
                                            height: 7,
                                            decoration: const BoxDecoration(
                                              color: Color(AppConfig.accent),
                                              shape: BoxShape.circle,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                    const SizedBox(height: 5),
                                    Text(
                                      item.title,
                                      style: TextStyle(
                                        color: textColor,
                                        fontSize: 13.4,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      item.body,
                                      style: TextStyle(
                                        color: muted,
                                        fontSize: 12.2,
                                        height: 1.35,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        );
      },
    );
  }
}
