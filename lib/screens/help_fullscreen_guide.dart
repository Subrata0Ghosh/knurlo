import 'package:flutter/material.dart';
import '../config/app_branding.dart';
import '../theme/app_theme.dart';
import '../widgets/modemint_components.dart';

class HelpFullscreenGuide extends StatelessWidget {
  const HelpFullscreenGuide({super.key});

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    return Scaffold(
      appBar: ModeMintAppBar(
        title: 'Field Guide',
        subtitle: 'Gesture nav, overlays & privacy',
        accentIndicator: c.cobalt,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
        children: [
          StudioSheet(
            leftAccent: c.signal,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('FIELD NOTES · 01',
                    style: AppTheme.studioLabel(context, size: 10, color: c.signal)),
                const SizedBox(height: 4),
                Text(
                  '${AppBranding.appName} Works Beside Gesture Nav',
                  style: AppTheme.editorialDisplay(context, size: 20),
                ),
                const SizedBox(height: 6),
                Text(
                  'No root, no system nav replacement, and zero conflict with bottom-swipe or edge-back Android gestures.',
                  style: TextStyle(fontSize: 13, color: c.textSecondary, height: 1.45),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          StudioSectionLabel(index: '01', title: 'Instrument Reference', accentColor: c.ink),
          const SizedBox(height: 8),
          _guideCard(
            context,
            index: '01',
            color: c.signal,
            icon: Icons.touch_app_outlined,
            title: 'One-Tap Floating Hardware Bar',
            desc: 'Anchor the compact capsule along either screen edge or beside the bottom navigation pill. Trigger Power Menu, Lock Screen, Screenshot, and Volume without wearing out physical switches.',
          ),
          const SizedBox(height: 10),
          _guideCard(
            context,
            index: '02',
            color: c.cobalt,
            icon: Icons.verified_user_outlined,
            title: 'Payment Shield for UPI & Banking',
            desc: 'Whenever PhonePe, Google Pay, Paytm, BHIM, or banking apps open in the foreground, overlays automatically hide and accessibility listeners yield so payment confirmation stays unblocked.',
          ),
          const SizedBox(height: 10),
          _guideCard(
            context,
            index: '03',
            color: c.plum,
            icon: Icons.play_disabled_outlined,
            title: 'Selective Short-Video & Site Guard',
            desc: 'Filter YouTube Shorts, Instagram Reels, or specific web domains without disabling the rest of YouTube or mobile web research.',
          ),
          const SizedBox(height: 10),
          _guideCard(
            context,
            index: '04',
            color: c.sage,
            icon: Icons.lock_clock_outlined,
            title: 'Strict Focus Lock & Auto-Unlock',
            desc: 'When Strict Lock is armed, rule disabling and app uninstall stay locked only until your selected countdown finishes — then everything unlocks automatically.',
          ),
          const SizedBox(height: 10),
          _guideCard(
            context,
            index: '05',
            color: c.ochre,
            icon: Icons.shield_outlined,
            title: 'Local Processing & Backups',
            desc: 'All usage stats, schedules, and configuration backups stay locally on your device. No analytics SDKs, no cloud uploads.',
          ),
        ],
      ),
    );
  }

  Widget _guideCard(
    BuildContext context, {
    required String index,
    required Color color,
    required IconData icon,
    required String title,
    required String desc,
  }) {
    final c = AppTheme.of(context);
    return StudioSheet(
      padding: const EdgeInsets.all(15),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            children: [
              Text(index, style: AppTheme.monoReadout(context, size: 11, color: color)),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: color.withValues(alpha: 0.35)),
                ),
                child: Icon(icon, color: color, size: 19),
              ),
            ],
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: c.ink)),
                const SizedBox(height: 4),
                Text(desc, style: TextStyle(fontSize: 12.5, color: c.textSecondary, height: 1.4)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
