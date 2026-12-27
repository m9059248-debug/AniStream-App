import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../config.dart';
import '../download_service.dart';
import '../models.dart';
import '../native_bridge.dart';
import '../notification_service.dart';
import '../supabase_service.dart';
import '../update_service.dart';
import '../widgets/glass_widgets.dart';
import '../widgets/owner_dashboard.dart';
import '../widgets/porcelain_auth_card.dart';
import '../widgets/update_dialog.dart';
import 'downloads_screen.dart';
import 'offline_player_screen.dart';

const List<({String name, String url})> _presetAvatars = [
  (
    name: 'Luffy',
    url: 'https://api.dicebear.com/7.x/bottts/png?seed=Luffy&size=256',
  ),
  (
    name: 'Zoro',
    url: 'https://api.dicebear.com/7.x/bottts/png?seed=Zoro&size=256',
  ),
  (
    name: 'Naruto',
    url: 'https://api.dicebear.com/7.x/bottts/png?seed=Naruto&size=256',
  ),
  (
    name: 'Gojo',
    url: 'https://api.dicebear.com/7.x/bottts/png?seed=Gojo&size=256',
  ),
  (
    name: 'Itachi',
    url: 'https://api.dicebear.com/7.x/bottts/png?seed=Itachi&size=256',
  ),
  (
    name: 'Tanjiro',
    url: 'https://api.dicebear.com/7.x/bottts/png?seed=Tanjiro&size=256',
  ),
];

const List<({String key, String label, List<Color> colors})> _presetBanners = [
  (
    key: 'preset:crimson',
    label: 'Crimson',
    colors: [Color(0xFF4A0717), Color(0xFFFF003C), Color(0xFF14070D)],
  ),
  (
    key: 'preset:sakura',
    label: 'Sakura',
    colors: [Color(0xFF3E102C), Color(0xFFFF4F8B), Color(0xFF180C1F)],
  ),
  (
    key: 'preset:midnight',
    label: 'Midnight',
    colors: [Color(0xFF0A1026), Color(0xFF2846B8), Color(0xFF060914)],
  ),
  (
    key: 'preset:cyber',
    label: 'Cyber',
    colors: [Color(0xFF0D1B2A), Color(0xFF00A8E8), Color(0xFF1B0C2E)],
  ),
  (
    key: 'preset:emerald',
    label: 'Emerald',
    colors: [Color(0xFF07221B), Color(0xFF00B87C), Color(0xFF081414)],
  ),
];

List<Color> _bannerColorsForKey(String? key) {
  for (final b in _presetBanners) {
    if (b.key == key) return b.colors;
  }
  return _presetBanners.first.colors;
}

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    required this.supabase,
    required this.session,
    required this.watchHistory,
    required this.likedAnime,
    required this.isLightMode,
    required this.onToggleTheme,
    required this.onAuthChanged,
    required this.onOpenAnime,
    this.allAnime = const [],
    this.currentVersion = AppConfig.appVersion,
    this.availableUpdate,
    this.onCheckForUpdate,
  });

  final SupabaseService supabase;
  final AuthSession? session;
  final List<WatchHistoryItem> watchHistory;
  final List<AnimeItem> likedAnime;
  final List<AnimeItem> allAnime;
  final bool isLightMode;
  final VoidCallback onToggleTheme;
  final VoidCallback onAuthChanged;
  final void Function(AnimeItem anime) onOpenAnime;
  final String currentVersion;
  final AppUpdateInfo? availableUpdate;
  final Future<void> Function(BuildContext ctx)? onCheckForUpdate;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _isSignup = false;
  bool _busy = false;
  bool _mediaBusy = false;
  bool _obscurePassword = true;
  bool _keepSignedIn = true;
  bool _messageIsSuccess = false;
  bool _showResendVerify = false;
  String _message = '';
  String? _resolvedAvatarUrl;
  String? _resolvedCoverUrl;
  String? _lastMediaSig;
  OwnerReport? _ownerReport;
  bool _loadingReport = false;
  String? _reportError;

  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _emailCtrl = TextEditingController();
  final TextEditingController _passwordCtrl = TextEditingController();
  final TextEditingController _confirmPasswordCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    DownloadService.instance.init(forceReconcile: true);
    _resolveProfileMedia();
    if (widget.session?.isOwner == true) {
      _loadOwnerReport();
    }
  }

  @override
  void didUpdateWidget(covariant ProfileScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final s = widget.session;
    final sig = s == null
        ? ''
        : '${s.userId}|${s.avatarPath}|${s.avatarUrl}|${s.coverPath}|${s.coverUrl}';
    if (sig != _lastMediaSig) {
      _resolveProfileMedia();
    }
    if (s?.isOwner == true && oldWidget.session?.isOwner != true) {
      _loadOwnerReport();
    } else if (s?.isOwner != true &&
        (_ownerReport != null || _loadingReport || _reportError != null)) {
      setState(() {
        _ownerReport = null;
        _reportError = null;
        _loadingReport = false;
      });
    }
  }

  Future<void> _loadOwnerReport({bool manual = false}) async {
    if (widget.session?.isOwner != true) return;
    if (_ownerReport == null) {
      final cached = await widget.supabase.loadCachedOwnerReport();
      if (!mounted || widget.session?.isOwner != true) return;
      if (cached != null) {
        setState(() => _ownerReport = cached);
      }
    }
    setState(() {
      _loadingReport = true;
      _reportError = null;
    });
    try {
      final report = await widget.supabase.fetchOwnerReport();
      if (!mounted || widget.session?.isOwner != true) return;
      setState(() {
        _ownerReport = report;
        _loadingReport = false;
      });
      if (manual) {
        final hh = report.generatedAt.hour.toString().padLeft(2, '0');
        final mm = report.generatedAt.minute.toString().padLeft(2, '0');
        final ss = report.generatedAt.second.toString().padLeft(2, '0');
        _showSnack(
          report.downloadsStatus == 'live'
              ? 'Report updated at $hh:$mm:$ss (Live)'
              : 'Report refreshed at $hh:$mm:$ss (${report.downloadsStatus})',
        );
      }
    } catch (e) {
      if (!mounted || widget.session?.isOwner != true) return;
      setState(() {
        _reportError = e.toString();
        _loadingReport = false;
      });
      if (manual) _showSnack(e.toString());
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmPasswordCtrl.dispose();
    super.dispose();
  }

  Future<void> _resolveProfileMedia() async {
    final s = widget.session;
    final sig = s == null
        ? ''
        : '${s.userId}|${s.avatarPath}|${s.avatarUrl}|${s.coverPath}|${s.coverUrl}';
    _lastMediaSig = sig;
    if (s == null) {
      if (mounted) {
        setState(() {
          _resolvedAvatarUrl = null;
          _resolvedCoverUrl = null;
        });
      }
      return;
    }

    final avatarFuture = widget.supabase.resolveAvatarUrl(
      s.avatarPath,
      s.avatarUrl,
    );
    final isCoverPreset =
        s.coverPath == null && (s.coverUrl?.startsWith('preset:') ?? false);
    final coverFuture = isCoverPreset
        ? Future<String?>.value(s.coverUrl)
        : widget.supabase.resolveAvatarUrl(s.coverPath, s.coverUrl);

    final results = await Future.wait([avatarFuture, coverFuture]);
    if (!mounted || _lastMediaSig != sig) return;
    setState(() {
      _resolvedAvatarUrl = results[0];
      _resolvedCoverUrl = results[1];
    });
  }

  void _setMessage(String text, {bool success = false, bool resend = false}) {
    setState(() {
      _message = text;
      _messageIsSuccess = success;
      _showResendVerify = resend;
    });
  }

  void _showSnack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _submitAuth() async {
    final name = _nameCtrl.text.trim();
    final email = _emailCtrl.text.trim();
    final pass = _passwordCtrl.text;
    final confirmPass = _confirmPasswordCtrl.text;

    if (_isSignup && name.length < 2) {
      _setMessage('Please enter your nickname / name (at least 2 characters).');
      return;
    }
    if (email.isEmpty || !email.contains('@') || !email.contains('.')) {
      _setMessage('Please enter a valid email address.');
      return;
    }
    if (_isSignup ? pass.length < 8 : pass.isEmpty) {
      _setMessage(
        _isSignup
            ? 'Password must be at least 8 characters long.'
            : 'Please enter your password.',
      );
      return;
    }
    if (_isSignup && pass != confirmPass) {
      _setMessage('Password and Confirm password do not match.');
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _message = '';
      _showResendVerify = false;
    });
    try {
      if (_isSignup) {
        final loggedIn = await widget.supabase.signUp(
          email,
          pass,
          name,
          persist: _keepSignedIn,
        );
        if (!mounted) return;
        if (!loggedIn) {
          setState(() => _isSignup = false);
          _confirmPasswordCtrl.clear();
          _setMessage(
            'Account created! Verify your email (inbox/spam) and then sign in.',
            success: true,
            resend: true,
          );
          return;
        }
        _passwordCtrl.clear();
        _confirmPasswordCtrl.clear();
        _setMessage('Account created and signed in!', success: true);
      } else {
        await widget.supabase.signIn(
          email,
          pass,
          persist: _keepSignedIn,
        );
        _passwordCtrl.clear();
      }
      widget.onAuthChanged();
    } catch (e) {
      final errText = e.toString();
      _setMessage(
        errText,
        resend: errText.toLowerCase().contains('not verified'),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resendVerification() async {
    final email = _emailCtrl.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      _setMessage('Please enter your email first to resend the verification link.');
      return;
    }
    setState(() => _busy = true);
    try {
      await widget.supabase.resendVerificationEmail(email);
      _setMessage(
        'Verification email sent again! Please check your inbox/spam folder.',
        success: true,
      );
    } catch (e) {
      _setMessage(e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _showForgotPasswordDialog() async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = Color(isDark ? AppConfig.textDark : AppConfig.textLight);
    final muted = Color(isDark ? AppConfig.mutedDark : AppConfig.mutedLight);
    final fill = Color(isDark ? AppConfig.surface2Dark : AppConfig.surfaceLight);
    final line = Color(isDark ? AppConfig.lineDark : AppConfig.lineLight);
    final resetCtrl = TextEditingController(text: _emailCtrl.text.trim());
    String localMsg = '';
    bool localOk = false;
    bool sending = false;

    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) => Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(horizontal: 20),
          child: GlassContainer(
            borderRadius: 20,
            blurSigma: 24,
            tint: isDark
                ? const Color(0xEC101322)
                : Colors.white.withValues(alpha: 0.94),
            borderColor: const Color(0xFFFF7896).withValues(alpha: 0.4),
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Forgot Password?',
                  style: TextStyle(
                    color: textColor,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Enter your registered email address and we will send you a password reset link.',
                  style: TextStyle(color: muted, fontSize: 12.5, height: 1.4),
                ),
                const SizedBox(height: 12),
                _field(
                  resetCtrl,
                  'Email address',
                  fill,
                  textColor,
                  muted,
                  line,
                  keyboard: TextInputType.emailAddress,
                ),
                if (localMsg.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    localMsg,
                    style: TextStyle(
                      color: localOk
                          ? const Color(0xFF00E676)
                          : const Color(AppConfig.accent2),
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                GlassButton(
                  label: sending ? 'Sending...' : 'Send Reset Link',
                  icon: Icons.email_rounded,
                  primary: true,
                  expand: true,
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  onPressed: sending
                      ? null
                      : () async {
                          final em = resetCtrl.text.trim();
                          if (em.isEmpty || !em.contains('@')) {
                            setDialogState(() {
                              localOk = false;
                              localMsg = 'Please enter a valid email address.';
                            });
                            return;
                          }
                          setDialogState(() {
                            sending = true;
                            localMsg = '';
                          });
                          try {
                            await widget.supabase.sendPasswordResetEmail(em);
                            setDialogState(() {
                              localOk = true;
                              localMsg =
                                  'Reset link sent! Please check your inbox / spam folder.';
                            });
                          } catch (e) {
                            setDialogState(() {
                              localOk = false;
                              localMsg = e.toString();
                            });
                          } finally {
                            setDialogState(() => sending = false);
                          }
                        },
                ),
                const SizedBox(height: 4),
                TextButton(
                  onPressed: () => Navigator.of(dialogCtx).pop(),
                  child: Text('Close', style: TextStyle(color: muted)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    resetCtrl.dispose();
  }

  Future<void> _uploadAvatarFromGallery() async {
    setState(() => _mediaBusy = true);
    try {
      final image = await NativeBridge.pickImage();
      if (image == null) return;
      await widget.supabase.uploadAvatarImage(image);
      widget.onAuthChanged();
      await _resolveProfileMedia();
      _showSnack('Profile photo updated!');
    } catch (e) {
      _showSnack(e.toString());
    } finally {
      if (mounted) setState(() => _mediaBusy = false);
    }
  }

  Future<void> _applyPresetAvatar(String url) async {
    final s = widget.session;
    if (s == null) return;
    setState(() => _mediaBusy = true);
    try {
      await widget.supabase.updateProfileDetails(
        nickname: s.displayName,
        username: s.username,
        bio: s.bio,
        presetAvatarUrl: url,
      );
      widget.onAuthChanged();
      await _resolveProfileMedia();
      _showSnack('Avatar updated!');
    } catch (e) {
      _showSnack(e.toString());
    } finally {
      if (mounted) setState(() => _mediaBusy = false);
    }
  }

  Future<void> _uploadCoverFromGallery() async {
    setState(() => _mediaBusy = true);
    try {
      final image = await NativeBridge.pickImage();
      if (image == null) return;
      await widget.supabase.uploadCoverImage(image);
      widget.onAuthChanged();
      await _resolveProfileMedia();
      _showSnack('Profile banner updated!');
    } catch (e) {
      _showSnack(e.toString());
    } finally {
      if (mounted) setState(() => _mediaBusy = false);
    }
  }

  Future<void> _applyPresetBanner(String key) async {
    final s = widget.session;
    if (s == null) return;
    setState(() => _mediaBusy = true);
    try {
      await widget.supabase.updateProfileDetails(
        nickname: s.displayName,
        username: s.username,
        bio: s.bio,
        presetCoverUrl: key,
      );
      widget.onAuthChanged();
      await _resolveProfileMedia();
      _showSnack('Banner theme updated!');
    } catch (e) {
      _showSnack(e.toString());
    } finally {
      if (mounted) setState(() => _mediaBusy = false);
    }
  }

  Future<void> _removeBanner() async {
    setState(() => _mediaBusy = true);
    try {
      await widget.supabase.removeCover();
      widget.onAuthChanged();
      await _resolveProfileMedia();
      _showSnack('Banner removed.');
    } catch (e) {
      _showSnack(e.toString());
    } finally {
      if (mounted) setState(() => _mediaBusy = false);
    }
  }

  Future<void> _openAvatarSheet() async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = Color(isDark ? AppConfig.textDark : AppConfig.textLight);
    final muted = Color(isDark ? AppConfig.mutedDark : AppConfig.mutedLight);
    final card = Color(isDark ? AppConfig.surface2Dark : AppConfig.surfaceLight);

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => GlassContainer(
        borderRadius: 22,
        blurSigma: 24,
        tint: isDark
            ? const Color(0xF0101322)
            : Colors.white.withValues(alpha: 0.96),
        borderColor: const Color(0xFFFF7896).withValues(alpha: 0.35),
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 26),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Change Profile Photo',
                style: TextStyle(
                  color: textColor,
                  fontSize: 16.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              GlassButton(
                label: 'Upload Photo from Gallery',
                icon: Icons.photo_library_rounded,
                primary: true,
                expand: true,
                padding: const EdgeInsets.symmetric(vertical: 12),
                onPressed: () {
                  Navigator.of(sheetCtx).pop();
                  _uploadAvatarFromGallery();
                },
              ),
              const SizedBox(height: 14),
              Text(
                'Or pick an anime preset:',
                style: TextStyle(
                  color: muted,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 78,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _presetAvatars.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 10),
                  itemBuilder: (_, i) {
                    final p = _presetAvatars[i];
                    return GestureDetector(
                      onTap: () {
                        Navigator.of(sheetCtx).pop();
                        _applyPresetAvatar(p.url);
                      },
                      child: Column(
                        children: [
                          Container(
                            width: 54,
                            height: 54,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: card,
                              border: Border.all(
                                color: const Color(AppConfig.accent)
                                    .withValues(alpha: 0.45),
                                width: 1.5,
                              ),
                            ),
                            child: ClipOval(
                              child: Image.network(
                                p.url,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => const Icon(
                                  Icons.person_rounded,
                                  color: Colors.white70,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            p.name,
                            style: TextStyle(
                              color: textColor,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openBannerSheet() async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = Color(isDark ? AppConfig.textDark : AppConfig.textLight);
    final muted = Color(isDark ? AppConfig.mutedDark : AppConfig.mutedLight);

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => GlassContainer(
        borderRadius: 22,
        blurSigma: 24,
        tint: isDark
            ? const Color(0xF0101322)
            : Colors.white.withValues(alpha: 0.96),
        borderColor: const Color(0xFFFF7896).withValues(alpha: 0.35),
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 26),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Change Background Banner',
                style: TextStyle(
                  color: textColor,
                  fontSize: 16.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              GlassButton(
                label: 'Upload Banner from Gallery',
                icon: Icons.wallpaper_rounded,
                primary: true,
                expand: true,
                padding: const EdgeInsets.symmetric(vertical: 12),
                onPressed: () {
                  Navigator.of(sheetCtx).pop();
                  _uploadCoverFromGallery();
                },
              ),
              const SizedBox(height: 14),
              Text(
                'Gradient presets:',
                style: TextStyle(
                  color: muted,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 62,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _presetBanners.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 10),
                  itemBuilder: (_, i) {
                    final b = _presetBanners[i];
                    return GestureDetector(
                      onTap: () {
                        Navigator.of(sheetCtx).pop();
                        _applyPresetBanner(b.key);
                      },
                      child: Container(
                        width: 96,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: b.colors,
                          ),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.28),
                          ),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          b.label,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 8),
              Center(
                child: TextButton.icon(
                  onPressed: () {
                    Navigator.of(sheetCtx).pop();
                    _removeBanner();
                  },
                  icon: const Icon(
                    Icons.delete_outline_rounded,
                    color: Color(AppConfig.accent2),
                    size: 18,
                  ),
                  label: const Text(
                    'Reset / Remove Banner',
                    style: TextStyle(
                      color: Color(AppConfig.accent2),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openEditProfileDialog() async {
    final s = widget.session;
    if (s == null) return;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = Color(isDark ? AppConfig.textDark : AppConfig.textLight);
    final muted = Color(isDark ? AppConfig.mutedDark : AppConfig.mutedLight);
    final fill = Color(isDark ? AppConfig.surface2Dark : AppConfig.surfaceLight);
    final line = Color(isDark ? AppConfig.lineDark : AppConfig.lineLight);

    final nickCtrl = TextEditingController(text: s.displayName);
    final userCtrl = TextEditingController(text: s.username);
    final bioCtrl = TextEditingController(text: s.bio);
    String? selectedPresetAvatar;
    String? selectedPresetCover;
    String errMsg = '';
    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) => Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
          child: GlassContainer(
            borderRadius: 22,
            blurSigma: 24,
            tint: isDark
                ? const Color(0xF0101322)
                : Colors.white.withValues(alpha: 0.96),
            borderColor: const Color(0xFFFF7896).withValues(alpha: 0.4),
            padding: const EdgeInsets.all(18),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.edit_rounded,
                        color: Color(AppConfig.accent),
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Edit Profile',
                        style: TextStyle(
                          color: textColor,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const Spacer(),
                      IconButton(
                        icon: Icon(Icons.close_rounded, color: muted, size: 20),
                        onPressed: () => Navigator.of(dialogCtx).pop(),
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  _label('Nickname / Display Name', muted),
                  const SizedBox(height: 5),
                  _field(
                    nickCtrl,
                    'Enter your nickname',
                    fill,
                    textColor,
                    muted,
                    line,
                  ),
                  const SizedBox(height: 10),
                  _label('Username', muted),
                  const SizedBox(height: 5),
                  _field(
                    userCtrl,
                    'e.g. otaku_rohan (3-24 chars)',
                    fill,
                    textColor,
                    muted,
                    line,
                  ),
                  const SizedBox(height: 10),
                  _label('Bio', muted),
                  const SizedBox(height: 5),
                  _field(
                    bioCtrl,
                    'Write about your favorite anime...',
                    fill,
                    textColor,
                    muted,
                    line,
                    maxLines: 3,
                    maxLength: 160,
                  ),
                  const SizedBox(height: 8),
                  _label('Quick Avatar Preset', muted),
                  const SizedBox(height: 6),
                  SizedBox(
                    height: 48,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _presetAvatars.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (_, i) {
                        final p = _presetAvatars[i];
                        final active = selectedPresetAvatar == p.url;
                        return GestureDetector(
                          onTap: () => setDialogState(
                            () => selectedPresetAvatar = p.url,
                          ),
                          child: Container(
                            width: 46,
                            height: 46,
                            padding: const EdgeInsets.all(2),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: active
                                    ? const Color(AppConfig.accent)
                                    : line,
                                width: active ? 2.4 : 1,
                              ),
                            ),
                            child: ClipOval(
                              child: Image.network(
                                p.url,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => const Icon(
                                  Icons.person_rounded,
                                  color: Colors.white70,
                                  size: 20,
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 10),
                  _label('Banner Color Preset', muted),
                  const SizedBox(height: 6),
                  SizedBox(
                    height: 36,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _presetBanners.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (_, i) {
                        final b = _presetBanners[i];
                        final active = selectedPresetCover == b.key;
                        return GestureDetector(
                          onTap: () => setDialogState(
                            () => selectedPresetCover = b.key,
                          ),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(10),
                              gradient: LinearGradient(colors: b.colors),
                              border: Border.all(
                                color: active
                                    ? Colors.white
                                    : Colors.white.withValues(alpha: 0.2),
                                width: active ? 2 : 1,
                              ),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              b.label,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  if (errMsg.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text(
                      errMsg,
                      style: const TextStyle(
                        color: Color(AppConfig.accent2),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  GlassButton(
                    label: saving ? 'Saving...' : 'Save Profile',
                    icon: Icons.check_rounded,
                    primary: true,
                    expand: true,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    onPressed: saving
                        ? null
                        : () async {
                            final nick = nickCtrl.text.trim();
                            final uname = userCtrl.text
                                .trim()
                                .replaceAll(RegExp(r'\s+'), '_');
                            final bio = bioCtrl.text.trim();
                            if (nick.length < 2) {
                              setDialogState(() {
                                errMsg =
                                    'Nickname must be at least 2 characters long.';
                              });
                              return;
                            }
                            if (uname.isNotEmpty &&
                                !RegExp(r'^[a-zA-Z0-9_]{3,24}$')
                                    .hasMatch(uname)) {
                              setDialogState(() {
                                errMsg =
                                    'Username must be 3-24 characters (letters, numbers, _ only).';
                              });
                              return;
                            }
                            setDialogState(() {
                              saving = true;
                              errMsg = '';
                            });
                            try {
                              await widget.supabase.updateProfileDetails(
                                nickname: nick,
                                username: uname,
                                bio: bio,
                                presetAvatarUrl: selectedPresetAvatar,
                                presetCoverUrl: selectedPresetCover,
                              );
                              widget.onAuthChanged();
                              if (dialogCtx.mounted) {
                                Navigator.of(dialogCtx).pop();
                              }
                              await _resolveProfileMedia();
                              _showSnack('Profile saved!');
                            } catch (e) {
                              setDialogState(() {
                                errMsg = e.toString();
                                saving = false;
                              });
                            }
                          },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    nickCtrl.dispose();
    userCtrl.dispose();
    bioCtrl.dispose();
  }

  Future<void> _logout() async {
    await widget.supabase.signOut();
    widget.onAuthChanged();
  }

  String _formatJoined(String raw) {
    final dt = DateTime.tryParse(raw)?.toLocal();
    if (dt == null) return '';
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return 'Joined ${months[dt.month - 1]} ${dt.year}';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final card = Color(isDark ? AppConfig.cardDark : AppConfig.cardLight);
    final textColor = Color(isDark ? AppConfig.textDark : AppConfig.textLight);
    final muted = Color(isDark ? AppConfig.mutedDark : AppConfig.mutedLight);
    final line = Color(isDark ? AppConfig.lineDark : AppConfig.lineLight);

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 28),
      children: [
        // Logged-in full profile OR Porcelain neumorphic login/signup card
        if (widget.session != null) ...[
          _buildProfileCard(
            widget.session!,
            card: card,
            textColor: textColor,
            muted: muted,
            line: line,
          ),
          if (widget.session!.isOwner) ...[
            const SizedBox(height: 14),
            OwnerDashboardCard(
              report: _ownerReport,
              loading: _loadingReport,
              error: _reportError,
              allAnime: widget.allAnime,
              onRefresh: () => _loadOwnerReport(manual: true),
              onOpenAnime: widget.onOpenAnime,
            ),
          ],
        ]
        else
          PorcelainAuthCard(
            isSignup: _isSignup,
            busy: _busy,
            obscurePassword: _obscurePassword,
            keepSignedIn: _keepSignedIn,
            message: _message,
            messageIsSuccess: _messageIsSuccess,
            showResendVerify: _showResendVerify,
            nameCtrl: _nameCtrl,
            emailCtrl: _emailCtrl,
            passwordCtrl: _passwordCtrl,
            confirmPasswordCtrl: _confirmPasswordCtrl,
            onToggleMode: (signup) => setState(() {
              _isSignup = signup;
              _message = '';
              _showResendVerify = false;
            }),
            onToggleObscure: () =>
                setState(() => _obscurePassword = !_obscurePassword),
            onToggleKeepSignedIn: (val) => setState(() => _keepSignedIn = val),
            onForgotPassword: _showForgotPasswordDialog,
            onSubmit: _submitAuth,
            onResendVerification: _resendVerification,
          ),

        const SizedBox(height: 16),

        // Private In-App Downloads Section (hidden from Gallery/File Manager)
        ListenableBuilder(
          listenable: DownloadService.instance,
          builder: (context, _) {
            final svc = DownloadService.instance;
            final active = svc.activeDownloads;
            final saved = svc.downloads;
            return Container(
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: card,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: line),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const DownloadsScreen(),
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(7),
                          decoration: BoxDecoration(
                            color: const Color(0xFF10B981).withValues(alpha: 0.14),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.download_for_offline_rounded,
                            color: Color(0xFF10B981),
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Downloads (${saved.length})',
                                style: TextStyle(
                                  color: textColor,
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                active.isNotEmpty
                                    ? '${active.length} downloading · Private (app-only)'
                                    : '${svc.formattedTotalSize} · Private (app-only)',
                                style: TextStyle(color: muted, fontSize: 11.5),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          'View All',
                          style: TextStyle(
                            color: PorcelainPalette.of(context).accent,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          color: PorcelainPalette.of(context).accent,
                          size: 18,
                        ),
                      ],
                    ),
                  ),
                  if (active.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    ...active.take(2).map(
                      (a) => Padding(
                        padding: const EdgeInsets.only(bottom: 8),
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
                                      fontSize: 12.2,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                Text(
                                  a.progressLabel,
                                  style: TextStyle(color: muted, fontSize: 10.6),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(99),
                              child: LinearProgressIndicator(
                                value: a.progress,
                                minHeight: 4,
                                backgroundColor: line,
                                color: const Color(AppConfig.accent),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                  if (saved.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    ...saved.take(3).map(
                      (ep) => DownloadedEpisodeTile(
                        episode: ep,
                        cardColor: Color(
                          isDark ? AppConfig.surface2Dark : AppConfig.bgLight,
                        ),
                        textColor: textColor,
                        mutedColor: muted,
                        lineColor: line,
                        onPlay: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => OfflinePlayerScreen(episode: ep),
                          ),
                        ),
                        onDelete: () => svc.deleteDownload(ep.id),
                      ),
                    ),
                  ] else if (active.isEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      'No offline episodes yet. Episodes you download stay hidden inside AniStream.',
                      style: TextStyle(color: muted, fontSize: 12),
                    ),
                  ],
                ],
              ),
            );
          },
        ),

        const SizedBox(height: 10),

        // Notifications settings card
        ListenableBuilder(
          listenable: NotificationService.instance,
          builder: (context, _) {
            final notif = NotificationService.instance;
            final cfg = notif.settings;
            return Container(
              padding: const EdgeInsets.all(13),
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
                        padding: const EdgeInsets.all(7),
                        decoration: BoxDecoration(
                          color: PorcelainPalette.of(context)
                              .accent
                              .withValues(alpha: 0.14),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.notifications_active_rounded,
                          color: PorcelainPalette.of(context).accent,
                          size: 19,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Notifications',
                              style: TextStyle(
                                color: textColor,
                                fontSize: 14.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              cfg.enabled
                                  ? 'Background checks every 15 min · Free'
                                  : 'Alerts are paused',
                              style: TextStyle(color: muted, fontSize: 11.4),
                            ),
                          ],
                        ),
                      ),
                      Switch(
                        value: cfg.enabled,
                        activeThumbColor: PorcelainPalette.of(context).accent,
                        onChanged: (val) async {
                          if (val) {
                            await notif.requestPermissionIfNeeded();
                          }
                          await notif.updateSettings(cfg.copyWith(enabled: val));
                        },
                      ),
                    ],
                  ),
                  if (cfg.enabled) ...[
                    const SizedBox(height: 8),
                    Divider(color: line, height: 1),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 7,
                      runSpacing: 7,
                      children: [
                        FilterChip(
                          label: const Text('New Anime'),
                          selected: cfg.newAnime,
                          onSelected: (v) =>
                              notif.updateSettings(cfg.copyWith(newAnime: v)),
                          selectedColor: const Color(AppConfig.accent)
                              .withValues(alpha: 0.18),
                          checkmarkColor: const Color(AppConfig.accent),
                          labelStyle: TextStyle(
                            color: cfg.newAnime ? textColor : muted,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                          side: BorderSide(
                            color: cfg.newAnime
                                ? const Color(AppConfig.accent).withValues(alpha: 0.5)
                                : line,
                          ),
                        ),
                        FilterChip(
                          label: const Text('Episodes'),
                          selected: cfg.newEpisodes,
                          onSelected: (v) =>
                              notif.updateSettings(cfg.copyWith(newEpisodes: v)),
                          selectedColor: const Color(AppConfig.accent)
                              .withValues(alpha: 0.18),
                          checkmarkColor: const Color(AppConfig.accent),
                          labelStyle: TextStyle(
                            color: cfg.newEpisodes ? textColor : muted,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                          side: BorderSide(
                            color: cfg.newEpisodes
                                ? const Color(AppConfig.accent).withValues(alpha: 0.5)
                                : line,
                          ),
                        ),
                        FilterChip(
                          label: const Text('Comment Replies'),
                          selected: cfg.commentReplies,
                          onSelected: (v) => notif
                              .updateSettings(cfg.copyWith(commentReplies: v)),
                          selectedColor: const Color(AppConfig.accent)
                              .withValues(alpha: 0.18),
                          checkmarkColor: const Color(AppConfig.accent),
                          labelStyle: TextStyle(
                            color: cfg.commentReplies ? textColor : muted,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                          side: BorderSide(
                            color: cfg.commentReplies
                                ? const Color(AppConfig.accent).withValues(alpha: 0.5)
                                : line,
                          ),
                        ),
                        FilterChip(
                          label: const Text('App Updates'),
                          selected: cfg.appUpdates,
                          onSelected: (v) =>
                              notif.updateSettings(cfg.copyWith(appUpdates: v)),
                          selectedColor: const Color(AppConfig.accent)
                              .withValues(alpha: 0.18),
                          checkmarkColor: const Color(AppConfig.accent),
                          labelStyle: TextStyle(
                            color: cfg.appUpdates ? textColor : muted,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                          side: BorderSide(
                            color: cfg.appUpdates
                                ? const Color(AppConfig.accent).withValues(alpha: 0.5)
                                : line,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: GlassButton(
                            label: 'Send Test Alert',
                            icon: Icons.notifications_rounded,
                            expand: true,
                            fontSize: 12,
                            padding: const EdgeInsets.symmetric(vertical: 9),
                            onPressed: () async {
                              final ok = await notif.sendTestNotification();
                              _showSnack(
                                ok
                                    ? 'Test notification sent!'
                                    : 'Added to Notification Center. Allow notification permission in Android Settings for banner alerts.',
                              );
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: GlassButton(
                            label: notif.checking ? 'Checking...' : 'Check Now',
                            icon: Icons.refresh_rounded,
                            expand: true,
                            fontSize: 12,
                            padding: const EdgeInsets.symmetric(vertical: 9),
                            onPressed: notif.checking
                                ? null
                                : () async {
                                    final count = await notif.checkForUpdates(
                                      session: widget.session,
                                      currentVersion: widget.currentVersion,
                                      showSystemAlerts: true,
                                    );
                                    _showSnack(
                                      count > 0
                                          ? '$count new notification${count == 1 ? '' : 's'} found!'
                                          : 'All caught up! No new alerts right now.',
                                    );
                                  },
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            );
          },
        ),

        const SizedBox(height: 10),

        // Theme setting tile
        Material(
          color: card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: line),
          ),
          clipBehavior: Clip.antiAlias,
          child: ListTile(
            leading: Icon(
              widget.isLightMode ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
              color: PorcelainPalette.of(context).accent,
            ),
            title: Text(
              widget.isLightMode ? 'Light Mode' : 'Dark Mode',
              style: TextStyle(color: textColor, fontWeight: FontWeight.w700),
            ),
            subtitle: Text(
              'Switch app theme',
              style: TextStyle(color: muted, fontSize: 12),
            ),
            trailing: Switch(
              value: widget.isLightMode,
              activeThumbColor: PorcelainPalette.of(context).accent,
              onChanged: (_) => widget.onToggleTheme(),
            ),
          ),
        ),

        const SizedBox(height: 10),

        // Support email tile (replaces AbyssPlayer Embed test tile)
        Material(
          color: card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: line),
          ),
          clipBehavior: Clip.antiAlias,
          child: ListTile(
            leading: Icon(
              Icons.support_agent_rounded,
              color: PorcelainPalette.of(context).accent,
            ),
            title: Text(
              'Support & Contact',
              style: TextStyle(color: textColor, fontWeight: FontWeight.w700),
            ),
            subtitle: Text(
              AppConfig.supportEmail,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: PorcelainPalette.of(context).accent,
                fontSize: 12.2,
                fontWeight: FontWeight.w600,
              ),
            ),
            trailing: IconButton(
              tooltip: 'Copy email',
              icon: Icon(Icons.copy_rounded, color: muted, size: 18),
              onPressed: () async {
                await Clipboard.setData(
                  const ClipboardData(text: AppConfig.supportEmail),
                );
                _showSnack('Support email copied: ${AppConfig.supportEmail}');
              },
            ),
            onTap: () {
              final mailto = Uri(
                scheme: 'mailto',
                path: AppConfig.supportEmail,
                queryParameters: const {
                  'subject': 'AniStream App Support',
                },
              ).toString();
              NativeBridge.openUrl(mailto);
            },
          ),
        ),

        const SizedBox(height: 10),

        // Check for app updates tile
        Material(
          color: widget.availableUpdate != null
              ? const Color(AppConfig.accent).withValues(alpha: isDark ? 0.20 : 0.12)
              : card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(
              color: widget.availableUpdate != null
                  ? const Color(0xFFFF7896).withValues(alpha: 0.6)
                  : line,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: ListTile(
            leading: Icon(
              widget.availableUpdate != null
                  ? Icons.system_update_rounded
                  : Icons.verified_rounded,
              color: const Color(AppConfig.accent),
            ),
            title: Text(
              widget.availableUpdate != null
                  ? 'A new update is available!'
                  : 'Check for Updates',
              style: TextStyle(color: textColor, fontWeight: FontWeight.w700),
            ),
            subtitle: Text(
              widget.availableUpdate != null
                  ? 'v${widget.currentVersion} → v${widget.availableUpdate!.latestVersion} · Tap to download'
                  : 'Current version: v${widget.currentVersion}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: widget.availableUpdate != null
                    ? const Color(AppConfig.accent2)
                    : muted,
                fontSize: 12,
                fontWeight: widget.availableUpdate != null
                    ? FontWeight.w700
                    : FontWeight.w400,
              ),
            ),
            trailing: Icon(
              widget.availableUpdate != null
                  ? Icons.download_rounded
                  : Icons.refresh_rounded,
              color: widget.availableUpdate != null
                  ? const Color(AppConfig.accent2)
                  : muted,
            ),
            onTap: () {
              final info = widget.availableUpdate;
              if (info != null) {
                showAppUpdateDialog(context, info);
              } else if (widget.onCheckForUpdate != null) {
                widget.onCheckForUpdate!(context);
              }
            },
          ),
        ),

        const SizedBox(height: 18),
        Text(
          'Liked Anime (${widget.likedAnime.length})',
          style: TextStyle(
            color: textColor,
            fontSize: 15.5,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        if (widget.likedAnime.isEmpty)
          Text(
            'You have not liked any anime yet.',
            style: TextStyle(color: muted, fontSize: 13),
          )
        else
          SizedBox(
            height: 150,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: widget.likedAnime.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (_, i) {
                final a = widget.likedAnime[i];
                return GestureDetector(
                  onTap: () => widget.onOpenAnime(a),
                  child: SizedBox(
                    width: 100,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: a.thumbnailUrl.isNotEmpty
                                ? Image.network(
                                    a.thumbnailUrl,
                                    width: 100,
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
                        const SizedBox(height: 4),
                        Text(
                          a.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: textColor,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),

        const SizedBox(height: 18),
        Text(
          'Watch History (${widget.watchHistory.length})',
          style: TextStyle(
            color: textColor,
            fontSize: 15.5,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        if (widget.watchHistory.isEmpty)
          Text(
            'No episodes watched yet.',
            style: TextStyle(color: muted, fontSize: 13),
          )
        else
          ...widget.watchHistory.take(10).map((h) => Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: card,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: line),
                ),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: SizedBox(
                        width: 46,
                        height: 60,
                        child: h.thumbnailUrl.isNotEmpty
                            ? Image.network(
                                h.thumbnailUrl,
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
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            h.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: textColor,
                              fontWeight: FontWeight.w700,
                              fontSize: 13.5,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Last watched: Episode ${h.episodeNumber}',
                            style: const TextStyle(
                              color: Color(AppConfig.accent2),
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              )),
      ],
    );
  }

  Widget _buildProfileCard(
    AuthSession s, {
    required Color card,
    required Color textColor,
    required Color muted,
    required Color line,
  }) {
    final cover = _resolvedCoverUrl ?? s.coverUrl;
    final isPresetCover = cover != null && cover.startsWith('preset:');
    final isHttpCover = cover != null && cover.startsWith('http');
    final avatar = _resolvedAvatarUrl ?? s.avatarUrl;
    final normalizedAvatar =
        avatar != null ? normalizeAvatarDisplayUrl(avatar) : null;
    final joinedLabel = _formatJoined(s.joinedAt);

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Banner + overlapping PFP
          SizedBox(
            height: 158,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // Background Banner
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: 122,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (isHttpCover)
                        Image.network(
                          cover,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: _bannerColorsForKey(null),
                              ),
                            ),
                          ),
                        )
                      else
                        DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: _bannerColorsForKey(
                                isPresetCover ? cover : null,
                              ),
                            ),
                          ),
                        ),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.black.withValues(alpha: 0.12),
                              Colors.black.withValues(alpha: 0.45),
                            ],
                          ),
                        ),
                      ),
                      Positioned(
                        top: 10,
                        right: 10,
                        child: GestureDetector(
                          onTap: _mediaBusy ? null : _openBannerSheet,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.56),
                              borderRadius: BorderRadius.circular(99),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.3),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: const [
                                Icon(
                                  Icons.camera_alt_rounded,
                                  color: Colors.white,
                                  size: 14,
                                ),
                                SizedBox(width: 5),
                                Text(
                                  'Banner',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // Overlapping Profile Photo (pfp)
                Positioned(
                  left: 16,
                  bottom: 0,
                  child: GestureDetector(
                    onTap: _mediaBusy ? null : _openAvatarSheet,
                    child: Stack(
                      children: [
                        Container(
                          width: 78,
                          height: 78,
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: card,
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.35),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: ClipOval(
                            child: normalizedAvatar != null &&
                                    normalizedAvatar.startsWith('http')
                                ? Image.network(
                                    normalizedAvatar,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, _, _) =>
                                        _initialAvatar(s.displayName),
                                  )
                                : _initialAvatar(s.displayName),
                          ),
                        ),
                        Positioned(
                          right: 0,
                          bottom: 2,
                          child: Container(
                            width: 26,
                            height: 26,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: const Color(AppConfig.accent),
                              border: Border.all(color: card, width: 2),
                            ),
                            child: const Icon(
                              Icons.camera_alt_rounded,
                              color: Colors.white,
                              size: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                if (_mediaBusy)
                  const Positioned(
                    right: 16,
                    bottom: 8,
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: Color(AppConfig.accent),
                      ),
                    ),
                  ),
              ],
            ),
          ),

          // Nickname, Username, Bio, Joined, Actions
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      s.displayName,
                      style: TextStyle(
                        color: textColor,
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                      ),
                    ),
                    if (s.isOwner)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFFFFB703), Color(0xFFFF003C)],
                          ),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.verified_rounded,
                              size: 12.5,
                              color: Colors.white,
                            ),
                            SizedBox(width: 4),
                            Text(
                              'OWNER',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.8,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                Wrap(
                  spacing: 8,
                  runSpacing: 2,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (s.username.isNotEmpty)
                      Text(
                        '@${s.username}',
                        style: const TextStyle(
                          color: Color(AppConfig.accent2),
                          fontSize: 12.8,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    Text(
                      s.email,
                      style: TextStyle(color: muted, fontSize: 12),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  s.bio.isNotEmpty
                      ? s.bio
                      : 'Tap Edit Profile to add your bio.',
                  style: TextStyle(
                    color: s.bio.isNotEmpty ? textColor : muted,
                    fontSize: 13.2,
                    height: 1.4,
                    fontStyle:
                        s.bio.isNotEmpty ? FontStyle.normal : FontStyle.italic,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    _miniStat(
                      '${widget.likedAnime.length}',
                      'Liked',
                      textColor,
                      muted,
                    ),
                    const SizedBox(width: 18),
                    _miniStat(
                      '${widget.watchHistory.length}',
                      'Watched',
                      textColor,
                      muted,
                    ),
                    const Spacer(),
                    if (joinedLabel.isNotEmpty)
                      Text(
                        joinedLabel,
                        style: TextStyle(color: muted, fontSize: 11.5),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: GlassButton(
                        label: 'Edit Profile',
                        icon: Icons.edit_rounded,
                        primary: true,
                        expand: true,
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        onPressed: _openEditProfileDialog,
                      ),
                    ),
                    const SizedBox(width: 10),
                    GlassButton(
                      label: 'Log out',
                      icon: Icons.logout_rounded,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      onPressed: _logout,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _initialAvatar(String name) {
    final letter = name.trim().isNotEmpty ? name.trim()[0].toUpperCase() : 'A';
    return ColoredBox(
      color: const Color(AppConfig.accent),
      child: Center(
        child: Text(
          letter,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 30,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }

  Widget _miniStat(String value, String label, Color textColor, Color muted) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: TextStyle(
            color: textColor,
            fontSize: 14.5,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            color: muted,
            fontSize: 12.2,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  Widget _label(String text, Color muted) {
    return Text(
      text,
      style: TextStyle(
        color: muted,
        fontSize: 12,
        fontWeight: FontWeight.w700,
      ),
    );
  }

  Widget _field(
    TextEditingController ctrl,
    String hint,
    Color fill,
    Color textColor,
    Color muted,
    Color line, {
    bool obscure = false,
    TextInputType? keyboard,
    Widget? suffix,
    int maxLines = 1,
    int? maxLength,
  }) {
    return TextField(
      controller: ctrl,
      obscureText: obscure,
      keyboardType: keyboard,
      maxLines: obscure ? 1 : maxLines,
      maxLength: maxLength,
      style: TextStyle(color: textColor, fontSize: 14),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(color: muted, fontSize: 13.5),
        counterStyle: TextStyle(color: muted, fontSize: 11),
        suffixIcon: suffix,
        filled: true,
        fillColor: fill,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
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
          borderSide: const BorderSide(color: Color(AppConfig.accent)),
        ),
      ),
    );
  }
}
