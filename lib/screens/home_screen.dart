import 'dart:async';
import 'package:flutter/material.dart';
import '../models/app_settings.dart';
import '../services/native_bridge.dart';
import '../theme/app_theme.dart';
import '../widgets/app_picker_sheet.dart';
import 'blocker_screen.dart';
import 'focus_timer_screen.dart';
import 'help_fullscreen_guide.dart';
import 'power_tools_screen.dart';
import 'wallpaper_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  final AppSettings _settings = AppSettings();

  int _selectedTabIndex = 0;
  final Set<int> _visitedTabs = {0};
  bool _isLoading = true;

  Map<String, bool> _permissions = {
    'accessibility': false,
    'overlay': false,
    'notification': false,
    'usageStats': false,
    'batteryOptimization': false,
    'dndAccess': false,
    'serviceRunning': false,
    'paymentPaused': false,
  };

  // Payment Shield state
  bool _payAutoHideOverlay = true;
  bool _payAutoPauseA11y = false;
  List<String> _payCustomPackages = [];
  bool _payManualPaused = false;
  int _payPausedSec = 0;

  // Volume state
  int _currentVolume = 7;
  int _maxVolume = 15;
  bool _isMuted = false;

  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initializeData();
    _refreshTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (mounted) _refreshAllData();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _refreshTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _settings.load().then((_) => _refreshAllData());
    }
  }

  Future<void> _initializeData() async {
    try {
      await _settings.load();
      await _refreshAllData();
    } catch (_) {
      // Ensure UI still opens even if a platform query fails
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _refreshAllData() async {
    final perms = await NativeBridge.checkPermissions();
    final vol = await NativeBridge.getVolumeInfo();
    final pay = await NativeBridge.getPaymentShieldConfig();

    if (mounted) {
      setState(() {
        _permissions = perms;
        _settings.overlayEnabled = perms['serviceRunning'] ?? false;
        _currentVolume = vol['current'] as int? ?? _currentVolume;
        _maxVolume = vol['max'] as int? ?? _maxVolume;
        _isMuted = vol['isMuted'] as bool? ?? _isMuted;
        _payAutoHideOverlay = (pay['autoHideOverlay'] as bool?) ?? true;
        _payAutoPauseA11y = (pay['autoPauseAccessibility'] as bool?) ?? false;
        _payCustomPackages = List<String>.from((pay['customPackages'] as List?) ?? []);
        _payManualPaused = (pay['isManualPaused'] as bool?) ?? false;
        _payPausedSec = (pay['pausedRemainingSeconds'] as int?) ?? 0;
      });
    }
  }

  Future<void> _toggleService(bool value) async {
    if (value && !(_permissions['overlay'] ?? false)) {
      _showPermissionPrompt(
        title: 'Overlay Permission Needed',
        message: 'Android requires "Display over other apps" permission to show the floating virtual buttons.',
        onGrant: NativeBridge.openOverlaySettings,
      );
      return;
    }
    if (value && !(_permissions['accessibility'] ?? false)) {
      _showPermissionPrompt(
        title: 'Accessibility Service Needed',
        message:
            'Required for Lock Screen, Power Menu, Screenshot, Payment Shield, App Blocker, and Shorts limits. Zero personal data is collected.',
        onGrant: NativeBridge.openAccessibilitySettings,
      );
      return;
    }

    setState(() => _settings.overlayEnabled = value);
    await NativeBridge.setOverlayServiceEnabled(value);
    await _settings.saveAndSync();
    await _refreshAllData();
  }

  void _showPermissionPrompt({
    required String title,
    required String message,
    required VoidCallback onGrant,
  }) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surface,
        title: Text(title),
        content: Text(message, style: const TextStyle(color: AppTheme.textSecondary, height: 1.4)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Later')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.primaryVolume, foregroundColor: Colors.black),
            onPressed: () {
              Navigator.pop(ctx);
              onGrant();
            },
            child: const Text('Open Settings'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator(color: AppTheme.primaryVolume)),
      );
    }

    return Scaffold(
      body: IndexedStack(
        index: _selectedTabIndex,
        children: [
          _buildAssistantTab(),
          _visitedTabs.contains(1) ? const BlockerScreen() : const SizedBox.shrink(),
          _visitedTabs.contains(2) ? const WallpaperScreen() : const SizedBox.shrink(),
          _visitedTabs.contains(3) ? const FocusTimerScreen() : const SizedBox.shrink(),
          _visitedTabs.contains(4) ? const PowerToolsScreen() : const SizedBox.shrink(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedTabIndex,
        onDestinationSelected: (idx) => setState(() {
          _selectedTabIndex = idx;
          _visitedTabs.add(idx);
        }),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.touch_app_outlined),
            selectedIcon: Icon(Icons.touch_app_rounded, color: AppTheme.primaryVolume),
            label: 'Assistant',
          ),
          NavigationDestination(
            icon: Icon(Icons.shield_outlined),
            selectedIcon: Icon(Icons.shield_rounded, color: AppTheme.primaryPower),
            label: 'Blocker',
          ),
          NavigationDestination(
            icon: Icon(Icons.wallpaper_outlined),
            selectedIcon: Icon(Icons.wallpaper_rounded, color: AppTheme.primaryVolume),
            label: 'Wallpaper',
          ),
          NavigationDestination(
            icon: Icon(Icons.spa_outlined),
            selectedIcon: Icon(Icons.spa_rounded, color: AppTheme.accentSuccess),
            label: 'Focus',
          ),
          NavigationDestination(
            icon: Icon(Icons.tune_outlined),
            selectedIcon: Icon(Icons.tune_rounded, color: AppTheme.accentWarning),
            label: 'Tools',
          ),
        ],
      ),
    );
  }

  Widget _buildAssistantTab() {
    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.touch_app_rounded, color: AppTheme.primaryVolume, size: 22),
            SizedBox(width: 10),
            Text('Button Assistant'),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Fullscreen & Gaming Guide',
            icon: const Icon(Icons.help_outline_rounded, color: AppTheme.textSecondary),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const HelpFullscreenGuide()),
              );
            },
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refreshAllData,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            _buildMasterCard(),
            const SizedBox(height: 14),
            _buildPaymentShieldCard(),
            const SizedBox(height: 14),
            _buildPositionCard(),
            const SizedBox(height: 14),
            _buildVirtualControlsCard(),
            const SizedBox(height: 14),
            _buildPermissionsCard(),
            const SizedBox(height: 14),
            _buildBehaviorCard(),
          ],
        ),
      ),
    );
  }

  Widget _buildMasterCard() {
    final isRunning = _permissions['serviceRunning'] ?? false;
    final posLabel = _positionLabel(_settings.pillPosition);

    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: () => _toggleService(!_settings.overlayEnabled),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: isRunning
                ? [AppTheme.primaryVolume.withValues(alpha: 0.16), AppTheme.surface]
                : [AppTheme.surface, AppTheme.surface],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isRunning ? AppTheme.primaryVolume.withValues(alpha: 0.5) : AppTheme.border,
            width: 1.2,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: isRunning ? AppTheme.primaryVolumeGlow : AppTheme.surfaceElevated,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(
                isRunning ? Icons.radio_button_checked_rounded : Icons.power_settings_new_rounded,
                color: isRunning ? AppTheme.primaryVolume : AppTheme.textSecondary,
                size: 24,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Text(
                        'Floating Pill',
                        style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700, color: AppTheme.textPrimary),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: _payManualPaused
                              ? AppTheme.accentWarning.withValues(alpha: 0.2)
                              : isRunning
                                  ? AppTheme.accentSuccess.withValues(alpha: 0.18)
                                  : AppTheme.surfaceElevated,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          _payManualPaused ? 'PAY PAUSED' : (isRunning ? 'ACTIVE' : 'OFF'),
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: _payManualPaused
                                ? AppTheme.accentWarning
                                : isRunning
                                    ? AppTheme.accentSuccess
                                    : AppTheme.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    isRunning ? 'Docked at $posLabel' : 'Tap to activate virtual power & volume keys',
                    style: const TextStyle(fontSize: 12.5, color: AppTheme.textSecondary),
                  ),
                ],
              ),
            ),
            Switch(value: _settings.overlayEnabled, onChanged: _toggleService),
          ],
        ),
      ),
    );
  }

  // --- Payment & Security Shield (PhonePe / Paytm / UPI Fix) ---
  Widget _buildPaymentShieldCard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: AppTheme.cardDecoration(
        borderColor: _payAutoHideOverlay
            ? AppTheme.accentSuccess.withValues(alpha: 0.4)
            : AppTheme.border,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppTheme.accentSuccess.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: const Icon(Icons.verified_user_rounded, color: AppTheme.accentSuccess, size: 20),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'PhonePe & Paytm Payment Shield',
                      style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: AppTheme.textPrimary),
                    ),
                    Text(
                      'Prevents UPI & banking security overlay blocks',
                      style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text(
              'Auto-Hide Overlays on Payment Apps',
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
            ),
            subtitle: const Text(
              'Detaches floating pill & Extra Dim automatically when PhonePe, Paytm, GPay, BHIM, or bank apps open.',
              style: TextStyle(fontSize: 11.5, color: AppTheme.textSecondary),
            ),
            value: _payAutoHideOverlay,
            onChanged: (v) async {
              setState(() => _payAutoHideOverlay = v);
              await NativeBridge.savePaymentShieldConfig(
                autoHideOverlay: _payAutoHideOverlay,
                autoPauseAccessibility: _payAutoPauseA11y,
                customPackages: _payCustomPackages,
              );
            },
          ),
          const Divider(color: AppTheme.border, height: 12),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text(
              'Auto-Pause Accessibility on Payment Apps',
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
            ),
            subtitle: const Text(
              'Enable if PhonePe/Paytm still flags Accessibility Service. Pauses safely & sends a 1-tap restore notification.',
              style: TextStyle(fontSize: 11.5, color: AppTheme.textSecondary),
            ),
            value: _payAutoPauseA11y,
            onChanged: (v) async {
              setState(() => _payAutoPauseA11y = v);
              await NativeBridge.savePaymentShieldConfig(
                autoHideOverlay: _payAutoHideOverlay,
                autoPauseAccessibility: _payAutoPauseA11y,
                customPackages: _payCustomPackages,
              );
            },
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _payManualPaused ? AppTheme.accentSuccess : AppTheme.primaryVolume,
                    side: BorderSide(
                      color: (_payManualPaused ? AppTheme.accentSuccess : AppTheme.primaryVolume)
                          .withValues(alpha: 0.45),
                    ),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                  icon: Icon(_payManualPaused ? Icons.play_arrow_rounded : Icons.pause_rounded, size: 18),
                  label: Text(
                    _payManualPaused ? 'Resume (${(_payPausedSec / 60).ceil()}m)' : 'Pay Safe (5m)',
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                  onPressed: () async {
                    if (_payManualPaused) {
                      await NativeBridge.resumeFromPayment();
                    } else {
                      await NativeBridge.pauseForPayment(minutes: 5);
                    }
                    await _refreshAllData();
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTheme.textPrimary,
                    side: const BorderSide(color: AppTheme.border),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                  icon: const Icon(Icons.add_moderator_outlined, size: 17),
                  label: Text(
                    'Bank Apps (${_payCustomPackages.length})',
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                  onPressed: _pickPaymentApps,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _pickPaymentApps() async {
    final res = await AppPickerSheet.show(
      context,
      title: 'Protected Payment & Bank Apps',
      subtitle: 'PhonePe, Paytm, GPay & major banks are already protected',
      initialSelected: _payCustomPackages.toSet(),
      defaultFilter: 'payment',
    );
    if (res != null) {
      setState(() => _payCustomPackages = res.toList());
      await NativeBridge.savePaymentShieldConfig(
        autoHideOverlay: _payAutoHideOverlay,
        autoPauseAccessibility: _payAutoPauseA11y,
        customPackages: _payCustomPackages,
      );
    }
  }

  // --- Pill Position (Left / Right / Mobile Nav Bar) ---
  Widget _buildPositionCard() {
    final positions = [
      ('left_edge', 'Left Edge', Icons.align_horizontal_left_rounded),
      ('right_edge', 'Right Edge', Icons.align_horizontal_right_rounded),
      ('nav_left', 'Nav Left', Icons.south_west_rounded),
      ('nav_center', 'Nav Center', Icons.south_rounded),
      ('nav_right', 'Nav Right', Icons.south_east_rounded),
    ];

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: AppTheme.cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.open_with_rounded, color: AppTheme.primaryVolume, size: 20),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Position & Nav Bar Placement',
                  style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: AppTheme.textPrimary),
                ),
              ),
              _buildMiniPhonePreview(_settings.pillPosition),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: positions.map((item) {
              final id = item.$1;
              final label = item.$2;
              final icon = item.$3;
              final selected = _settings.pillPosition == id;
              return GestureDetector(
                onTap: () async {
                  setState(() => _settings.pillPosition = id);
                  await _settings.saveAndSync();
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                  decoration: BoxDecoration(
                    color: selected ? AppTheme.primaryVolume.withValues(alpha: 0.18) : AppTheme.surfaceElevated,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: selected ? AppTheme.primaryVolume : AppTheme.border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(icon, size: 15, color: selected ? AppTheme.primaryVolume : AppTheme.textSecondary),
                      const SizedBox(width: 6),
                      Text(
                        label,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                          color: selected ? AppTheme.primaryVolume : AppTheme.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 14),
          if (_settings.isNavBarMode) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Nav Bar Bottom Offset', style: TextStyle(fontSize: 12.5, color: AppTheme.textSecondary)),
                Text('${_settings.navBottomMarginDp} dp',
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppTheme.primaryVolume)),
              ],
            ),
            Slider(
              value: _settings.navBottomMarginDp.toDouble().clamp(0, 64),
              min: 0,
              max: 64,
              divisions: 16,
              onChanged: (v) => setState(() => _settings.navBottomMarginDp = v.toInt()),
              onChangeEnd: (_) => _settings.saveAndSync(),
            ),
          ] else ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Vertical Edge Height', style: TextStyle(fontSize: 12.5, color: AppTheme.textSecondary)),
                Text('${(_settings.edgeYPercent * 100).toInt()}%',
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppTheme.primaryVolume)),
              ],
            ),
            Slider(
              value: _settings.edgeYPercent.clamp(0.08, 0.85),
              min: 0.08,
              max: 0.85,
              divisions: 15,
              onChanged: (v) => setState(() => _settings.edgeYPercent = v),
              onChangeEnd: (_) => _settings.saveAndSync(),
            ),
          ],
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Pill Size', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'small', label: Text('S', style: TextStyle(fontSize: 12))),
                  ButtonSegment(value: 'medium', label: Text('M', style: TextStyle(fontSize: 12))),
                  ButtonSegment(value: 'large', label: Text('L', style: TextStyle(fontSize: 12))),
                ],
                selected: {_settings.pillSize},
                onSelectionChanged: (s) async {
                  setState(() => _settings.pillSize = s.first);
                  await _settings.saveAndSync();
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMiniPhonePreview(String pos) {
    Alignment pillAlign = Alignment.centerRight;
    bool horizontal = false;
    switch (pos) {
      case 'left_edge':
        pillAlign = Alignment.centerLeft;
        break;
      case 'nav_left':
        pillAlign = Alignment.bottomLeft;
        horizontal = true;
        break;
      case 'nav_center':
        pillAlign = Alignment.bottomCenter;
        horizontal = true;
        break;
      case 'nav_right':
        pillAlign = Alignment.bottomRight;
        horizontal = true;
        break;
      default:
        pillAlign = Alignment.centerRight;
    }

    return Container(
      width: 28,
      height: 46,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppTheme.background,
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: AppTheme.border, width: 1.5),
      ),
      child: Align(
        alignment: pillAlign,
        child: Container(
          width: horizontal ? 11 : 4,
          height: horizontal ? 4 : 13,
          decoration: BoxDecoration(
            color: AppTheme.primaryVolume,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
      ),
    );
  }

  String _positionLabel(String pos) {
    switch (pos) {
      case 'left_edge':
        return 'Left Edge';
      case 'nav_left':
        return 'Nav Bar Left';
      case 'nav_center':
        return 'Nav Bar Center';
      case 'nav_right':
        return 'Nav Bar Right';
      default:
        return 'Right Edge';
    }
  }

  Widget _buildVirtualControlsCard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: AppTheme.cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.gamepad_rounded, color: AppTheme.primaryVolume, size: 20),
              SizedBox(width: 8),
              Text(
                'Quick Virtual Keys',
                style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: AppTheme.textPrimary),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _quickKeyTile(
                  icon: Icons.lock_outline_rounded,
                  label: 'Lock',
                  color: AppTheme.primaryVolume,
                  onTap: () async {
                    final ok = await NativeBridge.lockScreen();
                    if (!ok && mounted) _showA11ySnack();
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _quickKeyTile(
                  icon: Icons.power_settings_new_rounded,
                  label: 'Power',
                  color: AppTheme.primaryPower,
                  onTap: () async {
                    final ok = await NativeBridge.showPowerMenu();
                    if (!ok && mounted) _showA11ySnack();
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _quickKeyTile(
                  icon: Icons.screenshot_rounded,
                  label: 'Shot',
                  color: AppTheme.accentSuccess,
                  onTap: () async {
                    final ok = await NativeBridge.takeScreenshot();
                    if (!ok && mounted) _showA11ySnack();
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: AppTheme.surfaceElevated.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Icon(
                      _isMuted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                      color: _isMuted ? AppTheme.accentWarning : AppTheme.primaryVolume,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Media Volume ($_currentVolume/$_maxVolume)',
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                    const Spacer(),
                    InkWell(
                      onTap: NativeBridge.openVolumePanel,
                      child: const Text('Panel', style: TextStyle(fontSize: 12, color: AppTheme.primaryVolume)),
                    ),
                  ],
                ),
                Slider(
                  value: _currentVolume.toDouble().clamp(0, _maxVolume.toDouble()),
                  min: 0,
                  max: _maxVolume.toDouble(),
                  divisions: _maxVolume > 0 ? _maxVolume : 15,
                  onChanged: (v) {
                    setState(() => _currentVolume = v.toInt());
                    NativeBridge.setVolume(_currentVolume);
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _quickKeyTile({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Column(
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(height: 6),
            Text(label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppTheme.textPrimary)),
          ],
        ),
      ),
    );
  }

  void _showA11ySnack() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Enable Accessibility Service below first'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  Widget _buildPermissionsCard() {
    final items = [
      (
        'Accessibility Service',
        'Lock screen, Power Menu, Payment Shield & Blocker',
        _permissions['accessibility'] ?? false,
        NativeBridge.openAccessibilitySettings,
      ),
      (
        'Display Over Other Apps',
        'Shows floating virtual buttons on screen',
        _permissions['overlay'] ?? false,
        NativeBridge.openOverlaySettings,
      ),
      (
        'Notifications',
        'Quick controls & Payment resume alerts',
        _permissions['notification'] ?? false,
        NativeBridge.openNotificationSettings,
      ),
      (
        'Usage Access',
        'Tracks screen time & app usage stats',
        _permissions['usageStats'] ?? false,
        NativeBridge.openUsageSettings,
      ),
      (
        'Battery Exemption',
        'Keeps assistant alive in background',
        _permissions['batteryOptimization'] ?? false,
        NativeBridge.requestBatteryOptimization,
      ),
      (
        'Do Not Disturb Access',
        'Needed by Android to toggle Silent ringer mode',
        _permissions['dndAccess'] ?? false,
        NativeBridge.openDndSettings,
      ),
    ];

    final grantedCount = items.where((i) => i.$3).length;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: AppTheme.cardDecoration(),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: EdgeInsets.zero,
          initiallyExpanded: grantedCount < items.length,
          title: Row(
            children: [
              Icon(
                grantedCount == items.length ? Icons.check_circle_rounded : Icons.security_rounded,
                color: grantedCount == items.length ? AppTheme.accentSuccess : AppTheme.accentWarning,
                size: 20,
              ),
              const SizedBox(width: 8),
              const Text(
                'Permissions Health',
                style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: AppTheme.textPrimary),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: (grantedCount == items.length ? AppTheme.accentSuccess : AppTheme.accentWarning)
                      .withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '$grantedCount / ${items.length}',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: grantedCount == items.length ? AppTheme.accentSuccess : AppTheme.accentWarning,
                  ),
                ),
              ),
            ],
          ),
          children: items.map((item) {
            final granted = item.$3;
            return Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Row(
                children: [
                  Icon(
                    granted ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                    color: granted ? AppTheme.accentSuccess : AppTheme.accentWarning,
                    size: 19,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(item.$1,
                            style: const TextStyle(
                                fontSize: 13.5, fontWeight: FontWeight.w600, color: AppTheme.textPrimary)),
                        Text(item.$2, style: const TextStyle(fontSize: 11.5, color: AppTheme.textSecondary)),
                      ],
                    ),
                  ),
                  if (!granted)
                    TextButton(
                      onPressed: () {
                        item.$4();
                      },
                      child: const Text('Grant',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppTheme.primaryVolume)),
                    )
                  else
                    const Text('Ready',
                        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppTheme.accentSuccess)),
                ],
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildBehaviorCard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: AppTheme.cardDecoration(),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: const Row(
            children: [
              Icon(Icons.gesture_rounded, color: AppTheme.primaryVolume, size: 20),
              SizedBox(width: 8),
              Text(
                'Gestures & Safeguards',
                style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: AppTheme.textPrimary),
              ),
            ],
          ),
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Auto-Hide in Landscape', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
              subtitle: const Text('Hides pill during landscape games & videos',
                  style: TextStyle(fontSize: 11.5, color: AppTheme.textSecondary)),
              value: _settings.hideInLandscape,
              onChanged: (v) async {
                setState(() => _settings.hideInLandscape = v);
                await _settings.saveAndSync();
              },
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Smart Idle Edge Docking', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
              subtitle: const Text('Dims and tucks pill after 3.5s idle',
                  style: TextStyle(fontSize: 11.5, color: AppTheme.textSecondary)),
              value: _settings.autoDockIdle,
              onChanged: (v) async {
                setState(() => _settings.autoDockIdle = v);
                await _settings.saveAndSync();
              },
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Double-Tap Pill to Lock', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
              value: _settings.doubleTapLock,
              onChanged: (v) async {
                setState(() => _settings.doubleTapLock = v);
                await _settings.saveAndSync();
              },
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Swipe Pill for Volume', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
              subtitle: const Text('Vertical swipe on edge, horizontal on Nav Bar',
                  style: TextStyle(fontSize: 11.5, color: AppTheme.textSecondary)),
              value: _settings.swipeVolume,
              onChanged: (v) async {
                setState(() => _settings.swipeVolume = v);
                await _settings.saveAndSync();
              },
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Haptic Feedback', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
              value: _settings.hapticFeedback,
              onChanged: (v) async {
                setState(() => _settings.hapticFeedback = v);
                await _settings.saveAndSync();
              },
            ),
          ],
        ),
      ),
    );
  }
}
