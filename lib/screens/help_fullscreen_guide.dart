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
      appBar: const ModeMintAppBar(
        title: 'Fullscreen & Gaming Guide',
        subtitle: 'Zero-distraction overlay safeguards',
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        children: [
          _buildHeroBanner(c),
          const SizedBox(height: 18),
          _buildTipCard(
            c: c,
            icon: Icons.screen_rotation_rounded,
            iconColor: c.mint,
            title: '1. Landscape Shield (Auto-Hide)',
            description:
                'When you rotate your device to watch videos or play games in landscape mode, the floating pill automatically hides and returns in portrait.',
          ),
          const SizedBox(height: 12),
          _buildTipCard(
            c: c,
            icon: Icons.border_right_rounded,
            iconColor: c.teal,
            title: '2. Smart Edge Docking (Idle Notch)',
            description:
                'In portrait mode, after 3.5 seconds of inactivity, the pill tucks discreetly against the bezel or nav bar with low opacity.',
          ),
          const SizedBox(height: 12),
          _buildTipCard(
            c: c,
            icon: Icons.notifications_active_rounded,
            iconColor: c.danger,
            title: '3. Fullscreen Notification Controls',
            description:
                'Pull down the notification shade anytime during fullscreen games to adjust volume, lock screen, or trigger Pay Safe.',
          ),
          const SizedBox(height: 12),
          _buildTipCard(
            c: c,
            icon: Icons.dashboard_customize_rounded,
            iconColor: c.warning,
            title: '4. Quick Settings Tiles & Widget',
            description:
                'Add ${AppBranding.appName} Lock Screen, Power Menu, and Volume Panel Quick Settings tiles or the home-screen widget for 1-tap access.',
          ),
          const SizedBox(height: 12),
          _buildTipCard(
            c: c,
            icon: Icons.snooze_rounded,
            iconColor: c.textSecondary,
            title: '5. Quick Snooze for 30 Minutes',
            description:
                'Tap the floating pill and select "Hide 30m" to temporarily suspend the overlay during movies or matches.',
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _buildHeroBanner(ModeMintColors c) {
    return DashboardCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: c.mint.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(Icons.sports_esports_rounded, color: c.mint, size: 24),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Zero-Distraction Design',
                        style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700, color: c.textPrimary)),
                    const SizedBox(height: 2),
                    Text('Engineered to stay out of your way',
                        style: TextStyle(fontSize: 12.5, color: c.textSecondary)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            '${AppBranding.appName} uses multi-stage auto-docking, Payment Shield, and landscape detection so floating controls never obstruct games, videos, or UPI apps.',
            style: TextStyle(fontSize: 13, height: 1.45, color: c.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _buildTipCard({
    required ModeMintColors c,
    required IconData icon,
    required Color iconColor,
    required String title,
    required String description,
  }) {
    return DashboardCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: iconColor, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: c.textPrimary)),
                const SizedBox(height: 5),
                Text(description, style: TextStyle(fontSize: 12.5, height: 1.4, color: c.textSecondary)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
