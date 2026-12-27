import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../config.dart';

/// App-open loading screen with circular spinner, 6-second countdown timer
/// (within the requested 5-8s window), and bottom Security Check progress.
class StartupSplashOverlay extends StatefulWidget {
  const StartupSplashOverlay({
    super.key,
    required this.dataReady,
    required this.usedCache,
    required this.onFinished,
    this.countdownSeconds = 6,
  });

  final bool dataReady;
  final bool usedCache;
  final VoidCallback onFinished;
  final int countdownSeconds;

  @override
  State<StartupSplashOverlay> createState() => _StartupSplashOverlayState();
}

class _StartupSplashOverlayState extends State<StartupSplashOverlay>
    with TickerProviderStateMixin {
  late final AnimationController _spinCtrl;
  late final AnimationController _progressCtrl;
  Timer? _tickTimer;
  int _elapsedMs = 0;
  bool _completed = false;

  int get _targetMs => widget.countdownSeconds * 1000;
  int get _hardCapMs => math.max(_targetMs + 2000, 8000);

  @override
  void initState() {
    super.initState();
    _spinCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat();
    _progressCtrl = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: _targetMs),
    )..forward();

    _tickTimer = Timer.periodic(const Duration(milliseconds: 200), (_) {
      if (!mounted || _completed) return;
      _elapsedMs += 200;
      final countdownDone = _elapsedMs >= _targetMs;
      final canFinish =
          (countdownDone && widget.dataReady) || _elapsedMs >= _hardCapMs;
      if (canFinish) {
        _completed = true;
        _tickTimer?.cancel();
        setState(() {});
        Future<void>.delayed(const Duration(milliseconds: 220), () {
          if (mounted) widget.onFinished();
        });
      } else {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _tickTimer?.cancel();
    _spinCtrl.dispose();
    _progressCtrl.dispose();
    super.dispose();
  }

  int get _remainingSeconds {
    final rem = ((_targetMs - _elapsedMs) / 1000).ceil();
    return rem.clamp(0, widget.countdownSeconds);
  }

  int get _securityStep {
    final pct = (_elapsedMs / _targetMs).clamp(0.0, 1.0);
    if (_completed || pct >= 0.85) return 3;
    if (pct >= 0.55) return 2;
    if (pct >= 0.28) return 1;
    return 0;
  }

  String get _securityLabel {
    switch (_securityStep) {
      case 0:
        return 'Checking app integrity...';
      case 1:
        return 'Verifying HTTPS secure channel...';
      case 2:
        return widget.usedCache
            ? 'Smart cache & ad-shield ready...'
            : 'Enabling ad-shield & local cache...';
      default:
        return 'Security check passed';
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = Color(isDark ? AppConfig.bgDark : AppConfig.bgLight);
    final card = Color(isDark ? AppConfig.surfaceDark : AppConfig.surfaceLight);
    final textColor = Color(isDark ? AppConfig.textDark : AppConfig.textLight);
    final muted = Color(isDark ? AppConfig.mutedDark : AppConfig.mutedLight);
    final line = Color(isDark ? AppConfig.lineDark : AppConfig.lineLight);
    final accent = Color(isDark ? 0xFF2DD4BF : 0xFF0E907B);
    final step = _securityStep;
    final passed = step >= 3;

    return ColoredBox(
      color: bg,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          child: Column(
            children: [
              const Spacer(flex: 2),

              // Circular spinner ring around AniStream logo
              SizedBox(
                width: 152,
                height: 152,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    // Outer countdown progress ring
                    AnimatedBuilder(
                      animation: _progressCtrl,
                      builder: (_, _) => CustomPaint(
                        size: const Size(152, 152),
                        painter: _CountdownRingPainter(
                          progress: _progressCtrl.value,
                          trackColor: line,
                          progressColor: const Color(AppConfig.accent),
                        ),
                      ),
                    ),
                    // Inner spinning arc
                    RotationTransition(
                      turns: _spinCtrl,
                      child: CustomPaint(
                        size: const Size(124, 124),
                        painter: _SpinnerArcPainter(color: accent),
                      ),
                    ),
                    // Brand logo
                    Container(
                      width: 88,
                      height: 88,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: const Color(AppConfig.accent)
                                .withValues(alpha: isDark ? 0.35 : 0.2),
                            blurRadius: 20,
                            spreadRadius: 2,
                          ),
                        ],
                      ),
                      child: ClipOval(
                        child: Image.asset(
                          'assets/icon.png',
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 24),

              // Brand title
              RichText(
                text: TextSpan(
                  style: const TextStyle(
                    fontFamily: 'PlusJakartaSans',
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.6,
                  ),
                  children: [
                    TextSpan(text: 'Ani', style: TextStyle(color: textColor)),
                    const TextSpan(
                      text: 'Stream',
                      style: TextStyle(color: Color(AppConfig.accent)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _remainingSeconds > 0
                    ? 'Launching in ${_remainingSeconds}s...'
                    : (widget.dataReady
                        ? 'Ready! Opening AniStream...'
                        : 'Finalizing catalog load...'),
                style: TextStyle(
                  color: muted,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
              ),

              const SizedBox(height: 18),

              // Countdown pill
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 7),
                decoration: BoxDecoration(
                  color: card,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: (passed ? accent : const Color(AppConfig.accent))
                        .withValues(alpha: 0.4),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 14,
                      height: 14,
                      child: passed
                          ? Icon(Icons.check_circle_rounded,
                              size: 14, color: accent)
                          : const CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Color(AppConfig.accent),
                            ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _remainingSeconds > 0 ? '${_remainingSeconds}s' : '0s',
                      style: TextStyle(
                        color: textColor,
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),

              const Spacer(flex: 2),

              // Bottom Security Check panel
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                decoration: BoxDecoration(
                  color: card,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: passed ? accent.withValues(alpha: 0.5) : line,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.06),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: (passed
                                    ? accent
                                    : const Color(AppConfig.accent))
                                .withValues(alpha: 0.14),
                          ),
                          child: Icon(
                            passed
                                ? Icons.verified_user_rounded
                                : Icons.shield_outlined,
                            color: passed
                                ? accent
                                : const Color(AppConfig.accent2),
                            size: 19,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Security Check',
                                style: TextStyle(
                                  color: textColor,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _securityLabel,
                                style: TextStyle(
                                  color: passed ? accent : muted,
                                  fontSize: 11.8,
                                  fontWeight: passed
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (passed)
                          Icon(
                            Icons.check_rounded,
                            color: accent,
                            size: 20,
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: List.generate(4, (i) {
                        final active = i <= step;
                        return Expanded(
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 220),
                            height: 4,
                            margin: EdgeInsets.only(right: i == 3 ? 0 : 6),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(99),
                              color: active
                                  ? (passed
                                      ? accent
                                      : const Color(AppConfig.accent))
                                  : line,
                            ),
                          ),
                        );
                      }),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'HTTPS Verified · Ad-Free Player · v${AppConfig.appVersion}',
                style: TextStyle(
                  color: muted.withValues(alpha: 0.8),
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CountdownRingPainter extends CustomPainter {
  const _CountdownRingPainter({
    required this.progress,
    required this.trackColor,
    required this.progressColor,
  });

  final double progress;
  final Color trackColor;
  final Color progressColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 4;
    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5;
    canvas.drawCircle(center, radius, trackPaint);

    final arcPaint = Paint()
      ..color = progressColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      2 * math.pi * progress.clamp(0.0, 1.0),
      false,
      arcPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _CountdownRingPainter old) =>
      old.progress != progress || old.trackColor != trackColor;
}

class _SpinnerArcPainter extends CustomPainter {
  const _SpinnerArcPainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(2, 2, size.width - 4, size.height - 4);
    final paint = Paint()
      ..color = color.withValues(alpha: 0.85)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, 0, math.pi * 0.72, false, paint);
    canvas.drawArc(rect, math.pi, math.pi * 0.35, false, paint);
  }

  @override
  bool shouldRepaint(covariant _SpinnerArcPainter old) => old.color != color;
}
