import 'dart:async';
import 'package:flutter/material.dart';
import '../models/app_settings.dart';
import '../services/native_bridge.dart';
import '../theme/app_theme.dart';
import 'focus_timer_screen.dart';
import 'help_fullscreen_guide.dart';
import 'power_tools_screen.dart';
import 'screen_time_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  final AppSettings _settings = AppSettings();

  int _selectedTabIndex = 0;

  Map<String, bool> _permissions = {
    'accessibility': false,
    'overlay': false,
    'notification': false,
    'usageStats': false,
    'batteryOptimization': false,
    'serviceRunning': false,
  };

  int _currentVolume = 7;
  int _maxVolume = 15;
  bool _isMuted = false;
  bool _isTorchOn = false;
  bool _isScreenKeptAwake = false;
  int _ringerMode = 2; // 0=Silent, 1=Vibrate, 2=Normal
  Map<String, dynamic> _batteryInfo = {'level': 100, 'isCharging': false, 'temperature': 25.0};
  bool _isLoading = true;

  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initializeData();
    _startPeriodicRefresh();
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
      _refreshAllData();
    }
  }

  Future<void> _initializeData() async {
    await _settings.load();
    await _refreshAllData();
    if (mounted) {
      setState(() {
        _isLoading = false;
      });
    }
  }

  void _startPeriodicRefresh() {
    _refreshTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (mounted) {
        _refreshAllData();
      }
    });
  }

  Future<void> _refreshAllData() async {
    final perms = await NativeBridge.checkPermissions();
    final vol = await NativeBridge.getVolumeInfo();
    final ringer = await NativeBridge.getRingerMode();
    final battery = await NativeBridge.getBatteryInfo();

    if (mounted) {
      setState(() {
        _permissions = perms;
        _settings.overlayEnabled = perms['serviceRunning'] ?? false;
        _currentVolume = vol['current'] as int? ?? _currentVolume;
        _maxVolume = vol['max'] as int? ?? _maxVolume;
        _isMuted = vol['isMuted'] as bool? ?? _isMuted;
        _ringerMode = ringer;
        _batteryInfo = battery;
      });
    }
  }

  Future<void> _toggleService(bool value) async {
    if (value && !(_permissions['overlay'] ?? false)) {
      _showOverlayPermissionDialog();
      return;
    }
    if (value && !(_permissions['accessibility'] ?? false)) {
      _showAccessibilityRequiredDialog();
      return;
    }

    setState(() {
      _settings.overlayEnabled = value;
    });
    await NativeBridge.setOverlayServiceEnabled(value);
    await _settings.saveAndSync();
    await _refreshAllData();
  }

  void _showOverlayPermissionDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surface,
        title: const Text('Overlay Permission Needed'),
        content: const Text(
          'To show the floating virtual buttons on your screen, Android requires the "Display over other apps" permission.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primaryVolume),
            onPressed: () {
              Navigator.pop(ctx);
              NativeBridge.openOverlaySettings();
            },
            child: const Text('Grant Permission', style: TextStyle(color: Colors.black)),
          ),
        ],
      ),
    );
  }

  void _showAccessibilityRequiredDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surface,
        title: const Text('Accessibility Service Needed'),
        content: const Text(
          'Android requires Accessibility Service to safely perform hardware actions (Screen Lock, Power Menu, Screenshot) without requiring Root or breaking Fingerprint unlock.\n\nButton Assistant does not record or transmit any personal data.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primaryPower),
            onPressed: () {
              Navigator.pop(ctx);
              NativeBridge.openAccessibilitySettings();
            },
            child: const Text('Enable Service', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        body: Center(
          child: CircularProgressIndicator(color: AppTheme.primaryVolume),
        ),
      );
    }

    return Scaffold(
      body: IndexedStack(
        index: _selectedTabIndex,
        children: [
          _buildControlsTab(),
          const FocusTimerScreen(),
          const ScreenTimeScreen(),
          const PowerToolsScreen(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedTabIndex,
        backgroundColor: AppTheme.surface,
        indicatorColor: AppTheme.primaryVolume.withValues(alpha: 0.2),
        onDestinationSelected: (idx) {
          setState(() {
            _selectedTabIndex = idx;
          });
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.touch_app_outlined),
            selectedIcon: Icon(Icons.touch_app_rounded, color: AppTheme.primaryVolume),
            label: 'Controls',
          ),
          NavigationDestination(
            icon: Icon(Icons.timer_outlined),
            selectedIcon: Icon(Icons.timer_rounded, color: AppTheme.accentSuccess),
            label: 'Regain Focus',
          ),
          NavigationDestination(
            icon: Icon(Icons.donut_large_outlined),
            selectedIcon: Icon(Icons.donut_large_rounded, color: AppTheme.primaryVolume),
            label: 'Screen Time',
          ),
          NavigationDestination(
            icon: Icon(Icons.build_outlined),
            selectedIcon: Icon(Icons.build_rounded, color: AppTheme.accentWarning),
            label: 'Tools & Diag',
          ),
        ],
      ),
    );
  }

  Widget _buildControlsTab() {
    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.touch_app_rounded, color: AppTheme.primaryVolume),
            SizedBox(width: 10),
            Text('Button Assistant'),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Fullscreen & Gaming Guide',
            icon: const Icon(Icons.help_outline_rounded, color: AppTheme.primaryVolume),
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
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          children: [
            _buildServiceMasterCard(),
            const SizedBox(height: 18),
            _buildQuickUtilitiesToolbar(),
            const SizedBox(height: 18),
            _buildVirtualButtonsTestPad(),
            const SizedBox(height: 18),
            _buildPermissionsSection(),
            const SizedBox(height: 18),
            _buildFullscreenSafeguardsSection(),
            const SizedBox(height: 18),
            _buildCustomizationSection(),
            const SizedBox(height: 30),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickUtilitiesToolbar() {
    final batteryPct = _batteryInfo['level'] as int? ?? 100;
    final isCharging = _batteryInfo['isCharging'] as bool? ?? false;
    final batteryTemp = _batteryInfo['temperature'] as double? ?? 25.0;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Row(
                children: [
                  Icon(Icons.build_circle_rounded, color: AppTheme.primaryVolume, size: 20),
                  SizedBox(width: 8),
                  Text(
                    'Essential Android Tools',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  Icon(
                    isCharging ? Icons.battery_charging_full_rounded : Icons.battery_std_rounded,
                    color: isCharging ? AppTheme.accentSuccess : AppTheme.primaryVolume,
                    size: 18,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '$batteryPct% • ${batteryTemp.toStringAsFixed(1)}°C',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.textSecondary),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Utility buttons row: Flashlight, Caffeine (Keep Awake), Ringer Mode
          Row(
            children: [
              // Flashlight / Torch
              Expanded(
                child: _buildToolToggleCard(
                  icon: _isTorchOn ? Icons.flashlight_on_rounded : Icons.flashlight_off_rounded,
                  label: 'Flashlight',
                  isActive: _isTorchOn,
                  activeColor: const Color(0xFFFACC15), // Amber yellow
                  onTap: () async {
                    final newState = await NativeBridge.toggleTorch(!_isTorchOn);
                    setState(() {
                      _isTorchOn = newState;
                    });
                  },
                ),
              ),
              const SizedBox(width: 10),
              // Caffeine / Screen Always On
              Expanded(
                child: _buildToolToggleCard(
                  icon: _isScreenKeptAwake ? Icons.lightbulb_rounded : Icons.lightbulb_outline_rounded,
                  label: 'Keep Awake',
                  isActive: _isScreenKeptAwake,
                  activeColor: AppTheme.accentSuccess,
                  onTap: () async {
                    final next = !_isScreenKeptAwake;
                    await NativeBridge.setKeepScreenOn(next);
                    setState(() {
                      _isScreenKeptAwake = next;
                    });
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Audio Profiles: Normal, Vibrate, Silent
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: AppTheme.surfaceElevated.withValues(alpha: 0.4),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildRingerChip('Normal', Icons.notifications_active_rounded, 2),
                _buildRingerChip('Vibrate', Icons.vibration_rounded, 1),
                _buildRingerChip('Silent', Icons.notifications_off_rounded, 0),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildToolToggleCard({
    required IconData icon,
    required String label,
    required bool isActive,
    required Color activeColor,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
        decoration: BoxDecoration(
          color: isActive ? activeColor.withValues(alpha: 0.15) : AppTheme.surfaceElevated.withValues(alpha: 0.4),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isActive ? activeColor : AppTheme.border,
            width: 1.2,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: isActive ? activeColor : AppTheme.textSecondary, size: 20),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: isActive ? activeColor : AppTheme.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRingerChip(String label, IconData icon, int mode) {
    final isSelected = _ringerMode == mode;
    return GestureDetector(
      onTap: () async {
        await NativeBridge.setRingerMode(mode);
        setState(() {
          _ringerMode = mode;
        });
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? AppTheme.primaryVolume.withValues(alpha: 0.2) : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: isSelected ? Border.all(color: AppTheme.primaryVolume, width: 1.2) : null,
        ),
        child: Row(
          children: [
            Icon(
              icon,
              size: 16,
              color: isSelected ? AppTheme.primaryVolume : AppTheme.textSecondary,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                color: isSelected ? AppTheme.primaryVolume : AppTheme.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildServiceMasterCard() {
    final isRunning = _permissions['serviceRunning'] ?? false;
    final a11yReady = _permissions['accessibility'] ?? false;
    final overlayReady = _permissions['overlay'] ?? false;

    return InkWell(
      borderRadius: BorderRadius.circular(22),
      onTap: () => _toggleService(!_settings.overlayEnabled),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: AppTheme.surface,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: isRunning ? AppTheme.primaryVolume.withValues(alpha: 0.5) : AppTheme.border,
            width: 1.5,
          ),
        ),
        child: Column(
          children: [
            Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: isRunning ? AppTheme.primaryVolumeGlow : AppTheme.surfaceElevated,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    isRunning ? Icons.sensors_rounded : Icons.sensors_off_rounded,
                    color: isRunning ? AppTheme.primaryVolume : AppTheme.textSecondary,
                    size: 26,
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
                            'Floating Assistant',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: isRunning
                                  ? AppTheme.accentSuccess.withValues(alpha: 0.15)
                                  : AppTheme.surfaceElevated,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              isRunning ? 'ACTIVE' : 'OFF',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: isRunning ? AppTheme.accentSuccess : AppTheme.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        isRunning
                            ? 'Floating pill ready • Auto-hides during landscape'
                            : 'Tap card or switch to turn on floating buttons',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: _settings.overlayEnabled,
                  activeThumbColor: AppTheme.primaryVolume,
                  onChanged: _toggleService,
                ),
              ],
            ),
            if (!a11yReady || !overlayReady) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.accentWarning.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.accentWarning.withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.info_outline_rounded, color: AppTheme.accentWarning, size: 20),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text(
                        'Missing permissions. Enable Accessibility & Overlay below for full functionality.',
                        style: TextStyle(fontSize: 12.5, color: AppTheme.accentWarning),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildVirtualButtonsTestPad() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.gamepad_rounded, color: AppTheme.primaryVolume, size: 20),
              SizedBox(width: 8),
              Text(
                'On-Screen Virtual Controls',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'Test your virtual keys directly from this panel',
            style: TextStyle(fontSize: 12.5, color: AppTheme.textSecondary),
          ),
          const SizedBox(height: 18),

          // Big tactile Power Button Card
          InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () async {
              final ok = await NativeBridge.lockScreen();
              if (!ok && mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Enable Accessibility Service to lock screen'),
                    duration: Duration(seconds: 2),
                  ),
                );
              }
            },
            onLongPress: () async {
              final ok = await NativeBridge.showPowerMenu();
              if (!ok && mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Enable Accessibility Service for Power Menu'),
                    duration: Duration(seconds: 2),
                  ),
                );
              }
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
              decoration: BoxDecoration(
                color: AppTheme.primaryPower.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppTheme.primaryPower.withValues(alpha: 0.35)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      color: AppTheme.primaryPower,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: AppTheme.primaryPower.withValues(alpha: 0.4),
                          blurRadius: 10,
                          spreadRadius: 2,
                        ),
                      ],
                    ),
                    child: const Icon(Icons.power_settings_new_rounded, color: Colors.white, size: 28),
                  ),
                  const SizedBox(width: 16),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Virtual Power Button',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                        SizedBox(height: 3),
                        Text(
                          'Tap = Lock Screen\nLong Press = Power & Restart Menu',
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.35,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.touch_app_rounded, color: AppTheme.primaryPower, size: 22),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Volume Control Panel
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppTheme.surfaceElevated.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppTheme.border),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Icon(
                          _isMuted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                          color: _isMuted ? AppTheme.accentWarning : AppTheme.primaryVolume,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Media Volume: $_currentVolume / $_maxVolume',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                      ],
                    ),
                    TextButton(
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: NativeBridge.openVolumePanel,
                      child: const Text('System Panel', style: TextStyle(color: AppTheme.primaryVolume, fontSize: 12)),
                    ),
                  ],
                ),
                Slider(
                  value: _currentVolume.toDouble().clamp(0, _maxVolume.toDouble()),
                  min: 0,
                  max: _maxVolume.toDouble(),
                  divisions: _maxVolume > 0 ? _maxVolume : 15,
                  onChanged: (val) {
                    setState(() {
                      _currentVolume = val.toInt();
                    });
                    NativeBridge.setVolume(_currentVolume);
                  },
                ),
                Row(
                  children: [
                    Expanded(
                      child: _buildActionMiniButton(
                        icon: Icons.remove_rounded,
                        label: 'Vol -',
                        onTap: () async {
                          await NativeBridge.volumeDown();
                          await _refreshAllData();
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _buildActionMiniButton(
                        icon: Icons.add_rounded,
                        label: 'Vol +',
                        onTap: () async {
                          await NativeBridge.volumeUp();
                          await _refreshAllData();
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _buildActionMiniButton(
                        icon: _isMuted ? Icons.volume_up_rounded : Icons.volume_mute_rounded,
                        label: _isMuted ? 'Unmute' : 'Mute',
                        color: _isMuted ? AppTheme.accentSuccess : AppTheme.accentWarning,
                        onTap: () async {
                          await NativeBridge.volumeMute();
                          await _refreshAllData();
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Screenshot Quick Button
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: AppTheme.accentSuccess,
              side: BorderSide(color: AppTheme.accentSuccess.withValues(alpha: 0.4)),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              minimumSize: const Size.fromHeight(46),
            ),
            icon: const Icon(Icons.camera_alt_outlined, size: 20),
            label: const Text('Take Screenshot (Virtual Power + Vol Down)'),
            onPressed: () async {
              final ok = await NativeBridge.takeScreenshot();
              if (!ok && mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Enable Accessibility Service for Screenshot'),
                    duration: Duration(seconds: 2),
                  ),
                );
              }
            },
          ),
        ],
      ),
    );
  }

  Widget _buildActionMiniButton({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    Color color = AppTheme.primaryVolume,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color, size: 18),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPermissionsSection() {
    final a11y = _permissions['accessibility'] ?? false;
    final overlay = _permissions['overlay'] ?? false;
    final notif = _permissions['notification'] ?? false;
    final usage = _permissions['usageStats'] ?? false;
    final battery = _permissions['batteryOptimization'] ?? false;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.verified_user_rounded, color: AppTheme.accentSuccess, size: 20),
              SizedBox(width: 8),
              Text(
                'Required Android Permissions',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'Android restricts hardware button emulation & usage tracking for security. Enable these to unlock full functionality:',
            style: TextStyle(fontSize: 12.5, color: AppTheme.textSecondary),
          ),
          const SizedBox(height: 14),

          _buildPermissionItem(
            title: 'Accessibility Service (Crucial)',
            subtitle: 'Allows locking screen & opening Power Menu without root or breaking biometrics.',
            isGranted: a11y,
            onTap: NativeBridge.openAccessibilitySettings,
          ),
          const Divider(color: AppTheme.border, height: 20),

          _buildPermissionItem(
            title: 'Display Over Other Apps',
            subtitle: 'Allows floating assistive pill to float above other apps and games.',
            isGranted: overlay,
            onTap: NativeBridge.openOverlaySettings,
          ),
          const Divider(color: AppTheme.border, height: 20),

          _buildPermissionItem(
            title: 'Notification Controls',
            subtitle: 'Persistent buttons in notification drawer for quick access in fullscreen.',
            isGranted: notif,
            onTap: NativeBridge.openNotificationSettings,
          ),
          const Divider(color: AppTheme.border, height: 20),

          _buildPermissionItem(
            title: 'Usage Access (Regain Screen Time)',
            subtitle: 'Calculates app usage, screen time, and phone unlocks to break addiction.',
            isGranted: usage,
            onTap: NativeBridge.openUsageSettings,
          ),
          const Divider(color: AppTheme.border, height: 20),

          _buildPermissionItem(
            title: 'Battery Saver Exemption',
            subtitle: 'Prevents aggressive phone cleaners from killing your virtual buttons.',
            isGranted: battery,
            onTap: NativeBridge.requestBatteryOptimization,
            buttonText: 'Whitelist',
          ),
        ],
      ),
    );
  }

  Widget _buildPermissionItem({
    required String title,
    required String subtitle,
    required bool isGranted,
    required VoidCallback onTap,
    String buttonText = 'Enable',
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          isGranted ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
          color: isGranted ? AppTheme.accentSuccess : AppTheme.accentWarning,
          size: 22,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textPrimary,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                subtitle,
                style: const TextStyle(
                  fontSize: 12,
                  height: 1.35,
                  color: AppTheme.textSecondary,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        if (!isGranted)
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.surfaceElevated,
              foregroundColor: AppTheme.primaryVolume,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: onTap,
            child: Text(buttonText, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
          )
        else
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: AppTheme.accentSuccess.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Text(
              'Active',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: AppTheme.accentSuccess,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildFullscreenSafeguardsSection() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Row(
                children: [
                  Icon(Icons.shield_rounded, color: AppTheme.primaryVolume, size: 20),
                  SizedBox(width: 8),
                  Text(
                    'Fullscreen & Gaming Safeguards',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                ],
              ),
              IconButton(
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                icon: const Icon(Icons.arrow_forward_ios_rounded, color: AppTheme.textSecondary, size: 15),
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const HelpFullscreenGuide()),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'Special protection mechanisms so buttons never block games or videos',
            style: TextStyle(fontSize: 12.5, color: AppTheme.textSecondary),
          ),
          const SizedBox(height: 14),

          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Auto-Hide in Landscape Mode', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            subtitle: const Text(
              'Floating pill vanishes completely in landscape gaming and video playback. Reappears in portrait.',
              style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
            ),
            value: _settings.hideInLandscape,
            activeThumbColor: AppTheme.primaryVolume,
            onChanged: (val) async {
              setState(() => _settings.hideInLandscape = val);
              await _settings.saveAndSync();
            },
          ),
          const Divider(color: AppTheme.border, height: 16),

          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Smart Edge Docking (Idle Notch)', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            subtitle: const Text(
              'After 3.5s of inactivity, shrinks to a tiny sliver at screen bezel to prevent accidental taps.',
              style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
            ),
            value: _settings.autoDockIdle,
            activeThumbColor: AppTheme.primaryVolume,
            onChanged: (val) async {
              setState(() => _settings.autoDockIdle = val);
              await _settings.saveAndSync();
            },
          ),
          const Divider(color: AppTheme.border, height: 16),

          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Docked Inactive Opacity', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  Text('${(_settings.dockOpacity * 100).toInt()}%', style: const TextStyle(fontSize: 12, color: AppTheme.primaryVolume)),
                ],
              ),
              Slider(
                value: _settings.dockOpacity,
                min: 0.10,
                max: 0.50,
                divisions: 8,
                onChanged: (val) async {
                  setState(() => _settings.dockOpacity = val);
                  await _settings.saveAndSync();
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCustomizationSection() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.tune_rounded, color: AppTheme.primaryVolume, size: 20),
              SizedBox(width: 8),
              Text(
                'Gestures & Appearance',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Double-Tap Pill to Lock', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            subtitle: const Text(
              'Double-tapping the floating pill instantly locks screen without opening menu.',
              style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
            ),
            value: _settings.doubleTapLock,
            activeThumbColor: AppTheme.primaryVolume,
            onChanged: (val) async {
              setState(() => _settings.doubleTapLock = val);
              await _settings.saveAndSync();
            },
          ),
          const Divider(color: AppTheme.border, height: 16),

          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Swipe Pill Up/Down for Volume', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            subtitle: const Text(
              'Quick vertical swipe on the pill adjusts volume directly.',
              style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
            ),
            value: _settings.swipeVolume,
            activeThumbColor: AppTheme.primaryVolume,
            onChanged: (val) async {
              setState(() => _settings.swipeVolume = val);
              await _settings.saveAndSync();
            },
          ),
          const Divider(color: AppTheme.border, height: 16),

          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Haptic Vibration Feedback', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            subtitle: const Text(
              'Gentle tactile feedback when pressing virtual buttons.',
              style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
            ),
            value: _settings.hapticFeedback,
            activeThumbColor: AppTheme.primaryVolume,
            onChanged: (val) async {
              setState(() => _settings.hapticFeedback = val);
              await _settings.saveAndSync();
            },
          ),
          const Divider(color: AppTheme.border, height: 16),

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Floating Pill Size', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'small', label: Text('S', style: TextStyle(fontSize: 12))),
                  ButtonSegment(value: 'medium', label: Text('M', style: TextStyle(fontSize: 12))),
                  ButtonSegment(value: 'large', label: Text('L', style: TextStyle(fontSize: 12))),
                ],
                selected: {_settings.pillSize},
                onSelectionChanged: (Set<String> newSelection) async {
                  setState(() => _settings.pillSize = newSelection.first);
                  await _settings.saveAndSync();
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}
