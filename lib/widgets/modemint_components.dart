import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Compatibility typedef so existing callers can reference either AzovynLogo or ModeMintLogo.
typedef ModeMintLogo = AzovynLogo;

/// Original geometric Azovyn vector brand mark (Hexagon + stylized 'A' + control node).
class AzovynLogo extends StatelessWidget {
  final double size;

  const AzovynLogo({super.key, this.size = 32});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppTheme.background,
        borderRadius: BorderRadius.circular(size * 0.26),
      ),
      child: CustomPaint(
        size: Size(size, size),
        painter: _AzovynVectorPainter(),
      ),
    );
  }
}

class _AzovynVectorPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final cx = s / 2;
    final cy = s / 2;

    Path hexPath(double radius) {
      final path = Path();
      for (int i = 0; i < 6; i++) {
        final angle = (-90 + i * 60) * math.pi / 180;
        final pt = Offset(cx + radius * math.cos(angle), cy + radius * math.sin(angle));
        if (i == 0) {
          path.moveTo(pt.dx, pt.dy);
        } else {
          path.lineTo(pt.dx, pt.dy);
        }
      }
      path.close();
      return path;
    }

    // Subtle radial aurora backdrop glow
    final bgGlow = Paint()
      ..shader = RadialGradient(
        colors: [
          AppTheme.electricCyan.withValues(alpha: 0.20),
          Colors.transparent,
        ],
      ).createShader(Rect.fromCircle(center: Offset(cx, cy), radius: s * 0.44));
    canvas.drawCircle(Offset(cx, cy), s * 0.44, bgGlow);

    // Outer subtle hexagon ring
    canvas.drawPath(
      hexPath(s * 0.40),
      Paint()
        ..color = AppTheme.electricCyan.withValues(alpha: 0.30)
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.025
        ..strokeJoin = StrokeJoin.round,
    );

    // Main Midnight Aurora gradient hexagon shell
    final hexGrad = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [AppTheme.electricCyan, AppTheme.auroraMint, AppTheme.violetAccent],
    ).createShader(Rect.fromLTWH(0, 0, s, s));

    canvas.drawPath(
      hexPath(s * 0.34),
      Paint()
        ..shader = hexGrad
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.5, s * 0.042)
        ..strokeJoin = StrokeJoin.round,
    );

    // Inner violet chevron accent
    final innerA = Path()
      ..moveTo(cx - s * 0.11, cy + s * 0.15)
      ..lineTo(cx, cy - s * 0.09)
      ..lineTo(cx + s * 0.11, cy + s * 0.15);
    canvas.drawPath(
      innerA,
      Paint()
        ..color = AppTheme.violetAccent.withValues(alpha: 0.78)
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.2, s * 0.032)
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    // Main stylized 'A' chevron
    final outerA = Path()
      ..moveTo(cx - s * 0.18, cy + s * 0.19)
      ..lineTo(cx, cy - s * 0.20)
      ..lineTo(cx + s * 0.18, cy + s * 0.19);
    canvas.drawPath(
      outerA,
      Paint()
        ..color = AppTheme.electricCyan
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.8, s * 0.056)
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    // Rising control-switch diagonal connector
    canvas.drawLine(
      Offset(cx - s * 0.19, cy + s * 0.19),
      Offset(cx + s * 0.24, cy - s * 0.12),
      Paint()
        ..color = AppTheme.auroraMint
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.4, s * 0.042)
        ..strokeCap = StrokeCap.round,
    );

    // Central control node dot
    final nodeCenter = Offset(cx, cy + s * 0.03);
    canvas.drawCircle(nodeCenter, math.max(2.0, s * 0.068), Paint()..color = AppTheme.auroraMint);
    canvas.drawCircle(
      nodeCenter,
      math.max(1.0, s * 0.030),
      Paint()..color = const Color(0xFFF5F7FF),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class ModeMintAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  final String? subtitle;
  final bool showLogo;
  final List<Widget>? actions;

  const ModeMintAppBar({
    super.key,
    required this.title,
    this.subtitle,
    this.showLogo = false,
    this.actions,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    return AppBar(
      titleSpacing: 16,
      title: Row(
        children: [
          if (showLogo) ...[
            const ModeMintLogo(size: 34),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: showLogo ? 19 : 18,
                    fontWeight: FontWeight.w800,
                    color: c.textPrimary,
                    letterSpacing: -0.4,
                  ),
                ),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                      color: c.textSecondary,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
      actions: actions,
    );
  }

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);
}

class DashboardCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? borderColor;
  final Color? backgroundColor;
  final VoidCallback? onTap;

  const DashboardCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.borderColor,
    this.backgroundColor,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    final box = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: backgroundColor ?? c.surface,
        borderRadius: BorderRadius.circular(AppTheme.radiusCard),
        border: Border.all(color: borderColor ?? c.border, width: 1),
      ),
      child: child,
    );

    if (onTap == null) return box;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppTheme.radiusCard),
        onTap: onTap,
        child: box,
      ),
    );
  }
}

class QuickActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color? accentColor;
  final bool isActive;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  const QuickActionButton({
    super.key,
    required this.icon,
    required this.label,
    this.accentColor,
    this.isActive = false,
    required this.onTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    final color = accentColor ?? c.mint;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppTheme.radiusControl),
        onTap: onTap,
        onLongPress: onLongPress,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
          decoration: BoxDecoration(
            color: isActive ? color.withValues(alpha: 0.14) : c.surfaceElevated,
            borderRadius: BorderRadius.circular(AppTheme.radiusControl),
            border: Border.all(
              color: isActive ? color.withValues(alpha: 0.55) : c.border,
              width: 1,
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: isActive ? color : c.textPrimary, size: 22),
              const SizedBox(height: 8),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: isActive ? color : c.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class FeatureStatusCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final String statusText;
  final bool isActive;
  final Color? activeColor;
  final Widget? trailing;
  final VoidCallback? onTap;

  const FeatureStatusCard({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.statusText,
    required this.isActive,
    this.activeColor,
    this.trailing,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    final color = activeColor ?? c.mint;

    return DashboardCard(
      onTap: onTap,
      borderColor: isActive ? color.withValues(alpha: 0.45) : c.border,
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: isActive ? color.withValues(alpha: 0.14) : c.surfaceElevated,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: isActive ? color : c.textSecondary, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        title,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                          color: c.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: isActive ? color.withValues(alpha: 0.16) : c.surfaceElevated,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        statusText,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: isActive ? color : c.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: TextStyle(fontSize: 12, color: c.textSecondary, height: 1.3),
                ),
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 8),
            trailing!,
          ],
        ],
      ),
    );
  }
}

class PermissionStatusCard extends StatelessWidget {
  final String title;
  final String reason;
  final String dependentFeature;
  final bool isGranted;
  final VoidCallback onAction;
  final String? manualTip;

  const PermissionStatusCard({
    super.key,
    required this.title,
    required this.reason,
    required this.dependentFeature,
    required this.isGranted,
    required this.onAction,
    this.manualTip,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    final statusColor = isGranted ? c.mint : c.warning;

    return DashboardCard(
      borderColor: isGranted ? c.border : c.warning.withValues(alpha: 0.4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                isGranted ? Icons.check_circle_rounded : Icons.error_outline_rounded,
                color: statusColor,
                size: 20,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: c.textPrimary),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Used by: $dependentFeature',
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: c.teal),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (isGranted)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: c.mint.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'Granted',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: c.mint),
                  ),
                )
              else
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: c.mint,
                    foregroundColor: const Color(0xFF062018),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: onAction,
                  child: const Text('Open Settings', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(reason, style: TextStyle(fontSize: 12.5, color: c.textSecondary, height: 1.35)),
          if (!isGranted && manualTip != null) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: c.surfaceElevated,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline_rounded, size: 15, color: c.textSecondary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      manualTip!,
                      style: TextStyle(fontSize: 11.5, color: c.textSecondary, height: 1.35),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class ModeCard extends StatelessWidget {
  final IconData icon;
  final String name;
  final String subtitle;
  final bool isActive;
  final Color? accentColor;
  final VoidCallback onTap;

  const ModeCard({
    super.key,
    required this.icon,
    required this.name,
    required this.subtitle,
    required this.isActive,
    this.accentColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    final color = accentColor ?? c.mint;

    return DashboardCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      borderColor: isActive ? color : c.border,
      backgroundColor: isActive ? color.withValues(alpha: 0.12) : c.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Icon(icon, color: isActive ? color : c.textSecondary, size: 22),
              if (isActive)
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              color: isActive ? color : c.textPrimary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11.5, color: c.textSecondary, height: 1.25),
          ),
        ],
      ),
    );
  }
}

class SectionHeader extends StatelessWidget {
  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;

  const SectionHeader({
    super.key,
    required this.title,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: c.textPrimary,
            letterSpacing: -0.2,
          ),
        ),
        if (actionLabel != null && onAction != null)
          TextButton(
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            onPressed: onAction,
            child: Text(
              actionLabel!,
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: c.mint),
            ),
          ),
      ],
    );
  }
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: c.surfaceElevated.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(AppTheme.radiusControl),
        border: Border.all(color: c.border),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 28, color: c.textSecondary),
          const SizedBox(height: 10),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: c.textPrimary),
          ),
          const SizedBox(height: 4),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: c.textSecondary, height: 1.35),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 12),
            FilledButton.tonal(
              onPressed: onAction,
              child: Text(actionLabel!, style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
          ],
        ],
      ),
    );
  }
}

class SettingsTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final Color? iconColor;

  const SettingsTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: (iconColor ?? c.mint).withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 19, color: iconColor ?? c.mint),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: c.textPrimary),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      style: TextStyle(fontSize: 12, color: c.textSecondary, height: 1.3),
                    ),
                  ],
                ],
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}

class ConfirmationBottomSheet extends StatelessWidget {
  final IconData icon;
  final String title;
  final String body;
  final String confirmLabel;
  final String cancelLabel;
  final bool isDestructive;

  const ConfirmationBottomSheet({
    super.key,
    required this.icon,
    required this.title,
    required this.body,
    required this.confirmLabel,
    this.cancelLabel = 'Cancel',
    this.isDestructive = false,
  });

  static Future<bool> show(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String body,
    required String confirmLabel,
    String cancelLabel = 'Cancel',
    bool isDestructive = false,
  }) async {
    final res = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.of(context).surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => ConfirmationBottomSheet(
        icon: icon,
        title: title,
        body: body,
        confirmLabel: confirmLabel,
        cancelLabel: cancelLabel,
        isDestructive: isDestructive,
      ),
    );
    return res == true;
  }

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    final accent = isDestructive ? c.danger : c.mint;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(color: c.border, borderRadius: BorderRadius.circular(10)),
            ),
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: accent, size: 24),
          ),
          const SizedBox(height: 14),
          Text(
            title,
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: c.textPrimary),
          ),
          const SizedBox(height: 8),
          Text(
            body,
            style: TextStyle(fontSize: 13.5, color: c.textSecondary, height: 1.45),
          ),
          const SizedBox(height: 22),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: c.border),
                    foregroundColor: c.textSecondary,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: () => Navigator.pop(context, false),
                  child: Text(cancelLabel, style: const TextStyle(fontWeight: FontWeight.w600)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: accent,
                    foregroundColor: isDestructive ? Colors.white : const Color(0xFF062018),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: () => Navigator.pop(context, true),
                  child: Text(confirmLabel, style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ),
          ],
        ),
      ),
    );
  }
}

/// Glowing cyan-mint-to-violet gradient circular progress dial used in Focus Timer and Short-Video Guard.
class GradientRingProgress extends StatelessWidget {
  final double size;
  final double progress;
  final double strokeWidth;
  final Widget child;
  final List<Color>? colors;
  final bool openArc;

  const GradientRingProgress({
    super.key,
    required this.size,
    required this.progress,
    required this.child,
    this.strokeWidth = 11,
    this.colors,
    this.openArc = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    final gradColors = colors ?? [c.mint, c.teal, c.violet];
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: size * 0.86,
            height: size * 0.86,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: gradColors.first.withValues(alpha: 0.14),
                  blurRadius: 28,
                  spreadRadius: 2,
                ),
              ],
            ),
          ),
          CustomPaint(
            size: Size(size, size),
            painter: _GradientRingPainter(
              progress: progress.clamp(0.0, 1.0),
              strokeWidth: strokeWidth,
              trackColor: c.surfaceElevated,
              colors: gradColors,
              openArc: openArc,
            ),
          ),
          child,
        ],
      ),
    );
  }
}

class _GradientRingPainter extends CustomPainter {
  final double progress;
  final double strokeWidth;
  final Color trackColor;
  final List<Color> colors;
  final bool openArc;

  const _GradientRingPainter({
    required this.progress,
    required this.strokeWidth,
    required this.trackColor,
    required this.colors,
    this.openArc = false,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width - strokeWidth) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final double startAngle = openArc ? (math.pi * 0.78) : (-math.pi / 2);
    final double totalSweep = openArc ? (math.pi * 1.44) : (2 * math.pi);

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    if (openArc) {
      canvas.drawArc(rect, startAngle, totalSweep, false, trackPaint);
    } else {
      canvas.drawCircle(center, radius, trackPaint);
    }

    if (progress <= 0.001) return;

    final sweep = totalSweep * progress;
    final fgPaint = Paint()
      ..shader = SweepGradient(
        startAngle: 0,
        endAngle: math.pi * 2,
        colors: [...colors, colors.first],
        transform: GradientRotation(startAngle),
      ).createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(rect, startAngle, sweep, false, fgPaint);

    if (openArc) {
      final tipAngle = startAngle + sweep;
      final tipCenter = Offset(
        center.dx + radius * math.cos(tipAngle),
        center.dy + radius * math.sin(tipAngle),
      );
      canvas.drawCircle(tipCenter, strokeWidth * 0.68, Paint()..color = colors.first);
      canvas.drawCircle(tipCenter, strokeWidth * 0.34, Paint()..color = Colors.white);
    }
  }

  @override
  bool shouldRepaint(covariant _GradientRingPainter old) =>
      old.progress != progress || old.trackColor != trackColor || old.openArc != openArc;
}

/// Sleek gradient CTA pill button matching the ModeMint hero aesthetic.
class GradientPillButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final List<Color>? colors;

  const GradientPillButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.colors,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    final grad = colors ?? [c.mint, c.teal];
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(28),
        onTap: onPressed,
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: grad),
            borderRadius: BorderRadius.circular(28),
            boxShadow: [
              BoxShadow(
                color: grad.first.withValues(alpha: 0.28),
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, color: const Color(0xFF062018), size: 19),
                const SizedBox(width: 8),
              ],
              Text(
                label,
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF062018),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Compact 2x3 feature grid tile for the Home dashboard.
class FeatureGridTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String status;
  final Color accentColor;
  final bool isHighlighted;
  final VoidCallback onTap;

  const FeatureGridTile({
    super.key,
    required this.icon,
    required this.title,
    required this.status,
    required this.accentColor,
    required this.onTap,
    this.isHighlighted = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    return DashboardCard(
      onTap: onTap,
      padding: const EdgeInsets.all(12),
      borderColor: isHighlighted ? accentColor.withValues(alpha: 0.5) : c.border,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: accentColor.withValues(alpha: 0.3)),
            ),
            child: Icon(icon, color: accentColor, size: 20),
          ),
          const SizedBox(height: 9),
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: c.textPrimary),
          ),
          const SizedBox(height: 2),
          Text(
            status,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: isHighlighted ? accentColor : c.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
