import 'package:material_ui/material_ui.dart';

import '../config.dart';
import '../models.dart';
import '../native_bridge.dart';
import '../supabase_service.dart';
import '../update_service.dart';
import '../widgets/glass_widgets.dart';
import '../widgets/player_view.dart';
import '../widgets/update_dialog.dart';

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
    this.currentVersion = AppConfig.appVersion,
    this.availableUpdate,
    this.onCheckForUpdate,
  });

  final SupabaseService supabase;
  final AuthSession? session;
  final List<WatchHistoryItem> watchHistory;
  final List<AnimeItem> likedAnime;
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
  bool _obscurePassword = true;
  bool _messageIsSuccess = false;
  bool _showResendVerify = false;
  String _message = '';
  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _emailCtrl = TextEditingController();
  final TextEditingController _passwordCtrl = TextEditingController();

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  void _setMessage(String text, {bool success = false, bool resend = false}) {
    setState(() {
      _message = text;
      _messageIsSuccess = success;
      _showResendVerify = resend;
    });
  }

  Future<void> _submitAuth() async {
    final name = _nameCtrl.text.trim();
    final email = _emailCtrl.text.trim();
    final pass = _passwordCtrl.text;

    if (_isSignup && name.length < 2) {
      _setMessage('Kripya apna poora naam daalein (kam se kam 2 letters).');
      return;
    }
    if (email.isEmpty || !email.contains('@') || !email.contains('.')) {
      _setMessage('Valid email address daalein.');
      return;
    }
    if (_isSignup ? pass.length < 8 : pass.isEmpty) {
      _setMessage(
        _isSignup
            ? 'Password kam se kam 8 characters ka hona chahiye.'
            : 'Apna password daalein.',
      );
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
        final loggedIn = await widget.supabase.signUp(email, pass, name);
        if (!mounted) return;
        if (!loggedIn) {
          setState(() => _isSignup = false);
          _setMessage(
            'Account ban gaya! Apna email (inbox/spam) verify karke phir login karein.',
            success: true,
            resend: true,
          );
          return;
        }
        _passwordCtrl.clear();
        _setMessage('Account ban gaya aur login ho gaya!', success: true);
      } else {
        await widget.supabase.signIn(email, pass);
        _passwordCtrl.clear();
      }
      widget.onAuthChanged();
    } catch (e) {
      final errText = e.toString();
      _setMessage(
        errText,
        resend: errText.toLowerCase().contains('verify nahi hua'),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _loginWithGoogle() async {
    final oauthUrl = widget.supabase.buildGoogleOAuthUrl();
    _setMessage(
      'Browser mein Google account chunein. Return hone par automatic login ho jayega.',
      success: true,
    );
    await NativeBridge.openUrl(oauthUrl);
  }

  Future<void> _resendVerification() async {
    final email = _emailCtrl.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      _setMessage('Verification link bhejne ke liye pehle email daalein.');
      return;
    }
    setState(() => _busy = true);
    try {
      await widget.supabase.resendVerificationEmail(email);
      _setMessage(
        'Verification email dobara bhej diya gaya! Inbox/spam check karein.',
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
                  'Apna registered email daalein. Hum password reset link bhej denge.',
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
                              localMsg = 'Valid email address daalein.';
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
                                  'Reset link bhej diya gaya! Apna inbox / spam folder check karein.';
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

  Future<void> _logout() async {
    await widget.supabase.signOut();
    widget.onAuthChanged();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final card = Color(isDark ? AppConfig.cardDark : AppConfig.cardLight);
    final surface = Color(isDark ? AppConfig.surface2Dark : AppConfig.surfaceLight);
    final textColor = Color(isDark ? AppConfig.textDark : AppConfig.textLight);
    final muted = Color(isDark ? AppConfig.mutedDark : AppConfig.mutedLight);
    final line = Color(isDark ? AppConfig.lineDark : AppConfig.lineLight);

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 28),
      children: [
        // Account card
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: card,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: line),
          ),
          child: widget.session != null
              ? Row(
                  children: [
                    CircleAvatar(
                      radius: 26,
                      backgroundColor: const Color(AppConfig.accent),
                      child: Text(
                        widget.session!.displayName[0].toUpperCase(),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.session!.displayName,
                            style: TextStyle(
                              color: textColor,
                              fontSize: 16.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            widget.session!.email,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: muted, fontSize: 12.5),
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: _logout,
                      child: const Text(
                        'Log out',
                        style: TextStyle(
                          color: Color(AppConfig.accent2),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Login / Sign up segmented tabs
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.06)
                            : Colors.black.withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: line),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: GestureDetector(
                              onTap: () => setState(() {
                                _isSignup = false;
                                _message = '';
                                _showResendVerify = false;
                              }),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 160),
                                padding: const EdgeInsets.symmetric(vertical: 8),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: !_isSignup
                                      ? const Color(AppConfig.accent)
                                          .withValues(alpha: 0.72)
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(9),
                                ),
                                child: Text(
                                  'Log in',
                                  style: TextStyle(
                                    color: !_isSignup ? Colors.white : muted,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Expanded(
                            child: GestureDetector(
                              onTap: () => setState(() {
                                _isSignup = true;
                                _message = '';
                                _showResendVerify = false;
                              }),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 160),
                                padding: const EdgeInsets.symmetric(vertical: 8),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: _isSignup
                                      ? const Color(AppConfig.accent)
                                          .withValues(alpha: 0.72)
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(9),
                                ),
                                child: Text(
                                  'Create account',
                                  style: TextStyle(
                                    color: _isSignup ? Colors.white : muted,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (_isSignup) ...[
                      _field(
                        _nameCtrl,
                        'Full Name (e.g. Rohan Sharma)',
                        surface,
                        textColor,
                        muted,
                        line,
                      ),
                      const SizedBox(height: 9),
                    ],
                    _field(
                      _emailCtrl,
                      'Email address',
                      surface,
                      textColor,
                      muted,
                      line,
                      keyboard: TextInputType.emailAddress,
                    ),
                    const SizedBox(height: 9),
                    _field(
                      _passwordCtrl,
                      _isSignup
                          ? 'Password (min 8 characters)'
                          : 'Password',
                      surface,
                      textColor,
                      muted,
                      line,
                      obscure: _obscurePassword,
                      suffix: IconButton(
                        icon: Icon(
                          _obscurePassword
                              ? Icons.visibility_rounded
                              : Icons.visibility_off_rounded,
                          color: muted,
                          size: 19,
                        ),
                        onPressed: () => setState(
                          () => _obscurePassword = !_obscurePassword,
                        ),
                      ),
                    ),
                    if (!_isSignup)
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: _showForgotPasswordDialog,
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 4,
                            ),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: const Text(
                            'Forgot password?',
                            style: TextStyle(
                              color: Color(AppConfig.accent2),
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    const SizedBox(height: 10),
                    GlassButton(
                      label: _busy
                          ? 'Please wait...'
                          : (_isSignup ? 'Create account' : 'Log in'),
                      primary: true,
                      expand: true,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      onPressed: _busy ? null : _submitAuth,
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(child: Divider(color: line, height: 1)),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: Text(
                            'OR',
                            style: TextStyle(
                              color: muted,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Expanded(child: Divider(color: line, height: 1)),
                      ],
                    ),
                    const SizedBox(height: 12),
                    // Continue with Google button
                    Material(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(13),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: _busy ? null : _loginWithGoogle,
                        child: Container(
                          height: 45,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(13),
                            border: Border.all(
                              color: Colors.black.withValues(alpha: 0.12),
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Container(
                                width: 22,
                                height: 22,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: const Color(0xFF4285F4),
                                    width: 1.8,
                                  ),
                                ),
                                child: const Text(
                                  'G',
                                  style: TextStyle(
                                    color: Color(0xFF4285F4),
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w900,
                                    height: 1,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              const Text(
                                'Continue with Google',
                                style: TextStyle(
                                  color: Color(0xFF171717),
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (_message.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: (_messageIsSuccess
                                  ? const Color(0xFF00E676)
                                  : const Color(AppConfig.accent))
                              .withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: (_messageIsSuccess
                                    ? const Color(0xFF00E676)
                                    : const Color(AppConfig.accent))
                                .withValues(alpha: 0.45),
                          ),
                        ),
                        child: Text(
                          _message,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: _messageIsSuccess
                                ? const Color(0xFF00E676)
                                : const Color(AppConfig.accent2),
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            height: 1.35,
                          ),
                        ),
                      ),
                    ],
                    if (_showResendVerify)
                      TextButton(
                        onPressed: _busy ? null : _resendVerification,
                        child: const Text(
                          'Resend verification email',
                          style: TextStyle(
                            color: Color(AppConfig.accent2),
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                  ],
                ),
        ),

        const SizedBox(height: 14),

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
              color: const Color(AppConfig.accent),
            ),
            title: Text(
              widget.isLightMode ? 'Light Mode' : 'Dark Mode',
              style: TextStyle(color: textColor, fontWeight: FontWeight.w700),
            ),
            subtitle: Text(
              'App theme switch karein',
              style: TextStyle(color: muted, fontSize: 12),
            ),
            trailing: Switch(
              value: widget.isLightMode,
              activeThumbColor: const Color(AppConfig.accent),
              onChanged: (_) => widget.onToggleTheme(),
            ),
          ),
        ),

        const SizedBox(height: 10),

        // Built-in AbyssPlayer iframe test tile (from player-oifh0u.html)
        Material(
          color: card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: line),
          ),
          clipBehavior: Clip.antiAlias,
          child: ListTile(
            leading: const Icon(
              Icons.play_circle_fill_rounded,
              color: Color(AppConfig.accent),
            ),
            title: Text(
              'AbyssPlayer Embed',
              style: TextStyle(color: textColor, fontWeight: FontWeight.w700),
            ),
            subtitle: Text(
              'player.abyssplayer.com/gpWACWwjd',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: muted, fontSize: 12),
            ),
            trailing: Icon(Icons.chevron_right_rounded, color: muted),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const _AbyssPlayerTestScreen(
                    streamUrl: 'https://player.abyssplayer.com/gpWACWwjd',
                  ),
                ),
              );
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
            'Abhi koi anime like nahi kiya hai.',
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
            'Abhi koi episode dekha nahi gaya hai.',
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
  }) {
    return TextField(
      controller: ctrl,
      obscureText: obscure,
      keyboardType: keyboard,
      style: TextStyle(color: textColor, fontSize: 14),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(color: muted, fontSize: 13.5),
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

class _AbyssPlayerTestScreen extends StatefulWidget {
  const _AbyssPlayerTestScreen({required this.streamUrl});
  final String streamUrl;

  @override
  State<_AbyssPlayerTestScreen> createState() => _AbyssPlayerTestScreenState();
}

class _AbyssPlayerTestScreenState extends State<_AbyssPlayerTestScreen> {
  bool _isFullscreen = false;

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

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = Color(isDark ? AppConfig.bgDark : AppConfig.bgLight);
    final surface = Color(isDark ? AppConfig.surfaceDark : AppConfig.surfaceLight);
    final textColor = Color(isDark ? AppConfig.textDark : AppConfig.textLight);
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
                  streamUrl: widget.streamUrl,
                  onFullscreenChanged: _toggleFullscreen,
                ),
              ),
              Positioned(
                top: 12,
                left: 12,
                child: IconButton(
                  onPressed: () => _toggleFullscreen(false),
                  icon: const Icon(
                    Icons.fullscreen_exit_rounded,
                    color: Colors.white,
                  ),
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
                    child: Text(
                      'AbyssPlayer Embed',
                      style: TextStyle(
                        color: textColor,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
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
            AspectRatio(
              aspectRatio: 16 / 9,
              child: Container(
                color: Colors.black,
                child: AniPlayerView(
                  streamUrl: widget.streamUrl,
                  onFullscreenChanged: _toggleFullscreen,
                ),
              ),
            ),
            const Expanded(
              child: Center(
                child: Padding(
                  padding: EdgeInsets.all(20),
                  child: Text(
                    'Ad-free AbyssPlayer iframe embed (auto mirror domain fallback active).',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Color(AppConfig.mutedDark),
                      fontSize: 13,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
