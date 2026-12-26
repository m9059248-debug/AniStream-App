import 'dart:math' as math;
import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import '../config.dart';

/// Ambient multi-radial dark glow matching AniStream-hindi glassy upgrade CSS
/// so frosted glass BackdropFilter buttons & floating dock actually gleam.
class AniStreamAmbientBackground extends StatelessWidget {
  const AniStreamAmbientBackground({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (!isDark) {
      return ColoredBox(
        color: const Color(AppConfig.bgLight),
        child: child,
      );
    }
    return CustomPaint(
      painter: _AmbientGlowPainter(),
      child: child,
    );
  }
}

class _AmbientGlowPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(rect, Paint()..color = const Color(0xFF05060B));

    final maxSide = math.max(size.width, size.height);

    // Top-left purple glow: rgba(117,40,150,.18)
    final pCenter = Offset(size.width * 0.12, size.height * 0.08);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const RadialGradient(
          colors: [Color(0x36752896), Color(0x00752896)],
        ).createShader(Rect.fromCircle(center: pCenter, radius: maxSide * 0.42)),
    );

    // Top-right crimson glow: rgba(255,0,60,.16)
    final rCenter = Offset(size.width * 0.92, size.height * 0.22);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const RadialGradient(
          colors: [Color(0x30FF003C), Color(0x00FF003C)],
        ).createShader(Rect.fromCircle(center: rCenter, radius: maxSide * 0.46)),
    );

    // Bottom blue glow: rgba(45,70,160,.12)
    final bCenter = Offset(size.width * 0.55, size.height * 0.84);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const RadialGradient(
          colors: [Color(0x282D46A0), Color(0x002D46A0)],
        ).createShader(Rect.fromCircle(center: bCenter, radius: maxSide * 0.48)),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Frosted Expo / Liquid Glass container with specular highlight & soft sheen.
class GlassContainer extends StatelessWidget {
  const GlassContainer({
    super.key,
    required this.child,
    this.borderRadius = 16,
    this.blurSigma = 18,
    this.padding,
    this.tint,
    this.borderColor,
    this.highlight = true,
    this.boxShadow,
  });

  final Widget child;
  final double borderRadius;
  final double blurSigma;
  final EdgeInsetsGeometry? padding;
  final Color? tint;
  final Color? borderColor;
  final bool highlight;
  final List<BoxShadow>? boxShadow;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final defaultTint = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : Colors.white.withValues(alpha: 0.72);
    final defaultBorder = isDark
        ? Colors.white.withValues(alpha: 0.22)
        : Colors.black.withValues(alpha: 0.12);

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow: boxShadow ??
            [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.30 : 0.08),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              color: tint ?? defaultTint,
              borderRadius: BorderRadius.circular(borderRadius),
              border: Border.all(
                color: borderColor ?? defaultBorder,
                width: 1,
              ),
              gradient: highlight
                  ? LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: isDark
                          ? [
                              Colors.white.withValues(alpha: 0.22),
                              Colors.white.withValues(alpha: 0.05),
                              Colors.white.withValues(alpha: 0.015),
                            ]
                          : [
                              Colors.white.withValues(alpha: 0.85),
                              Colors.white.withValues(alpha: 0.55),
                              Colors.white.withValues(alpha: 0.38),
                            ],
                      stops: const [0.0, 0.48, 1.0],
                    )
                  : null,
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Expo / Liquid Glass action button (neutral glass or crimson active glass).
class GlassButton extends StatefulWidget {
  const GlassButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.primary = false,
    this.borderRadius = 14,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
    this.expand = false,
    this.fontSize = 13.5,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool primary;
  final double borderRadius;
  final EdgeInsetsGeometry padding;
  final bool expand;
  final double fontSize;

  @override
  State<GlassButton> createState() => _GlassButtonState();
}

class _GlassButtonState extends State<GlassButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final disabled = widget.onPressed == null;
    final bgColor = widget.primary
        ? const Color(AppConfig.accent).withValues(alpha: isDark ? 0.56 : 0.88)
        : (isDark
            ? Colors.white.withValues(alpha: 0.09)
            : Colors.white.withValues(alpha: 0.72));
    final border = widget.primary
        ? const Color(0xFFFF7896).withValues(alpha: 0.65)
        : (isDark
            ? Colors.white.withValues(alpha: 0.24)
            : Colors.black.withValues(alpha: 0.14));
    final fg = widget.primary
        ? Colors.white
        : Color(isDark ? AppConfig.textDark : AppConfig.textLight);

    final content = Row(
      mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (widget.icon != null) ...[
          Icon(widget.icon, size: widget.fontSize + 4.5, color: fg),
          const SizedBox(width: 6),
        ],
        Flexible(
          child: Text(
            widget.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: fg,
              fontSize: widget.fontSize,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.1,
            ),
          ),
        ),
      ],
    );

    return Opacity(
      opacity: disabled ? 0.45 : 1.0,
      child: AnimatedScale(
        scale: _pressed ? 0.96 : 1.0,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOut,
        child: GestureDetector(
          onTapDown: disabled ? null : (_) => setState(() => _pressed = true),
          onTapUp: disabled ? null : (_) => setState(() => _pressed = false),
          onTapCancel: disabled ? null : () => setState(() => _pressed = false),
          onTap: widget.onPressed,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(widget.borderRadius),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
              child: Container(
                width: widget.expand ? double.infinity : null,
                padding: widget.padding,
                decoration: BoxDecoration(
                  color: bgColor,
                  borderRadius: BorderRadius.circular(widget.borderRadius),
                  border: Border.all(color: border, width: 1),
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: widget.primary
                        ? [
                            Colors.white.withValues(alpha: 0.28),
                            const Color(AppConfig.accent).withValues(alpha: 0.52),
                            const Color(AppConfig.accent2).withValues(alpha: 0.62),
                          ]
                        : (isDark
                            ? [
                                Colors.white.withValues(alpha: 0.22),
                                Colors.white.withValues(alpha: 0.06),
                                Colors.white.withValues(alpha: 0.02),
                              ]
                            : [
                                Colors.white.withValues(alpha: 0.92),
                                Colors.white.withValues(alpha: 0.65),
                              ]),
                  ),
                  boxShadow: widget.primary
                      ? [
                          BoxShadow(
                            color: const Color(AppConfig.accent)
                                .withValues(alpha: 0.30),
                            blurRadius: 16,
                            offset: const Offset(0, 6),
                          ),
                        ]
                      : [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.22),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                ),
                child: content,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Circular Expo / Liquid Glass icon button for top bars & overlays.
class GlassIconButton extends StatelessWidget {
  const GlassIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.size = 38,
    this.iconSize = 19,
    this.active = false,
    this.iconColor,
    this.tooltip,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final double size;
  final double iconSize;
  final bool active;
  final Color? iconColor;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = iconColor ??
        (active
            ? Colors.white
            : Color(isDark ? AppConfig.textDark : AppConfig.textLight));
    final tint = active
        ? const Color(AppConfig.accent).withValues(alpha: 0.56)
        : (isDark
            ? Colors.white.withValues(alpha: 0.10)
            : Colors.white.withValues(alpha: 0.75));
    final border = active
        ? const Color(0xFFFF7896).withValues(alpha: 0.65)
        : (isDark
            ? Colors.white.withValues(alpha: 0.24)
            : Colors.black.withValues(alpha: 0.14));

    final button = ClipOval(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onPressed,
            customBorder: const CircleBorder(),
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: tint,
                border: Border.all(color: border, width: 1),
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: isDark
                      ? [
                          Colors.white.withValues(alpha: active ? 0.30 : 0.24),
                          Colors.white.withValues(alpha: 0.04),
                        ]
                      : [
                          Colors.white.withValues(alpha: 0.90),
                          Colors.white.withValues(alpha: 0.58),
                        ],
                ),
              ),
              child: Icon(icon, size: iconSize, color: fg),
            ),
          ),
        ),
      ),
    );

    if (tooltip != null && tooltip!.isNotEmpty) {
      return Tooltip(message: tooltip!, child: button);
    }
    return button;
  }
}

class DockNavItem {
  const DockNavItem({
    required this.icon,
    required this.label,
  });

  final IconData icon;
  final String label;
}

/// Floating centered Expo / Liquid Glass pill dock matching AniStream-hindi
/// website bottom-nav (5 icons: Home, Ongoing, Series, Movies, Fan Dub)
/// with magnification lift, floating tooltip label, and active dot indicator.
class FloatingGlassDock extends StatefulWidget {
  const FloatingGlassDock({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
  });

  final List<DockNavItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  State<FloatingGlassDock> createState() => _FloatingGlassDockState();
}

class _FloatingGlassDockState extends State<FloatingGlassDock> {
  double? _pointerX;
  int? _hoveredIndex;

  static const double _itemWidth = 44.0;
  static const double _itemGap = 8.0;

  void _updatePointer(double localX) {
    final totalPerItem = _itemWidth + _itemGap;
    int? bestIdx;
    double bestDist = 40;
    for (int i = 0; i < widget.items.length; i++) {
      final center = 10.0 + i * totalPerItem + _itemWidth / 2;
      final dist = (localX - center).abs();
      if (dist < bestDist) {
        bestDist = dist;
        bestIdx = i;
      }
    }
    setState(() {
      _pointerX = localX;
      _hoveredIndex = bestIdx;
    });
  }

  void _clearPointer() {
    setState(() {
      _pointerX = null;
      _hoveredIndex = null;
    });
  }

  double _scaleFor(int i) {
    final px = _pointerX;
    if (px == null) return 1.0;
    final center = 10.0 + i * (_itemWidth + _itemGap) + _itemWidth / 2;
    final d = (px - center).abs();
    if (d >= 100) return 1.0;
    return 1.0 + 0.28 * math.pow(1.0 - d / 100.0, 1.5);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pillTint = isDark
        ? const Color(0xFF0A0B12).withValues(alpha: 0.68)
        : Colors.white.withValues(alpha: 0.78);
    final pillBorder = isDark
        ? Colors.white.withValues(alpha: 0.24)
        : Colors.black.withValues(alpha: 0.14);

    return Listener(
      onPointerDown: (e) => _updatePointer(e.localPosition.dx),
      onPointerMove: (e) => _updatePointer(e.localPosition.dx),
      onPointerUp: (_) {
        if (_hoveredIndex != null) {
          widget.onSelected(_hoveredIndex!);
        }
        _clearPointer();
      },
      onPointerCancel: (_) => _clearPointer(),
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.bottomCenter,
        children: [
          // Frosted floating pill dock
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.55 : 0.16),
                  blurRadius: 34,
                  offset: const Offset(0, 14),
                ),
                BoxShadow(
                  color: const Color(AppConfig.accent).withValues(alpha: 0.10),
                  blurRadius: 22,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 26, sigmaY: 26),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 11),
                  decoration: BoxDecoration(
                    color: pillTint,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: pillBorder, width: 1),
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: isDark
                          ? [
                              Colors.white.withValues(alpha: 0.18),
                              Colors.white.withValues(alpha: 0.04),
                              Colors.black.withValues(alpha: 0.16),
                            ]
                          : [
                              Colors.white.withValues(alpha: 0.94),
                              Colors.white.withValues(alpha: 0.72),
                            ],
                      stops: isDark ? const [0.0, 0.42, 1.0] : null,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: List.generate(widget.items.length, (i) {
                      final item = widget.items[i];
                      final active = i == widget.selectedIndex;
                      final scale = _scaleFor(i);
                      final lift = (scale - 1.0) * -22.0;

                      return Padding(
                        padding: EdgeInsets.only(
                          left: i == 0 ? 0 : _itemGap,
                        ),
                        child: GestureDetector(
                          onTap: () => widget.onSelected(i),
                          child: SizedBox(
                            width: _itemWidth,
                            child: Stack(
                              clipBehavior: Clip.none,
                              alignment: Alignment.center,
                              children: [
                                // Floating tooltip pill above magnified icon
                                if (_hoveredIndex == i)
                                  Positioned(
                                    top: -42,
                                    child: GlassContainer(
                                      borderRadius: 10,
                                      blurSigma: 14,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 4,
                                      ),
                                      tint: const Color(0xE818181B),
                                      borderColor:
                                          Colors.white.withValues(alpha: 0.24),
                                      child: Text(
                                        item.label,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ),
                                Transform.translate(
                                  offset: Offset(0, lift),
                                  child: Transform.scale(
                                    scale: scale,
                                    alignment: Alignment.bottomCenter,
                                    child: AnimatedContainer(
                                      duration:
                                          const Duration(milliseconds: 180),
                                      width: 38,
                                      height: 38,
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(12),
                                        color: active
                                            ? const Color(AppConfig.accent)
                                                .withValues(alpha: 0.56)
                                            : (isDark
                                                ? Colors.white
                                                    .withValues(alpha: 0.09)
                                                : Colors.black
                                                    .withValues(alpha: 0.06)),
                                        border: Border.all(
                                          color: active
                                              ? const Color(0xFFFF8BA4)
                                              : (isDark
                                                  ? Colors.white
                                                      .withValues(alpha: 0.22)
                                                  : Colors.black
                                                      .withValues(alpha: 0.14)),
                                          width: active ? 1.2 : 1,
                                        ),
                                        gradient: LinearGradient(
                                          begin: Alignment.topCenter,
                                          end: Alignment.bottomCenter,
                                          colors: active
                                              ? [
                                                  Colors.white
                                                      .withValues(alpha: 0.30),
                                                  const Color(AppConfig.accent)
                                                      .withValues(alpha: 0.58),
                                                ]
                                              : (isDark
                                                  ? [
                                                      Colors.white.withValues(
                                                          alpha: 0.20),
                                                      Colors.white.withValues(
                                                          alpha: 0.03),
                                                    ]
                                                  : [
                                                      Colors.white.withValues(
                                                          alpha: 0.85),
                                                      Colors.white.withValues(
                                                          alpha: 0.45),
                                                    ]),
                                        ),
                                        boxShadow: active
                                            ? [
                                                BoxShadow(
                                                  color: const Color(
                                                          AppConfig.accent)
                                                      .withValues(alpha: 0.42),
                                                  blurRadius: 12,
                                                  offset: const Offset(0, 4),
                                                ),
                                              ]
                                            : null,
                                      ),
                                      child: Icon(
                                        item.icon,
                                        size: 19,
                                        color: active
                                            ? Colors.white
                                            : Color(isDark
                                                ? AppConfig.textDark
                                                : AppConfig.textLight),
                                      ),
                                    ),
                                  ),
                                ),
                                // Active bottom dot indicator (matching website dock ::after)
                                Positioned(
                                  bottom: -6.5,
                                  child: AnimatedScale(
                                    scale: active ? 1.0 : 0.0,
                                    duration: const Duration(milliseconds: 220),
                                    child: Container(
                                      width: 4.5,
                                      height: 4.5,
                                      decoration: BoxDecoration(
                                        color: active
                                            ? Colors.white
                                            : Colors.transparent,
                                        shape: BoxShape.circle,
                                        boxShadow: [
                                          BoxShadow(
                                            color: const Color(AppConfig.accent)
                                                .withValues(alpha: 0.9),
                                            blurRadius: 6,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
