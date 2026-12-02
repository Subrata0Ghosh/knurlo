import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/app_theme.dart';

/// Compatibility aliases while screens adopt Knurlo studio components.
typedef ModeMintLogo = KnurloLogo;
typedef AzovynLogo = KnurloLogo;

/// Crisp physical-instrument brand mark for **Knurlo**:
/// Machined bezel containing an indexed rotary dial ring, horizontal key detent,
/// and a single Safety Orange calibration dot. Zero glow halos or circuits.
class KnurloLogo extends StatelessWidget {
  final double size;

  const KnurloLogo({super.key, this.size = 32});

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        size: Size(size, size),
        painter: _KnurloMarkPainter(
          chassisColor: isDark ? const Color(0xFF232620) : const Color(0xFF181A17),
          ringColor: const Color(0xFFF4F0E7),
          signalColor: c.signal,
          borderColor: c.border,
        ),
      ),
    );
  }
}

class _KnurloMarkPainter extends CustomPainter {
  final Color chassisColor;
  final Color ringColor;
  final Color signalColor;
  final Color borderColor;

  const _KnurloMarkPainter({
    required this.chassisColor,
    required this.ringColor,
    required this.signalColor,
    required this.borderColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final rect = Rect.fromLTWH(0, 0, s, s);
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(s * 0.24));

    canvas.drawRRect(rrect, Paint()..color = chassisColor);
    canvas.drawRRect(
      rrect.deflate(s * 0.02),
      Paint()
        ..color = ringColor.withValues(alpha: 0.14)
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.0, s * 0.03),
    );

    final cx = s * 0.5;
    final cy = s * 0.5;
    final dialRadius = s * 0.285;

    // Outer rotary bezel arc opening rightwards toward key detent
    final ringPaint = Paint()
      ..color = ringColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.8, s * 0.105)
      ..strokeCap = StrokeCap.butt;

    canvas.drawArc(
      Rect.fromCircle(center: Offset(cx, cy), radius: dialRadius),
      math.pi * 0.20,
      math.pi * 1.60,
      false,
      ringPaint,
    );

    // Key detent horizontal bar entering bezel aperture
    canvas.drawLine(
      Offset(cx - dialRadius * 0.05, cy),
      Offset(cx + dialRadius * 1.12, cy),
      Paint()
        ..color = ringColor
        ..strokeWidth = math.max(1.6, s * 0.095)
        ..strokeCap = StrokeCap.square,
    );

    // Offset Safety Orange calibration index pip (cleanly inside dial well)
    final pipCenter = Offset(cx - dialRadius * 0.32, cy - dialRadius * 0.40);
    canvas.drawCircle(
      pipCenter,
      math.max(1.6, s * 0.068),
      Paint()..color = signalColor,
    );
  }

  @override
  bool shouldRepaint(covariant _KnurloMarkPainter old) =>
      old.chassisColor != chassisColor ||
      old.ringColor != ringColor ||
      old.signalColor != signalColor;
}

/// Editorial top bar separated cleanly by an ultra-thin hairline rule.
class ModeMintAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  final String? subtitle;
  final bool showLogo;
  final List<Widget>? actions;
  final Color? accentIndicator;

  const ModeMintAppBar({
    super.key,
    required this.title,
    this.subtitle,
    this.showLogo = false,
    this.actions,
    this.accentIndicator,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    return AppBar(
      titleSpacing: 14,
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(1),
        child: Container(height: 1, color: c.border),
      ),
      title: Row(
        children: [
          if (showLogo) ...[
            const KnurloLogo(size: 32),
            const SizedBox(width: 10),
          ] else if (accentIndicator != null) ...[
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: accentIndicator, shape: BoxShape.circle),
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: showLogo
                      ? AppTheme.editorialDisplay(context, size: 20, weight: FontWeight.w700)
                      : TextStyle(
                          fontSize: 17.5,
                          fontWeight: FontWeight.w800,
                          color: c.textPrimary,
                          letterSpacing: -0.35,
                        ),
                ),
                if (subtitle != null)
                  showLogo
                      ? FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            subtitle!,
                            maxLines: 1,
                            softWrap: false,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              letterSpacing: 0.15,
                              color: c.textSecondary,
                            ),
                          ),
                        )
                      : Text(
                          subtitle!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            letterSpacing: 0.2,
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
  Size get preferredSize => const Size.fromHeight(kToolbarHeight + 1);
}

/// Physical-instrument gliding selector dock with smooth shuttle indicator,
/// crisp active icon lift, and zero redundant index numbers.
class StudioBottomDock extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final List<({String label, IconData icon, IconData activeIcon, Color activeColor})> items;

  const StudioBottomDock({
    super.key,
    required this.selectedIndex,
    required this.onSelected,
    required this.items,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final activeItem = items[selectedIndex.clamp(0, items.length - 1)];

    return Container(
      decoration: BoxDecoration(
        color: c.background,
        border: Border(top: BorderSide(color: c.border.withValues(alpha: 0.7), width: 0.8)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
          child: Container(
            height: 62,
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: c.secondaryBackground,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: isDark ? c.border : c.border.withValues(alpha: 0.9),
                width: 1,
              ),
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final count = items.length;
                final slotWidth = constraints.maxWidth / count;

                return Stack(
                  children: [
                    // Gliding active shuttle pill + calibrated top notch
                    AnimatedPositioned(
                      duration: const Duration(milliseconds: 280),
                      curve: Curves.easeOutCubic,
                      left: selectedIndex * slotWidth,
                      top: 0,
                      bottom: 0,
                      width: slotWidth,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 240),
                        curve: Curves.easeOutCubic,
                        decoration: BoxDecoration(
                          color: activeItem.activeColor.withValues(alpha: isDark ? 0.16 : 0.12),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: activeItem.activeColor.withValues(alpha: isDark ? 0.42 : 0.30),
                            width: 1,
                          ),
                        ),
                        child: Align(
                          alignment: Alignment.topCenter,
                          child: Container(
                            width: 24,
                            height: 2.5,
                            margin: const EdgeInsets.only(top: 3),
                            decoration: BoxDecoration(
                              color: activeItem.activeColor,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                      ),
                    ),
                    // Interactive destinations
                    Row(
                      children: items.asMap().entries.map((entry) {
                        final idx = entry.key;
                        final item = entry.value;
                        final selected = idx == selectedIndex;
                        final iconColor = selected ? item.activeColor : c.textSecondary;

                        return Expanded(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              onSelected(idx);
                            },
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                AnimatedSlide(
                                  duration: const Duration(milliseconds: 240),
                                  curve: Curves.easeOutCubic,
                                  offset: selected ? const Offset(0, -0.04) : Offset.zero,
                                  child: AnimatedScale(
                                    duration: const Duration(milliseconds: 240),
                                    curve: Curves.easeOutBack,
                                    scale: selected ? 1.12 : 1.0,
                                    child: Icon(
                                      selected ? item.activeIcon : item.icon,
                                      size: 20,
                                      color: iconColor,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 3),
                                AnimatedDefaultTextStyle(
                                  duration: const Duration(milliseconds: 200),
                                  curve: Curves.easeOutCubic,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                                    color: selected ? c.textPrimary : c.textSecondary,
                                    letterSpacing: selected ? 0.15 : 0.0,
                                  ),
                                  child: Text(
                                    item.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// Crisp hairline instrument sheet with zero drop shadows or glow effects.
class StudioSheet extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? borderColor;
  final Color? backgroundColor;
  final Color? leftAccent;
  final double radius;
  final VoidCallback? onTap;

  const StudioSheet({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.borderColor,
    this.backgroundColor,
    this.leftAccent,
    this.radius = AppTheme.radiusCard,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    final box = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: backgroundColor ?? c.surface,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: borderColor ?? c.border, width: 1),
      ),
      child: leftAccent != null
          ? Stack(
              children: [
                Positioned(
                  left: 0,
                  top: 2,
                  bottom: 2,
                  child: Container(
                    width: 3,
                    decoration: BoxDecoration(
                      color: leftAccent,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 14),
                  child: child,
                ),
              ],
            )
          : child,
    );

    if (onTap == null) return box;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(radius),
        onTap: onTap,
        child: box,
      ),
    );
  }
}

/// Compatibility container bridging legacy DashboardCard callers into StudioSheet.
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
    return StudioSheet(
      padding: padding,
      borderColor: borderColor,
      backgroundColor: backgroundColor,
      onTap: onTap,
      child: child,
    );
  }
}

/// Machined physical keycap action button with tactile press depression animation.
class QuickActionButton extends StatefulWidget {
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
  State<QuickActionButton> createState() => _QuickActionButtonState();
}

class _QuickActionButtonState extends State<QuickActionButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    final accent = widget.accentColor ?? c.signal;

    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapCancel: () => setState(() => _pressed = false),
      onTapUp: (_) => setState(() => _pressed = false),
      onTap: () {
        HapticFeedback.lightImpact();
        widget.onTap();
      },
      onLongPress: widget.onLongPress,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 90),
        curve: Curves.easeOut,
        transform: Matrix4.translationValues(0, _pressed ? 1.5 : 0, 0),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        decoration: BoxDecoration(
          color: widget.isActive ? accent : c.surface,
          borderRadius: BorderRadius.circular(AppTheme.radiusKey),
          border: Border.all(
            color: widget.isActive ? accent : (_pressed ? c.textPrimary : c.border),
            width: 1,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Icon(
                  widget.icon,
                  color: widget.isActive ? Colors.white : c.textPrimary,
                  size: 19,
                ),
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: widget.isActive ? Colors.white : accent.withValues(alpha: 0.7),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                widget.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: widget.isActive ? Colors.white : c.textPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Editorial index header (`01 · TITLE`) with crisp hairline baseline rule.
class StudioSectionLabel extends StatelessWidget {
  final String? index;
  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Color? accentColor;

  const StudioSectionLabel({
    super.key,
    this.index,
    required this.title,
    this.actionLabel,
    this.onAction,
    this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    final accent = accentColor ?? c.signal;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (index != null) ...[
              Text(
                index!,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: accent,
                ),
              ),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: Text(
                title.toUpperCase(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.15,
                  color: c.textSecondary,
                ),
              ),
            ),
            if (actionLabel != null && onAction != null)
              InkWell(
                borderRadius: BorderRadius.circular(4),
                onTap: onAction,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  child: Text(
                    actionLabel!,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: accent,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Container(height: 1, color: c.border),
      ],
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
    return StudioSectionLabel(
      title: title,
      actionLabel: actionLabel,
      onAction: onAction,
    );
  }
}

/// Compact hairline ledger item used across directory lists instead of heavy cards.
class StudioLedgerRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final String? statusText;
  final Color? statusColor;
  final bool showChevron;
  final Widget? trailing;
  final VoidCallback? onTap;

  const StudioLedgerRow({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.statusText,
    this.statusColor,
    this.showChevron = true,
    this.trailing,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    final accent = statusColor ?? c.signal;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 2),
        child: Row(
          children: [
            Icon(icon, size: 19, color: accent),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: c.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11.5, color: c.textSecondary, height: 1.3),
                  ),
                ],
              ),
            ),
            if (statusText != null) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: accent.withValues(alpha: 0.32)),
                ),
                child: Text(
                  statusText!,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: accent,
                  ),
                ),
              ),
            ],
            if (trailing != null) ...[
              const SizedBox(width: 8),
              trailing!,
            ] else if (showChevron && onTap != null) ...[
              const SizedBox(width: 6),
              Icon(Icons.arrow_forward_ios_rounded, size: 13, color: c.textMuted),
            ],
          ],
        ),
      ),
    );
  }
}

/// Crisp slotted calibration progress bar with vertical tick dividers.
class StudioMeterBar extends StatelessWidget {
  final double progress;
  final Color color;
  final double height;

  const StudioMeterBar({
    super.key,
    required this.progress,
    required this.color,
    this.height = 8,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    final pct = progress.clamp(0.0, 1.0);
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: c.surfaceElevated,
        borderRadius: BorderRadius.circular(3),
        border: Border.all(color: c.border, width: 0.8),
      ),
      clipBehavior: Clip.hardEdge,
      child: LayoutBuilder(
        builder: (_, constraints) {
          final w = constraints.maxWidth * pct;
          return Stack(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                width: w,
                height: height,
                color: color,
              ),
              Row(
                children: [
                  const Spacer(),
                  Container(width: 1, height: height, color: c.background.withValues(alpha: 0.55)),
                  const Spacer(),
                  Container(width: 1, height: height, color: c.background.withValues(alpha: 0.55)),
                  const Spacer(),
                  Container(width: 1, height: height, color: c.background.withValues(alpha: 0.55)),
                  const Spacer(),
                ],
              ),
            ],
          );
        },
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
    final color = activeColor ?? c.sage;

    return StudioSheet(
      onTap: onTap,
      leftAccent: isActive ? color : c.border,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: isActive ? color.withValues(alpha: 0.12) : c.surfaceElevated,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Icon(icon, color: isActive ? color : c.textSecondary, size: 19),
          ),
          const SizedBox(width: 12),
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
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: c.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: isActive ? color : c.surfaceElevated,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        statusText,
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                          color: isActive ? Colors.white : c.textSecondary,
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
    final statusColor = isGranted ? c.sage : c.ochre;

    return StudioSheet(
      leftAccent: statusColor,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                isGranted ? Icons.check_circle_outline_rounded : Icons.radio_button_unchecked_rounded,
                color: statusColor,
                size: 19,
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
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: c.cobalt),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (isGranted)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: c.sage.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    'Granted',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: c.sage,
                    ),
                  ),
                )
              else
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: c.textPrimary,
                    foregroundColor: c.surface,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                  ),
                  onPressed: onAction,
                  child: const Text('Open Settings', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(reason, style: TextStyle(fontSize: 12, color: c.textSecondary, height: 1.35)),
          if (!isGranted && manualTip != null) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: c.surfaceElevated,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: c.border),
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
    final color = accentColor ?? c.signal;

    return StudioSheet(
      onTap: onTap,
      padding: const EdgeInsets.all(13),
      borderColor: isActive ? color : c.border,
      backgroundColor: isActive ? color.withValues(alpha: 0.08) : c.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Icon(icon, color: isActive ? color : c.textSecondary, size: 19),
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: isActive ? color : c.border,
                  shape: BoxShape.circle,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: isActive ? color : c.textPrimary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11, color: c.textSecondary, height: 1.25),
          ),
        ],
      ),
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
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(AppTheme.radiusControl),
        border: Border.all(color: c.border),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 24, color: c.textMuted),
          const SizedBox(height: 8),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: c.textPrimary),
          ),
          const SizedBox(height: 4),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: c.textSecondary, height: 1.35),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: onAction,
              style: OutlinedButton.styleFrom(
                foregroundColor: c.textPrimary,
                side: BorderSide(color: c.border),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
              ),
              child: Text(actionLabel!, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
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
    final accent = iconColor ?? c.signal;
    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 2),
        child: Row(
          children: [
            Icon(icon, size: 19, color: accent),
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
                      style: TextStyle(fontSize: 11.5, color: c.textSecondary, height: 1.3),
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
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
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
    final accent = isDestructive ? c.crimson : c.signal;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 14, 22, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 3.5,
                decoration: BoxDecoration(color: c.border, borderRadius: BorderRadius.circular(4)),
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Icon(icon, color: accent, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    style: AppTheme.editorialDisplay(context, size: 20),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Container(height: 1, color: c.border),
            const SizedBox(height: 12),
            Text(
              body,
              style: TextStyle(fontSize: 13.5, color: c.textSecondary, height: 1.48),
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: c.border),
                      foregroundColor: c.textSecondary,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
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
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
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

/// Precision analog chronometer tick dial (replaces neon GradientRingProgress glow orb).
/// Zero radial glow shadows or multi-color rainbow sweeps — crisp calibrated instrument ticks.
class StudioTickDial extends StatelessWidget {
  final double size;
  final double progress;
  final Widget child;
  final Color? activeColor;
  final Color? pointerColor;
  final bool openArc;

  const StudioTickDial({
    super.key,
    required this.size,
    required this.progress,
    required this.child,
    this.activeColor,
    this.pointerColor,
    this.openArc = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: Size(size, size),
            painter: _StudioTickDialPainter(
              progress: progress.clamp(0.0, 1.0),
              activeColor: activeColor ?? c.sage,
              inactiveColor: c.border,
              pointerColor: pointerColor ?? c.signal,
              openArc: openArc,
            ),
          ),
          child,
        ],
      ),
    );
  }
}

class _StudioTickDialPainter extends CustomPainter {
  final double progress;
  final Color activeColor;
  final Color inactiveColor;
  final Color pointerColor;
  final bool openArc;

  const _StudioTickDialPainter({
    required this.progress,
    required this.activeColor,
    required this.inactiveColor,
    required this.pointerColor,
    required this.openArc,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final outerR = size.width / 2 - 4;
    const totalTicks = 48;

    final startAngle = openArc ? (math.pi * 0.78) : (-math.pi / 2);
    final totalSweep = openArc ? (math.pi * 1.44) : (math.pi * 2);

    // Subtle hairline outer reference circle
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: outerR - 14),
      startAngle,
      totalSweep,
      false,
      Paint()
        ..color = inactiveColor.withValues(alpha: 0.75)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );

    final activeCount = (progress * totalTicks).round();
    for (int i = 0; i <= totalTicks; i++) {
      final frac = i / totalTicks;
      final angle = startAngle + totalSweep * frac;
      final isMajor = i % 4 == 0;
      final tickLen = isMajor ? 11.0 : 5.5;
      final isLit = progress > 0.001 && i <= activeCount;

      final p1 = Offset(
        center.dx + (outerR - tickLen) * math.cos(angle),
        center.dy + (outerR - tickLen) * math.sin(angle),
      );
      final p2 = Offset(
        center.dx + outerR * math.cos(angle),
        center.dy + outerR * math.sin(angle),
      );

      canvas.drawLine(
        p1,
        p2,
        Paint()
          ..color = isLit ? activeColor : inactiveColor
          ..strokeWidth = isMajor ? 2.0 : 1.2
          ..strokeCap = StrokeCap.butt,
      );
    }

    if (progress > 0.001) {
      final tipAngle = startAngle + totalSweep * progress;
      final markerPt = Offset(
        center.dx + (outerR - 14) * math.cos(tipAngle),
        center.dy + (outerR - 14) * math.sin(tipAngle),
      );
      canvas.drawCircle(markerPt, 4.2, Paint()..color = pointerColor);
    }
  }

  @override
  bool shouldRepaint(covariant _StudioTickDialPainter old) =>
      old.progress != progress ||
      old.activeColor != activeColor ||
      old.inactiveColor != inactiveColor ||
      old.openArc != openArc;
}

/// Compatibility wrapper mapping GradientRingProgress -> clean StudioTickDial.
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
    return StudioTickDial(
      size: size,
      progress: progress,
      activeColor: (colors != null && colors!.isNotEmpty) ? colors!.first : c.sage,
      pointerColor: c.signal,
      openArc: openArc,
      child: child,
    );
  }
}

/// Tactile primary CTA bar — flat solid ink/signal actuation without neon drop-glows.
class GradientPillButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final List<Color>? colors;
  final Color? backgroundColor;
  final Color? foregroundColor;

  const GradientPillButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.colors,
    this.backgroundColor,
    this.foregroundColor,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    final fill = backgroundColor ??
        ((colors != null && colors!.isNotEmpty) ? colors!.first : c.signal);
    final fg = foregroundColor ?? Colors.white;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppTheme.radiusControl),
        onTap: onPressed,
        child: Ink(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(AppTheme.radiusControl),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, color: fg, size: 18),
                const SizedBox(width: 8),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: fg,
                  letterSpacing: 0.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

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
    return StudioSheet(
      onTap: onTap,
      padding: const EdgeInsets.all(12),
      borderColor: isHighlighted ? accentColor : c.border,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: isHighlighted ? accentColor : c.textSecondary, size: 20),
          const SizedBox(height: 8),
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: c.textPrimary),
          ),
          const SizedBox(height: 2),
          Text(
            status,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: isHighlighted ? accentColor : c.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
