import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../config.dart';
import '../native_bridge.dart';
import '../update_service.dart';
import 'glass_widgets.dart';

Future<void> triggerUpdateDownload(
  BuildContext context,
  AppUpdateInfo info,
) async {
  try {
    if (info.hasDirectApk) {
      final status = await NativeBridge.downloadFile(
        url: info.apkUrl,
        fileName: info.apkFileName,
      );
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            status == 'browser'
                ? 'Browser mein update download khul raha hai...'
                : 'Download shuru (${info.apkFileName})! Downloads folder se install karein.',
          ),
        ),
      );
    } else {
      await NativeBridge.openUrl(info.releaseUrl);
    }
  } catch (_) {
    await NativeBridge.openUrl(info.apkUrl);
  }
}

Future<void> showAppUpdateDialog(
  BuildContext context,
  AppUpdateInfo info,
) async {
  await showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (dialogContext) => _UpdateDialog(info: info),
  );
}

class _UpdateDialog extends StatelessWidget {
  const _UpdateDialog({required this.info});
  final AppUpdateInfo info;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = Color(isDark ? AppConfig.textDark : AppConfig.textLight);
    final muted = Color(isDark ? AppConfig.mutedDark : AppConfig.mutedLight);
    final line = Color(isDark ? AppConfig.lineDark : AppConfig.lineLight);

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: GlassContainer(
        borderRadius: 22,
        blurSigma: 24,
        tint: isDark
            ? const Color(0xE8101322)
            : Colors.white.withValues(alpha: 0.92),
        borderColor: const Color(0xFFFF7896).withValues(alpha: 0.45),
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.asset(
                        'assets/icon.png',
                        width: 46,
                        height: 46,
                        fit: BoxFit.cover,
                      ),
                    ),
                    Positioned(
                      right: -4,
                      top: -4,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: const BoxDecoration(
                          color: Color(AppConfig.accent),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.system_update_rounded,
                          size: 13,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'A new update is available!',
                        style: TextStyle(
                          color: textColor,
                          fontSize: 16.5,
                          fontWeight: FontWeight.w800,
                          height: 1.2,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2.5,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(AppConfig.accent)
                                  .withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: const Color(AppConfig.accent)
                                    .withValues(alpha: 0.45),
                              ),
                            ),
                            child: Text(
                              'v${info.currentVersion}  →  v${info.latestVersion}',
                              style: const TextStyle(
                                color: Color(AppConfig.accent2),
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          if (info.formattedSize.isNotEmpty)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2.5,
                              ),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? Colors.white.withValues(alpha: 0.08)
                                    : Colors.black.withValues(alpha: 0.05),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(color: line),
                              ),
                              child: Text(
                                info.formattedSize,
                                style: TextStyle(
                                  color: muted,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (info.notes.isNotEmpty) ...[
              const SizedBox(height: 14),
              Container(
                constraints: const BoxConstraints(maxHeight: 150),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.black.withValues(alpha: 0.28)
                      : Colors.black.withValues(alpha: 0.04),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: line),
                ),
                child: SingleChildScrollView(
                  child: Text(
                    info.notes,
                    style: TextStyle(
                      color: muted,
                      fontSize: 12.5,
                      height: 1.45,
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 14),
            GlassButton(
              label: info.hasDirectApk
                  ? 'Download New Version'
                  : 'Open Update Page',
              icon: Icons.download_rounded,
              primary: true,
              expand: true,
              fontSize: 14,
              padding: const EdgeInsets.symmetric(vertical: 12),
              onPressed: () {
                Navigator.of(context).pop();
                triggerUpdateDownload(context, info);
              },
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: GlassButton(
                    label: 'Copy Link',
                    icon: Icons.copy_rounded,
                    expand: true,
                    fontSize: 12.5,
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: info.apkUrl));
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Download link copy ho gaya!'),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: GlassButton(
                    label: 'Open Link',
                    icon: Icons.open_in_new_rounded,
                    expand: true,
                    fontSize: 12.5,
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    onPressed: () => NativeBridge.openUrl(info.apkUrl),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(
                'Later',
                style: TextStyle(
                  color: muted,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Compact in-app notification strip keeping the direct download link visible
/// under the top bar whenever a newer APK version exists.
class UpdateAvailableBanner extends StatelessWidget {
  const UpdateAvailableBanner({
    super.key,
    required this.info,
    required this.onTap,
  });

  final AppUpdateInfo info;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: GestureDetector(
        onTap: onTap,
        child: GlassContainer(
          borderRadius: 14,
          blurSigma: 18,
          tint: const Color(AppConfig.accent).withValues(alpha: isDark ? 0.24 : 0.14),
          borderColor: const Color(0xFFFF7896).withValues(alpha: 0.55),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              const Icon(
                Icons.notifications_active_rounded,
                color: Color(AppConfig.accent2),
                size: 18,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'A new update is available (v${info.latestVersion})',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Color(isDark ? AppConfig.textDark : AppConfig.textLight),
                    fontSize: 12.2,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(AppConfig.accent),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  'Download',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
