import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../config/app_branding.dart';
import '../theme/app_theme.dart';

/// Signature **Knurlo Hardware Boot Sequence**:
/// Inspiring cues from Teenage Engineering (tactile rotary calibration + orange detent),
/// Nothing (sequential radial tick ignition), and Linear (crisp hairline wipe & speed):
///   1. 3-frame raster warmup guard (continuous with Android LaunchTheme icon)
///   2. 24-notch rotary bezel sweep locking cleanly at zero with ripple detent
///   3. Sequential shimmer/clip reveal of justified **Knurlo / POCKET · UTILITY · STUDIO**
///   4. 4 hardware capability ticks lighting up (`KEYS · SHIELD · FOCUS · PROFILES`)
///   5. Full-brightness hold before seamless upward aperture hand-off into Home
class KnurloSplashScreen extends StatefulWidget {
  final VoidCallback onFinished;

  const KnurloSplashScreen({super.key, required this.onFinished});

  @override
  State<KnurloSplashScreen> createState() => _KnurloSplashScreenState();
}

class _KnurloSplashScreenState extends State<KnurloSplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  late final Animation<double> _cornerSnap;
  late final Animation<double> _dialRotate;
  late final Animation<double> _tickRing;
  late final Animation<double> _rippleRing;
  late final Animation<double> _markLift;
  late final Animation<double> _titleReveal;
  late final Animation<double> _ruleWipe;
  late final Animation<double> _taglineReveal;
  late final Animation<double> _moduleStrip;

  bool _completed = false;
  bool _animationStarted = false;
  bool _hapticFired = false;
  int _warmupFrames = 0;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1750),
    );

    const expoOut = Cubic(0.16, 1.0, 0.3, 1.0);

    _cornerSnap = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.0, 0.28, curve: expoOut),
    );
    _dialRotate = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.02, 0.40, curve: expoOut),
    );
    _tickRing = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.06, 0.42, curve: Curves.easeOutCubic),
    );
    _rippleRing = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.32, 0.62, curve: Curves.easeOutCubic),
    );
    _markLift = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.18, 0.48, curve: expoOut),
    );
    _titleReveal = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.28, 0.58, curve: expoOut),
    );
    _ruleWipe = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.36, 0.68, curve: expoOut),
    );
    _taglineReveal = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.44, 0.74, curve: expoOut),
    );
    _moduleStrip = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.54, 0.80, curve: Curves.easeOut),
    );

    _controller.addListener(() {
      if (!_hapticFired && _controller.value >= 0.35) {
        _hapticFired = true;
        HapticFeedback.selectionClick();
      }
    });

    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        _finishOnce();
      }
    });

    _scheduleAfterWarmupFrames();
  }

  void _scheduleAfterWarmupFrames() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _completed || _animationStarted) return;
      _warmupFrames++;
      if (_warmupFrames < 3) {
        setState(() {});
        _scheduleAfterWarmupFrames();
      } else {
        _animationStarted = true;
        final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
        if (reduceMotion) {
          _controller.value = 0.82;
          _controller.animateTo(1.0, duration: const Duration(milliseconds: 300));
        } else {
          _controller.forward();
        }
      }
    });
  }

  void _finishOnce() {
    if (_completed || !mounted) return;
    _completed = true;
    widget.onFinished();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    const double lockupWidth = 268;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _finishOnce,
      child: Scaffold(
        backgroundColor: c.background,
        body: SafeArea(
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              final cornerInset = 18.0 + ((1.0 - _cornerSnap.value) * 14.0);
              final cornerAlpha = _cornerSnap.value.clamp(0.0, 1.0);
              final titleProgress = _titleReveal.value.clamp(0.0, 1.0);
              final tagProgress = _taglineReveal.value.clamp(0.0, 1.0);
              final stripProgress = _moduleStrip.value.clamp(0.0, 1.0);
              final dialAngle = (1.0 - _dialRotate.value) * -0.78;
              final markOffsetY = (1.0 - _markLift.value) * 28.0;
              final lockReady = _controller.value >= 0.36;

              return Stack(
                children: [
                  // 4 precision corner camera/instrument registration ticks
                  Positioned.fill(
                    child: IgnorePointer(
                      child: Opacity(
                        opacity: cornerAlpha,
                        child: CustomPaint(
                          painter: _CornerBracketsPainter(
                            color: c.border,
                            accentColor: c.signal,
                            inset: cornerInset,
                          ),
                        ),
                      ),
                    ),
                  ),

                  // Central calibrated lockup
                  Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: SizedBox(
                        width: lockupWidth,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // Rotary encoder dial + 24 calibration ticks + lock ripple
                            Transform.translate(
                              offset: Offset(0, markOffsetY),
                              child: SizedBox(
                                width: 132,
                                height: 132,
                                child: CustomPaint(
                                  painter: _HardwareDialBootPainter(
                                    chassisColor: isDark
                                        ? const Color(0xFF232620)
                                        : const Color(0xFF181A17),
                                    ringColor: const Color(0xFFF4F0E7),
                                    signalColor: c.signal,
                                    tickActiveColor: c.textPrimary,
                                    tickMutedColor: c.border,
                                    dialRotationRad: dialAngle,
                                    tickProgress: _tickRing.value,
                                    rippleProgress: _rippleRing.value,
                                    isLocked: lockReady,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),

                            // Edge-justified Display Wordmark <-> Hardware Status Pill
                            Opacity(
                              opacity: titleProgress,
                              child: Transform.translate(
                                offset: Offset(0, (1.0 - titleProgress) * 14.0),
                                child: SizedBox(
                                  width: lockupWidth,
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    crossAxisAlignment: CrossAxisAlignment.center,
                                    children: [
                                      Flexible(
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          alignment: Alignment.centerLeft,
                                          child: Text(
                                            AppBranding.appName,
                                            style: AppTheme.editorialDisplay(
                                              context,
                                              size: 35,
                                              weight: FontWeight.w700,
                                            ).copyWith(
                                              letterSpacing:
                                                  -0.4 + ((1.0 - titleProgress) * 4.5),
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      AnimatedContainer(
                                        duration: const Duration(milliseconds: 180),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: lockReady
                                              ? c.signal.withValues(alpha: 0.14)
                                              : c.surface,
                                          borderRadius: BorderRadius.circular(5),
                                          border: Border.all(
                                            color: lockReady ? c.signal : c.border,
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Container(
                                              width: 6,
                                              height: 6,
                                              decoration: BoxDecoration(
                                                color: lockReady ? c.signal : c.textMuted,
                                                shape: BoxShape.circle,
                                              ),
                                            ),
                                            const SizedBox(width: 5),
                                            Text(
                                              lockReady ? 'ARMED' : 'BOOT',
                                              style: TextStyle(
                                                fontFamily: 'monospace',
                                                fontSize: 10,
                                                fontWeight: FontWeight.w800,
                                                letterSpacing: 1.0,
                                                color: lockReady ? c.signal : c.textSecondary,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 11),

                            // Precision Wipe Gauge Bar
                            SizedBox(
                              width: lockupWidth,
                              height: 3,
                              child: Stack(
                                children: [
                                  Align(
                                    alignment: Alignment.center,
                                    child: Container(
                                      width: lockupWidth * _ruleWipe.value,
                                      height: 1.5,
                                      color: c.border,
                                    ),
                                  ),
                                  Align(
                                    alignment: Alignment.centerLeft,
                                    child: Container(
                                      width: (lockupWidth * 0.32) * _ruleWipe.value,
                                      height: 2,
                                      color: c.signal,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 11),

                            // True left-to-right justified Tagline row
                            Opacity(
                              opacity: tagProgress,
                              child: Transform.translate(
                                offset: Offset(0, (1.0 - tagProgress) * 10.0),
                                child: SizedBox(
                                  width: lockupWidth,
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Flexible(
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Text(
                                            'POCKET',
                                            style: AppTheme.studioLabel(
                                              context,
                                              size: 10,
                                              color: c.textPrimary,
                                            ),
                                          ),
                                        ),
                                      ),
                                      _pipSquare(c.signal),
                                      Flexible(
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Text(
                                            'UTILITY',
                                            style: AppTheme.studioLabel(
                                              context,
                                              size: 10,
                                              color: c.textPrimary,
                                            ),
                                          ),
                                        ),
                                      ),
                                      _pipSquare(c.signal),
                                      Flexible(
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Text(
                                            'STUDIO',
                                            style: AppTheme.studioLabel(
                                              context,
                                              size: 10,
                                              color: c.textPrimary,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 18),

                            // Sequential hardware capabilities telemetry strip (justifies app purpose)
                            Opacity(
                              opacity: stripProgress,
                              child: SizedBox(
                                width: lockupWidth,
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    _moduleCell(c, 'KEYS', c.signal, stripProgress > 0.15),
                                    _moduleCell(c, 'PROFILES', c.cobalt, stripProgress > 0.40),
                                    _moduleCell(c, 'SHIELD', c.sage, stripProgress > 0.65),
                                    _moduleCell(c, 'FOCUS', c.ochre, stripProgress > 0.88),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                  // Bottom instrument calibration readout + progress underline
                  Positioned(
                    left: 32,
                    right: 32,
                    bottom: 24,
                    child: Opacity(
                      opacity: stripProgress,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'ON-DEVICE ANDROID CONTROL SYSTEM',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 9.5,
                              letterSpacing: 1.4,
                              color: c.textMuted,
                            ),
                          ),
                          const SizedBox(height: 8),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(2),
                            child: SizedBox(
                              width: 112,
                              height: 2,
                              child: LinearProgressIndicator(
                                value: _controller.value.clamp(0.0, 1.0),
                                backgroundColor: c.border,
                                valueColor: AlwaysStoppedAnimation<Color>(c.signal),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _pipSquare(Color color) {
    return Container(
      width: 4,
      height: 4,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(1),
      ),
    );
  }

  Widget _moduleCell(KnurloColors c, String label, Color dotColor, bool lit) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          width: 5,
          height: 5,
          decoration: BoxDecoration(
            color: lit ? dotColor : c.border,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: 8.5,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.7,
            color: lit ? c.textSecondary : c.textMuted,
          ),
        ),
      ],
    );
  }
}

class _CornerBracketsPainter extends CustomPainter {
  final Color color;
  final Color accentColor;
  final double inset;

  const _CornerBracketsPainter({
    required this.color,
    required this.accentColor,
    required this.inset,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;

    const len = 14.0;
    final l = inset;
    final t = inset;
    final r = size.width - inset;
    final b = size.height - inset;

    // Top-left
    canvas.drawLine(Offset(l, t + len), Offset(l, t), p);
    canvas.drawLine(Offset(l, t), Offset(l + len, t), p);
    // Top-right
    canvas.drawLine(Offset(r - len, t), Offset(r, t), p);
    canvas.drawLine(Offset(r, t), Offset(r, t + len), p);
    // Bottom-left
    canvas.drawLine(Offset(l, b - len), Offset(l, b), p);
    canvas.drawLine(Offset(l, b), Offset(l + len, b), p);
    // Bottom-right
    canvas.drawLine(Offset(r - len, b), Offset(r, b), p);
    canvas.drawLine(Offset(r, b), Offset(r, b - len), p);

    // Subtle calibration index tick top-left
    canvas.drawCircle(Offset(l + 5, t + 5), 1.8, Paint()..color = accentColor);
  }

  @override
  bool shouldRepaint(covariant _CornerBracketsPainter old) =>
      old.inset != inset || old.color != color;
}

class _HardwareDialBootPainter extends CustomPainter {
  final Color chassisColor;
  final Color ringColor;
  final Color signalColor;
  final Color tickActiveColor;
  final Color tickMutedColor;
  final double dialRotationRad;
  final double tickProgress;
  final double rippleProgress;
  final bool isLocked;

  const _HardwareDialBootPainter({
    required this.chassisColor,
    required this.ringColor,
    required this.signalColor,
    required this.tickActiveColor,
    required this.tickMutedColor,
    required this.dialRotationRad,
    required this.tickProgress,
    required this.rippleProgress,
    required this.isLocked,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width * 0.5;
    final cy = size.height * 0.5;
    final center = Offset(cx, cy);

    // 24-tick rotary encoder calibration ring outside emblem
    const tickCount = 24;
    final litTicks = (tickProgress * tickCount).round().clamp(0, tickCount);
    final innerR = size.width * 0.41;
    final outerR = size.width * 0.465;

    for (var i = 0; i < tickCount; i++) {
      final angle = (-math.pi / 2) + (i * (2 * math.pi / tickCount));
      final isMajor = i % 6 == 0;
      final lit = i < litTicks;
      final paint = Paint()
        ..color = lit
            ? (isMajor ? signalColor : tickActiveColor.withValues(alpha: 0.60))
            : tickMutedColor.withValues(alpha: 0.45)
        ..strokeWidth = isMajor ? 2.0 : 1.1
        ..strokeCap = StrokeCap.round;

      final r1 = isMajor ? innerR - 2.0 : innerR;
      final r2 = isMajor ? outerR + 1.5 : outerR;
      canvas.drawLine(
        Offset(cx + math.cos(angle) * r1, cy + math.sin(angle) * r1),
        Offset(cx + math.cos(angle) * r2, cy + math.sin(angle) * r2),
        paint,
      );
    }

    // Expanding detent ring on lock click
    if (rippleProgress > 0.01 && rippleProgress < 0.99) {
      final radius = (size.width * 0.30) + (rippleProgress * size.width * 0.22);
      final alpha = (1.0 - rippleProgress).clamp(0.0, 1.0) * 0.45;
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..color = signalColor.withValues(alpha: alpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
    }

    // Core 82x82 machined Knurlo chassis centered inside the calibration ring
    const double s = 82.0;
    final left = cx - (s * 0.5);
    final top = cy - (s * 0.5);
    final rect = Rect.fromLTWH(left, top, s, s);
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(s * 0.24));

    canvas.drawRRect(rrect, Paint()..color = chassisColor);
    canvas.drawRRect(
      rrect.deflate(s * 0.025),
      Paint()
        ..color = (isLocked ? signalColor : ringColor).withValues(alpha: isLocked ? 0.38 : 0.14)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );

    final dialRadius = s * 0.285;
    canvas.save();
    canvas.translate(cx, cy);
    canvas.rotate(dialRotationRad);
    canvas.translate(-cx, -cy);

    final ringPaint = Paint()
      ..color = ringColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.105
      ..strokeCap = StrokeCap.butt;

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: dialRadius),
      math.pi * 0.20,
      math.pi * 1.60,
      false,
      ringPaint,
    );

    canvas.drawLine(
      Offset(cx - dialRadius * 0.05, cy),
      Offset(cx + dialRadius * 1.12, cy),
      Paint()
        ..color = ringColor
        ..strokeWidth = s * 0.095
        ..strokeCap = StrokeCap.square,
    );
    canvas.restore();

    final pipCenter = Offset(cx - dialRadius * 0.32, cy - dialRadius * 0.40);
    canvas.drawCircle(
      pipCenter,
      s * 0.068,
      Paint()..color = signalColor,
    );
  }

  @override
  bool shouldRepaint(covariant _HardwareDialBootPainter old) =>
      old.dialRotationRad != dialRotationRad ||
      old.tickProgress != tickProgress ||
      old.rippleProgress != rippleProgress ||
      old.isLocked != isLocked ||
      old.chassisColor != chassisColor;
}
