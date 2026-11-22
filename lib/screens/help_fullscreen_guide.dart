import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class HelpFullscreenGuide extends StatelessWidget {
  const HelpFullscreenGuide({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Fullscreen & Gaming Guide'),
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        children: [
          _buildHeroBanner(),
          const SizedBox(height: 20),
          _buildTipCard(
            icon: Icons.screen_rotation_rounded,
            iconColor: AppTheme.primaryVolume,
            title: '1. Landscape Shield (Auto-Hide)',
            description:
                'When you rotate your device to watch YouTube, Netflix, or play games in landscape mode, the floating button automatically vanishes completely. It returns automatically when you rotate back to portrait.',
          ),
          const SizedBox(height: 14),
          _buildTipCard(
            icon: Icons.border_right_rounded,
            iconColor: AppTheme.accentSuccess,
            title: '2. Smart Edge Docking (Idle Notch)',
            description:
                'In portrait mode, after 3.5 seconds of inactivity, the pill shrinks to a tiny sliver docked against the bezel with ultra-low opacity (20%). It takes zero usable space and prevents accidental touches.',
          ),
          const SizedBox(height: 14),
          _buildTipCard(
            icon: Icons.notifications_active_rounded,
            iconColor: AppTheme.primaryPower,
            title: '3. Fullscreen Notification Controls',
            description:
                'Fullscreen games and video players naturally hide notifications. When you need to change volume or lock screen while watching video, swipe down the notification bar for 1 second, tap the button, and release!',
          ),
          const SizedBox(height: 14),
          _buildTipCard(
            icon: Icons.dashboard_customize_rounded,
            iconColor: AppTheme.accentWarning,
            title: '4. Quick Settings Tiles',
            description:
                'You can add native "Lock Screen", "Power Menu", and "Volume Panel" tiles directly into your Android notification drawer for 1-tap hardware button replacements anytime.',
          ),
          const SizedBox(height: 14),
          _buildTipCard(
            icon: Icons.snooze_rounded,
            iconColor: AppTheme.textSecondary,
            title: '5. Quick Snooze for 30 Minutes',
            description:
                'Before watching a 2-hour movie or entering a tournament match, tap the floating pill and press "Hide 30 min". It temporarily suspends the overlay so you have complete peace of mind.',
          ),
          const SizedBox(height: 30),
        ],
      ),
    );
  }

  Widget _buildHeroBanner() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.primaryVolumeGlow,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.sports_esports_rounded,
                  color: AppTheme.primaryVolume,
                  size: 26,
                ),
              ),
              const SizedBox(width: 14),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Zero-Distraction Design',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Engineered to stay out of your way',
                      style: TextStyle(
                        fontSize: 13,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Text(
            'Traditional floating buttons ruin gaming controls and cover video subtitles. Button Assistant uses multi-stage auto-docking and landscape detection so you never suffer accidental touches.',
            style: TextStyle(
              fontSize: 13.5,
              height: 1.45,
              color: AppTheme.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTipCard({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String description,
  }) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: iconColor, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  description,
                  style: const TextStyle(
                    fontSize: 13,
                    height: 1.4,
                    color: AppTheme.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
