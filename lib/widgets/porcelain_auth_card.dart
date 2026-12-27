import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Soft ceramic / Porcelain neumorphic color tokens matching the user's
/// reference screenshots in both Light Mode and Dark Mode.
class PorcelainPalette {
  const PorcelainPalette._({
    required this.isDark,
    required this.canvas,
    required this.card,
    required this.inset,
    required this.raised,
    required this.highlight,
    required this.shadow,
    required this.text,
    required this.muted,
    required this.accent,
    required this.accentGlow,
    required this.hairline,
    required this.danger,
  });

  final bool isDark;
  final Color canvas;
  final Color card;
  final Color inset;
  final Color raised;
  final Color highlight;
  final Color shadow;
  final Color text;
  final Color muted;
  final Color accent;
  final Color accentGlow;
  final Color hairline;
  final Color danger;

  factory PorcelainPalette.of(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (isDark) {
      return const PorcelainPalette._(
        isDark: true,
        canvas: Color(0xFF121418),
        card: Color(0xFF1A1D23),
        inset: Color(0xFF111419),
        raised: Color(0xFF21252D),
        highlight: Color(0xFF2B303B),
        shadow: Color(0xFF07080B),
        text: Color(0xFFF3F4F6),
        muted: Color(0xFF8E96A4),
        accent: Color(0xFF2DD4BF),
        accentGlow: Color(0x552DD4BF),
        hairline: Color(0x14FFFFFF),
        danger: Color(0xFFFF5C7C),
      );
    }
    return const PorcelainPalette._(
      isDark: false,
      canvas: Color(0xFFEDECE6),
      card: Color(0xFFF3F2ED),
      inset: Color(0xFFE5E3DC),
      raised: Color(0xFFF7F6F2),
      highlight: Color(0xFFFFFFFF),
      shadow: Color(0xFFD0CEC6),
      text: Color(0xFF1F2120),
      muted: Color(0xFF6F736E),
      accent: Color(0xFF0E907B),
      accentGlow: Color(0x400E907B),
      hairline: Color(0xA6FFFFFF),
      danger: Color(0xFFD93055),
    );
  }
}

/// Tactile Porcelain Sign In / Sign Up card (light & dark mode).
class PorcelainAuthCard extends StatelessWidget {
  const PorcelainAuthCard({
    super.key,
    required this.isSignup,
    required this.busy,
    required this.obscurePassword,
    required this.keepSignedIn,
    required this.message,
    required this.messageIsSuccess,
    required this.showResendVerify,
    required this.nameCtrl,
    required this.emailCtrl,
    required this.passwordCtrl,
    required this.confirmPasswordCtrl,
    required this.onToggleMode,
    required this.onToggleObscure,
    required this.onToggleKeepSignedIn,
    required this.onForgotPassword,
    required this.onSubmit,
    required this.onResendVerification,
  });

  final bool isSignup;
  final bool busy;
  final bool obscurePassword;
  final bool keepSignedIn;
  final String message;
  final bool messageIsSuccess;
  final bool showResendVerify;
  final TextEditingController nameCtrl;
  final TextEditingController emailCtrl;
  final TextEditingController passwordCtrl;
  final TextEditingController confirmPasswordCtrl;
  final ValueChanged<bool> onToggleMode;
  final VoidCallback onToggleObscure;
  final ValueChanged<bool> onToggleKeepSignedIn;
  final VoidCallback onForgotPassword;
  final VoidCallback onSubmit;
  final VoidCallback onResendVerification;

  @override
  Widget build(BuildContext context) {
    final p = PorcelainPalette.of(context);

    return Container(
      padding: const EdgeInsets.fromLTRB(22, 20, 22, 24),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: p.hairline, width: 1.1),
        boxShadow: [
          BoxShadow(
            color: p.highlight.withValues(alpha: p.isDark ? 0.55 : 0.92),
            offset: const Offset(-6, -6),
            blurRadius: 16,
          ),
          BoxShadow(
            color: p.shadow.withValues(alpha: p.isDark ? 0.85 : 0.78),
            offset: const Offset(10, 12),
            blurRadius: 24,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header: ANISTREAM brand dot + Sign in / Sign up raised toggle
          Row(
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: p.accent,
                  boxShadow: [
                    BoxShadow(color: p.accentGlow, blurRadius: 8, spreadRadius: 1),
                  ],
                ),
              ),
              const SizedBox(width: 7),
              Text(
                'ANISTREAM',
                style: TextStyle(
                  color: p.text.withValues(alpha: 0.78),
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.8,
                ),
              ),
              const Spacer(),
              _PorcelainSegmentedToggle(
                isSignup: isSignup,
                palette: p,
                onChanged: onToggleMode,
              ),
            ],
          ),

          const SizedBox(height: 24),

          // Center circular dial medallion with lock / key icon
          Center(
            child: _PorcelainMedallion(
              palette: p,
              icon: isSignup ? Icons.key_rounded : Icons.lock_outline_rounded,
            ),
          ),

          const SizedBox(height: 18),

          // Title & Subtitle
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            child: Column(
              key: ValueKey<bool>(isSignup),
              children: [
                Text(
                  isSignup ? 'Create your key.' : 'Welcome back.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: p.text,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.45,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  isSignup
                      ? 'Create a private account in seconds.'
                      : 'Enter your credentials to unlock your space',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: p.muted,
                    fontSize: 12.2,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 22),

          // Full Name (Sign up only)
          if (isSignup) ...[
            _FieldLabel(label: 'Full name', palette: p),
            const SizedBox(height: 6),
            _PorcelainInsetField(
              controller: nameCtrl,
              hint: 'Rohan Sharma',
              palette: p,
            ),
            const SizedBox(height: 13),
          ],

          // Email Address
          _FieldLabel(label: 'Email address', palette: p),
          const SizedBox(height: 6),
          _PorcelainInsetField(
            controller: emailCtrl,
            hint: 'you@example.com',
            keyboardType: TextInputType.emailAddress,
            palette: p,
          ),

          const SizedBox(height: 13),

          // Password + Forgot? link
          Row(
            children: [
              _FieldLabel(label: 'Password', palette: p),
              const Spacer(),
              if (!isSignup)
                GestureDetector(
                  onTap: onForgotPassword,
                  child: Text(
                    'Forgot?',
                    style: TextStyle(
                      color: p.accent,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          _PorcelainInsetField(
            controller: passwordCtrl,
            hint: 'At least 8 characters',
            obscureText: obscurePassword,
            palette: p,
            suffix: IconButton(
              onPressed: onToggleObscure,
              visualDensity: VisualDensity.compact,
              icon: Icon(
                obscurePassword
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
                color: p.muted,
                size: 18,
              ),
            ),
          ),

          // Confirm password (Sign up only)
          if (isSignup) ...[
            const SizedBox(height: 13),
            _FieldLabel(label: 'Confirm password', palette: p),
            const SizedBox(height: 6),
            _PorcelainInsetField(
              controller: confirmPasswordCtrl,
              hint: 'Re-enter password',
              obscureText: obscurePassword,
              palette: p,
            ),
          ],

          const SizedBox(height: 16),

          // Tactile Keep me signed in switch
          GestureDetector(
            onTap: () => onToggleKeepSignedIn(!keepSignedIn),
            behavior: HitTestBehavior.opaque,
            child: Row(
              children: [
                _PorcelainSwitch(value: keepSignedIn, palette: p),
                const SizedBox(width: 10),
                Text(
                  'Keep me signed in',
                  style: TextStyle(
                    color: p.muted,
                    fontSize: 12.2,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),

          if (isSignup) ...[
            const SizedBox(height: 8),
            Text(
              'After signing up, verify your email from your inbox or spam folder before signing in.',
              style: TextStyle(
                color: p.muted.withValues(alpha: 0.9),
                fontSize: 11.2,
                height: 1.35,
              ),
            ),
          ],

          const SizedBox(height: 20),

          // Raised Ceramic Submit Button
          _PorcelainPrimaryButton(
            label: busy
                ? 'Please wait...'
                : (isSignup ? 'Create Account' : 'Sign in'),
            busy: busy,
            palette: p,
            onPressed: busy ? null : onSubmit,
          ),

          if (message.isNotEmpty) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: (messageIsSuccess ? p.accent : p.danger)
                    .withValues(alpha: p.isDark ? 0.14 : 0.10),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: (messageIsSuccess ? p.accent : p.danger)
                      .withValues(alpha: 0.42),
                ),
              ),
              child: Text(
                message,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: messageIsSuccess ? p.accent : p.danger,
                  fontSize: 12.2,
                  fontWeight: FontWeight.w600,
                  height: 1.35,
                ),
              ),
            ),
          ],

          if (showResendVerify) ...[
            const SizedBox(height: 6),
            TextButton(
              onPressed: busy ? null : onResendVerification,
              child: Text(
                'Resend verification email',
                style: TextStyle(
                  color: p.accent,
                  fontSize: 12.2,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel({required this.label, required this.palette});
  final String label;
  final PorcelainPalette palette;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: TextStyle(
        color: palette.text.withValues(alpha: 0.85),
        fontSize: 12,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}

class _PorcelainSegmentedToggle extends StatelessWidget {
  const _PorcelainSegmentedToggle({
    required this.isSignup,
    required this.palette,
    required this.onChanged,
  });

  final bool isSignup;
  final PorcelainPalette palette;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: palette.inset,
        borderRadius: BorderRadius.circular(99),
        border: Border.all(
          color: palette.shadow.withValues(alpha: palette.isDark ? 0.5 : 0.45),
          width: 0.8,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _tab('Sign in', active: !isSignup, onTap: () => onChanged(false)),
          _tab('Sign up', active: isSignup, onTap: () => onChanged(true)),
        ],
      ),
    );
  }

  Widget _tab(
    String label, {
    required bool active,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: active ? palette.raised : Colors.transparent,
          borderRadius: BorderRadius.circular(99),
          boxShadow: active
              ? [
                  BoxShadow(
                    color: palette.highlight
                        .withValues(alpha: palette.isDark ? 0.4 : 0.9),
                    offset: const Offset(-2, -2),
                    blurRadius: 4,
                  ),
                  BoxShadow(
                    color: palette.shadow
                        .withValues(alpha: palette.isDark ? 0.7 : 0.6),
                    offset: const Offset(2, 2),
                    blurRadius: 5,
                  ),
                ]
              : null,
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? palette.text : palette.muted,
            fontSize: 11.5,
            fontWeight: active ? FontWeight.w800 : FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class _PorcelainMedallion extends StatelessWidget {
  const _PorcelainMedallion({required this.palette, required this.icon});
  final PorcelainPalette palette;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 82,
      height: 82,
      child: CustomPaint(
        painter: _PorcelainDialPainter(palette: palette),
        child: Center(
          child: Container(
            width: 62,
            height: 62,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: palette.inset,
              border: Border.all(
                color: palette.shadow.withValues(alpha: 0.45),
                width: 0.8,
              ),
            ),
            child: Center(
              child: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: palette.raised,
                  border: Border.all(color: palette.hairline, width: 1),
                  boxShadow: [
                    BoxShadow(
                      color: palette.highlight
                          .withValues(alpha: palette.isDark ? 0.45 : 0.95),
                      offset: const Offset(-3, -3),
                      blurRadius: 6,
                    ),
                    BoxShadow(
                      color: palette.shadow
                          .withValues(alpha: palette.isDark ? 0.8 : 0.75),
                      offset: const Offset(4, 4),
                      blurRadius: 8,
                    ),
                  ],
                ),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  child: Icon(
                    icon,
                    key: ValueKey<IconData>(icon),
                    size: 20,
                    color: palette.accent,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PorcelainDialPainter extends CustomPainter {
  const _PorcelainDialPainter({required this.palette});
  final PorcelainPalette palette;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final outerRadius = size.width / 2 - 1;
    final innerRadius = outerRadius - 5;

    final tickPaint = Paint()
      ..color = palette.muted.withValues(alpha: palette.isDark ? 0.35 : 0.45)
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round;

    const tickCount = 24;
    for (int i = 0; i < tickCount; i++) {
      final angle = (i * 2 * math.pi) / tickCount;
      final isMajor = i % 6 == 0;
      final r1 = isMajor ? innerRadius - 1.5 : innerRadius + 0.5;
      final p1 = Offset(
        center.dx + r1 * math.cos(angle),
        center.dy + r1 * math.sin(angle),
      );
      final p2 = Offset(
        center.dx + outerRadius * math.cos(angle),
        center.dy + outerRadius * math.sin(angle),
      );
      canvas.drawLine(p1, p2, tickPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _PorcelainDialPainter oldDelegate) =>
      oldDelegate.palette.isDark != palette.isDark;
}

class _PorcelainInsetField extends StatelessWidget {
  const _PorcelainInsetField({
    required this.controller,
    required this.hint,
    required this.palette,
    this.keyboardType,
    this.obscureText = false,
    this.suffix,
  });

  final TextEditingController controller;
  final String hint;
  final PorcelainPalette palette;
  final TextInputType? keyboardType;
  final bool obscureText;
  final Widget? suffix;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            palette.shadow.withValues(alpha: palette.isDark ? 0.72 : 0.55),
            palette.inset,
            palette.inset,
            palette.highlight.withValues(alpha: palette.isDark ? 0.16 : 0.72),
          ],
          stops: const [0.0, 0.12, 0.88, 1.0],
        ),
        border: Border.all(
          color: palette.shadow.withValues(alpha: palette.isDark ? 0.6 : 0.35),
          width: 0.8,
        ),
      ),
      child: TextField(
        controller: controller,
        obscureText: obscureText,
        keyboardType: keyboardType,
        cursorColor: palette.accent,
        style: TextStyle(
          color: palette.text,
          fontSize: 13.8,
          fontWeight: FontWeight.w600,
        ),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: TextStyle(
            color: palette.muted.withValues(alpha: 0.78),
            fontSize: 13.2,
            fontWeight: FontWeight.w500,
          ),
          suffixIcon: suffix,
          border: InputBorder.none,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 13,
          ),
        ),
      ),
    );
  }
}

class _PorcelainSwitch extends StatelessWidget {
  const _PorcelainSwitch({required this.value, required this.palette});
  final bool value;
  final PorcelainPalette palette;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      width: 38,
      height: 22,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(99),
        color: value
            ? palette.accent.withValues(alpha: palette.isDark ? 0.24 : 0.18)
            : palette.inset,
        border: Border.all(
          color: value
              ? palette.accent.withValues(alpha: 0.55)
              : palette.shadow.withValues(alpha: 0.55),
          width: 0.9,
        ),
      ),
      child: AnimatedAlign(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        alignment: value ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: value ? palette.accent : palette.muted.withValues(alpha: 0.7),
            boxShadow: value
                ? [
                    BoxShadow(
                      color: palette.accentGlow,
                      blurRadius: 6,
                      spreadRadius: 1,
                    ),
                  ]
                : null,
          ),
        ),
      ),
    );
  }
}

class _PorcelainPrimaryButton extends StatelessWidget {
  const _PorcelainPrimaryButton({
    required this.label,
    required this.busy,
    required this.palette,
    required this.onPressed,
  });

  final String label;
  final bool busy;
  final PorcelainPalette palette;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        color: palette.raised,
        border: Border.all(color: palette.hairline, width: 1),
        boxShadow: [
          BoxShadow(
            color: palette.highlight.withValues(alpha: palette.isDark ? 0.5 : 0.95),
            offset: const Offset(-4, -4),
            blurRadius: 10,
          ),
          BoxShadow(
            color: palette.shadow.withValues(alpha: palette.isDark ? 0.85 : 0.75),
            offset: const Offset(5, 6),
            blurRadius: 12,
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (busy)
                  SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: palette.accent,
                    ),
                  )
                else
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: enabled ? palette.accent : palette.muted,
                      boxShadow: enabled
                          ? [
                              BoxShadow(
                                color: palette.accentGlow,
                                blurRadius: 6,
                                spreadRadius: 0.5,
                              ),
                            ]
                          : null,
                    ),
                  ),
                const SizedBox(width: 9),
                Text(
                  label,
                  style: TextStyle(
                    color: enabled ? palette.text : palette.muted,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.2,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
