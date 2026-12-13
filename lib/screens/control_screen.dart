import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../models/app_settings.dart';
import '../models/smart_mode.dart';
import '../services/action_history_service.dart';
import '../services/native_bridge.dart';
import '../theme/app_theme.dart';
import '../widgets/app_picker_sheet.dart';
import '../widgets/modemint_components.dart';
import 'app_profiles_screen.dart';
import 'permission_centre_screen.dart';
import 'settings_screen.dart';

class ControlScreen extends StatefulWidget {
  final ThemeController themeController;
  final VoidCallback? onStateChanged;
  final ValueListenable<int>? refreshSignal;

  const ControlScreen({
    super.key,
    required this.themeController,
    this.onStateChanged,
    this.refreshSignal,
  });

  @override
  State<ControlScreen> createState() => _ControlScreenState();
}

class _ControlScreenState extends State<ControlScreen> with WidgetsBindingObserver {
  final AppSettings _settings = AppSettings();
  bool _loading = true;

  Map<String, bool> _permissions = {};
  bool _payAutoHideOverlay = true;
  bool _payAutoPauseA11y = false;
  List<String> _payCustomPackages = [];
  bool _payManualPaused = false;
  int _payPausedSec = 0;
  bool _contextProfilesEnabled = true;
  int _contextProfilesCount = 0;

  int _currentVolume = 7;
  int _maxVolume = 15;
  bool _isMuted = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.refreshSignal?.addListener(_onExternalRefresh);
    _loadAll();
  }

  void _onExternalRefresh() {
    if (mounted) _loadAll();
  }

  @override
  void dispose() {
    widget.refreshSignal?.removeListener(_onExternalRefresh);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _loadAll();
    }
  }

  Future<void> _loadAll() async {
    try {
      await _settings.load();
      final perms = await NativeBridge.checkPermissions();
      final vol = await NativeBridge.getVolumeInfo();
      final pay = await NativeBridge.getPaymentShieldConfig();
      final profilesCfg = await NativeBridge.getAppProfilesConfig();

      if (mounted) {
        setState(() {
          _permissions = perms;
          _settings.overlayEnabled = perms['serviceRunning'] ?? false;
          _settings.persistentNotification =
              perms['notificationEnabled'] ?? _settings.persistentNotification;
          _currentVolume = (vol['current'] as int?) ?? _currentVolume;
          _maxVolume = (vol['max'] as int?) ?? _maxVolume;
          _isMuted = (vol['isMuted'] as bool?) ?? _isMuted;
          _payAutoHideOverlay = (pay['autoHideOverlay'] as bool?) ?? true;
          _payAutoPauseA11y = (pay['autoPauseAccessibility'] as bool?) ?? false;
          _payCustomPackages = List<String>.from((pay['customPackages'] as List?) ?? []);
          _payManualPaused = (pay['isManualPaused'] as bool?) ?? false;
          _payPausedSec = (pay['pausedRemainingSeconds'] as int?) ?? 0;
          _contextProfilesEnabled = (profilesCfg['enabled'] as bool?) ?? true;
          _contextProfilesCount = ((profilesCfg['profiles'] as List?) ?? []).length;
        });
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _toggleService(bool value) async {
    final hasA11y = _permissions['accessibility'] ?? false;
    final hasOverlay = _permissions['overlay'] ?? false;

    if (value && !hasA11y && !hasOverlay) {
      final go = await ConfirmationBottomSheet.show(
        context,
        icon: Icons.accessibility_new_rounded,
        title: 'Accessibility Service Needed',
        body: 'Lock Screen, Power Menu, Screenshot, Payment Shield, and zero-notification floating controls use Android Accessibility Service.',
        confirmLabel: 'Open Permission Centre',
      );
      if (go && mounted) {
        await Navigator.push(context, MaterialPageRoute(builder: (_) => const PermissionCentreScreen()));
        await _loadAll();
      }
      return;
    }

    setState(() => _settings.overlayEnabled = value);
    await NativeBridge.setOverlayServiceEnabled(value);
    await _settings.saveAndSync();
    await _loadAll();
    widget.onStateChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    final isRunning = _permissions['serviceRunning'] ?? false;
    final a11yOk = _permissions['accessibility'] ?? false;
    final overlayOk = _permissions['overlay'] ?? false;

    return Scaffold(
      appBar: ModeMintAppBar(
        title: 'Control Console',
        subtitle: 'Tactile hardware keys, floating capsule & Payment Shield',
        accentIndicator: c.signal,
        actions: [
          IconButton(
            tooltip: 'Settings',
            icon: Icon(Icons.settings_outlined, color: c.textPrimary),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => SettingsScreen(themeController: widget.themeController)),
            ).then((_) => _loadAll()),
          ),
        ],
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator(color: c.signal))
          : RefreshIndicator(
              onRefresh: _loadAll,
              color: c.signal,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 32),
                children: [
                  _buildFloatingConsoleDeck(c, isRunning: isRunning),
                  if (_permissions['pillSnoozed'] == true) ...[
                    const SizedBox(height: 12),
                    StudioSheet(
                      leftAccent: c.ochre,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      child: Row(
                        children: [
                          Icon(Icons.visibility_off_outlined, color: c.ochre, size: 19),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Floating capsule is snoozed for 30 min.',
                              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: c.textPrimary),
                            ),
                          ),
                          TextButton(
                            onPressed: () async {
                              await NativeBridge.restoreSnoozedPill();
                              await _loadAll();
                              widget.onStateChanged?.call();
                            },
                            child: Text('Restore Now', style: TextStyle(color: c.signal, fontWeight: FontWeight.w800)),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  FeatureStatusCard(
                    icon: Icons.layers_outlined,
                    title: 'Context-Aware App Profiles',
                    subtitle: _contextProfilesEnabled
                        ? '$_contextProfilesCount app rule${_contextProfilesCount == 1 ? "" : "s"} active • Adapts keys & opacity per foreground app'
                        : 'Paused • Floating console locked to Default Layout',
                    statusText: _contextProfilesEnabled ? '$_contextProfilesCount APPS' : 'PAUSED',
                    isActive: _contextProfilesEnabled,
                    activeColor: c.signal,
                    trailing: Icon(Icons.chevron_right_rounded, color: c.textSecondary),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const AppProfilesScreen()),
                    ).then((_) => _loadAll()),
                  ),
                  const SizedBox(height: 20),

                  StudioSectionLabel(
                    index: '01',
                    title: 'Virtual Hardware Keys',
                    accentColor: c.signal,
                  ),
                  const SizedBox(height: 10),
                  _buildHardwareDeck(c),
                  const SizedBox(height: 20),

                  StudioSectionLabel(
                    index: '02',
                    title: 'Position & Appearance',
                    accentColor: c.signal,
                  ),
                  const SizedBox(height: 10),
                  _buildPositionConsole(c),
                  const SizedBox(height: 20),

                  StudioSectionLabel(
                    index: '03',
                    title: 'Payment Shield (UPI & Banking Privacy)',
                    accentColor: c.cobalt,
                  ),
                  const SizedBox(height: 10),
                  _buildPaymentShieldDossier(c),
                  const SizedBox(height: 20),

                  StudioSectionLabel(
                    index: '04',
                    title: 'Button Configuration',
                    accentColor: c.signal,
                  ),
                  const SizedBox(height: 8),
                  _buildSwitchboard(c),
                  const SizedBox(height: 18),

                  StudioSectionLabel(
                    index: '05',
                    title: 'Permissions',
                    actionLabel: 'Manage All',
                    onAction: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const PermissionCentreScreen()),
                    ).then((_) => _loadAll()),
                    accentColor: c.cobalt,
                  ),
                  const SizedBox(height: 10),
                  FeatureStatusCard(
                    icon: Icons.verified_user_outlined,
                    title: 'System Permission Status',
                    subtitle: 'Accessibility: ${a11yOk ? "Active" : "Needed"} • Overlay: ${overlayOk ? "Granted" : "Optional"}',
                    statusText: a11yOk ? 'READY' : 'SETUP',
                    isActive: a11yOk,
                    activeColor: a11yOk ? c.sage : c.ochre,
                    trailing: Icon(Icons.chevron_right_rounded, color: c.textSecondary),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const PermissionCentreScreen()),
                    ).then((_) => _loadAll()),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildFloatingConsoleDeck(KnurloColors c, {required bool isRunning}) {
    final pillActive = isRunning && !_payManualPaused;
    final accent = _payManualPaused ? c.ochre : (pillActive ? c.signal : c.textMuted);
    final opacityPct = (_settings.activeOpacity * 100).round();

    return StudioSheet(
      leftAccent: accent,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _buildChassisSchematic(c, active: pillActive, accent: accent),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                          decoration: BoxDecoration(
                            color: pillActive ? accent : c.surfaceElevated,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            _payManualPaused ? 'PAY PAUSED' : (isRunning ? 'ACTIVE' : 'STANDBY'),
                            style: TextStyle(
                              fontFamily: 'monospace',
                              color: pillActive ? Colors.white : c.textSecondary,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Custom Overlay',
                      style: AppTheme.editorialDisplay(context, size: 20),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isRunning
                          ? 'Docked at ${_positionLabel(_settings.pillPosition)}'
                          : 'Switch on for instant screen-edge controls',
                      style: TextStyle(color: c.textSecondary, fontSize: 12),
                    ),
                  ],
                ),
              ),
              Switch(value: _settings.overlayEnabled, onChanged: _toggleService),
            ],
          ),
          const SizedBox(height: 14),
          Container(height: 1, color: c.border),
          const SizedBox(height: 8),
          _gestureRow(
            c,
            label: 'SINGLE TAP',
            value: 'Quick Pad Menu',
            color: c.textPrimary,
            onTap: () => _toggleService(!_settings.overlayEnabled),
          ),
          Divider(height: 1, color: c.border),
          _gestureRow(
            c,
            label: 'DOUBLE TAP',
            value: _settings.doubleTapLock ? 'Lock Screen' : 'Disabled',
            color: _settings.doubleTapLock ? c.signal : c.textMuted,
            onTap: () async {
              setState(() => _settings.doubleTapLock = !_settings.doubleTapLock);
              await _settings.saveAndSync();
            },
          ),
          Divider(height: 1, color: c.border),
          _gestureRow(
            c,
            label: 'SWIPE GESTURE',
            value: _settings.swipeVolume ? 'Volume Adjust' : 'Disabled',
            color: _settings.swipeVolume ? c.signal : c.textMuted,
            onTap: () async {
              setState(() => _settings.swipeVolume = !_settings.swipeVolume);
              await _settings.saveAndSync();
            },
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('ACTIVE CAPSULE OPACITY', style: AppTheme.studioLabel(context, size: 10)),
              Text(
                '$opacityPct%',
                style: AppTheme.monoReadout(context, size: 13, color: c.signal),
              ),
            ],
          ),
          Slider(
            value: _settings.activeOpacity.clamp(0.4, 1.0),
            min: 0.4,
            max: 1.0,
            divisions: 12,
            onChanged: (v) => setState(() => _settings.activeOpacity = v),
            onChangeEnd: (_) => _settings.saveAndSync(),
          ),
        ],
      ),
    );
  }

  Widget _buildChassisSchematic(KnurloColors c, {required bool active, required Color accent}) {
    final pos = _settings.pillPosition;
    final horizontal = _settings.isNavBarMode;
    final align = switch (pos) {
      'left_edge' => Alignment.centerLeft,
      'nav_left' => Alignment.bottomLeft,
      'nav_center' => Alignment.bottomCenter,
      'nav_right' => Alignment.bottomRight,
      _ => Alignment.centerRight,
    };
    final scale = _settings.pillSize == 'small' ? 0.85 : (_settings.pillSize == 'large' ? 1.2 : 1.0);

    return GestureDetector(
      onTap: () => _toggleService(!_settings.overlayEnabled),
      child: Container(
        width: 56,
        height: 88,
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(
          color: c.background,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: active ? accent : c.border, width: 1.5),
        ),
        child: Stack(
          children: [
            Align(
              alignment: Alignment.topCenter,
              child: Container(
                width: 14,
                height: 2,
                decoration: BoxDecoration(color: c.border, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            Align(
              alignment: align,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: (horizontal ? 18.0 : 6.0) * scale,
                height: (horizontal ? 6.0 : 22.0) * scale,
                decoration: BoxDecoration(
                  color: active ? accent : c.textMuted,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHardwareDeck(KnurloColors c) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: QuickActionButton(
                icon: Icons.lock_outline_rounded,
                label: 'Lock Screen',
                accentColor: c.signal,
                onTap: () async {
                  await SmartModeController.recordToolUsage('Lock Screen');
                  final ok = await NativeBridge.lockScreen();
                  if (!ok && mounted) _showA11yHint();
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: QuickActionButton(
                icon: Icons.power_settings_new_rounded,
                label: 'Power Menu',
                accentColor: c.crimson,
                onTap: () async {
                  await SmartModeController.recordToolUsage('Power Menu');
                  final ok = await NativeBridge.showPowerMenu();
                  if (!ok && mounted) _showA11yHint();
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: QuickActionButton(
                icon: Icons.screenshot_rounded,
                label: 'Screenshot',
                accentColor: c.cobalt,
                onTap: () async {
                  await SmartModeController.recordToolUsage('Screenshot');
                  final ok = await NativeBridge.takeScreenshot();
                  if (!ok && mounted) _showA11yHint();
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: QuickActionButton(
                icon: Icons.arrow_back_rounded,
                label: 'Back',
                accentColor: c.textPrimary,
                onTap: () async {
                  final ok = await NativeBridge.performBack();
                  if (!ok && mounted) _showA11yHint();
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: QuickActionButton(
                icon: Icons.home_outlined,
                label: 'Home',
                accentColor: c.sage,
                onTap: () async {
                  final ok = await NativeBridge.goHome();
                  if (!ok && mounted) _showA11yHint();
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: QuickActionButton(
                icon: Icons.view_carousel_outlined,
                label: 'Recents',
                accentColor: c.cobalt,
                onTap: () async {
                  final ok = await NativeBridge.openRecents();
                  if (!ok && mounted) _showA11yHint();
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: QuickActionButton(
                icon: Icons.notifications_none_rounded,
                label: 'Shade',
                accentColor: c.ochre,
                onTap: () async {
                  final ok = await NativeBridge.openNotifications();
                  if (!ok && mounted) _showA11yHint();
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        StudioSheet(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
          child: Column(
            children: [
              Row(
                children: [
                  Icon(
                    _isMuted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                    color: _isMuted ? c.ochre : c.signal,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Text('Media Output', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: c.textPrimary)),
                  const SizedBox(width: 8),
                  Text(
                    '$_currentVolume/$_maxVolume',
                    style: AppTheme.monoReadout(context, size: 12, color: c.signal),
                  ),
                  const Spacer(),
                  TextButton(
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: NativeBridge.openVolumePanel,
                    child: Text('System Panel', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: c.signal)),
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
    );
  }

  Widget _buildPositionConsole(KnurloColors c) {
    final positions = [
      ('left_edge', 'Left Edge', Icons.align_horizontal_left_rounded),
      ('right_edge', 'Right Edge', Icons.align_horizontal_right_rounded),
      ('nav_left', 'Nav Left', Icons.south_west_rounded),
      ('nav_center', 'Nav Center', Icons.south_rounded),
      ('nav_right', 'Nav Right', Icons.south_east_rounded),
    ];

    return StudioSheet(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Floating Anchor Zone',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: c.textPrimary)),
                    const SizedBox(height: 2),
                    Text('Pin capsule to bezel edge or bottom navigation bar',
                        style: TextStyle(fontSize: 11.5, color: c.textSecondary)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: positions.map((item) {
              final selected = _settings.pillPosition == item.$1;
              return GestureDetector(
                onTap: () async {
                  setState(() => _settings.pillPosition = item.$1);
                  await _settings.saveAndSync();
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                  decoration: BoxDecoration(
                    color: selected ? c.textPrimary : c.background,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: selected ? c.textPrimary : c.border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(item.$3, size: 14, color: selected ? c.surface : c.textSecondary),
                      const SizedBox(width: 6),
                      Text(
                        item.$2,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                          color: selected ? c.surface : c.textPrimary,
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
                Text('NAV BAR BOTTOM OFFSET', style: AppTheme.studioLabel(context, size: 10)),
                Text('${_settings.navBottomMarginDp} dp',
                    style: AppTheme.monoReadout(context, size: 12, color: c.signal)),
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
                Text('VERTICAL EDGE POSITION', style: AppTheme.studioLabel(context, size: 10)),
                Text('${(_settings.edgeYPercent * 100).toInt()}%',
                    style: AppTheme.monoReadout(context, size: 12, color: c.signal)),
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
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Capsule Scale', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: c.textPrimary)),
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

  Widget _gestureRow(
    KnurloColors c, {
    required String label,
    required String value,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 2),
        child: Row(
          children: [
            Text(label, style: AppTheme.studioLabel(context, size: 10)),
            const Spacer(),
            Text(value, style: TextStyle(color: color, fontSize: 12.5, fontWeight: FontWeight.w700)),
            const SizedBox(width: 4),
            Icon(Icons.chevron_right_rounded, size: 16, color: c.textMuted),
          ],
        ),
      ),
    );
  }

  Widget _buildPaymentShieldDossier(KnurloColors c) {
    final active = _payAutoHideOverlay || _payAutoPauseA11y || _payManualPaused;
    final shieldColor = _payManualPaused ? c.ochre : (active ? c.cobalt : c.textMuted);

    return StudioSheet(
      leftAccent: shieldColor,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                _payManualPaused ? Icons.pause_circle_outline_rounded : Icons.verified_user_outlined,
                color: shieldColor,
                size: 22,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Payment Shield',
                      style: AppTheme.editorialDisplay(context, size: 19),
                    ),
                    Text(
                      _payManualPaused
                          ? 'Manual Pay Safe timer (${(_payPausedSec / 60).ceil()}m remaining)'
                          : (_payAutoHideOverlay
                              ? 'Overlay auto-hide armed for payment apps'
                              : 'Manual overlay pause only'),
                      style: TextStyle(fontSize: 12, color: shieldColor, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: shieldColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: shieldColor.withValues(alpha: 0.35)),
                ),
                child: Text(
                  _payManualPaused ? '5M PAUSE' : (_payAutoHideOverlay ? 'ARMED' : 'MANUAL'),
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    color: shieldColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(
              color: c.background,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: c.border),
            ),
            child: Text(
              'What this actually does: When you open PhonePe, Paytm, GPay, BHIM, or selected bank apps, Knurlo detaches its floating pill and Extra Dim overlay so Android security checks allow normal taps. It never reads OTPs, screen contents, or financial transactions.',
              style: TextStyle(color: c.textSecondary, fontSize: 11.5, height: 1.4),
            ),
          ),
          const SizedBox(height: 10),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('Auto-Hide Overlays on Payment Apps',
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: c.textPrimary)),
            subtitle: Text(
              'Cleanly removes overlays during UPI & banking sessions.',
              style: TextStyle(fontSize: 11.5, color: c.textSecondary),
            ),
            value: _payAutoHideOverlay,
            activeTrackColor: c.cobalt,
            onChanged: (v) async {
              setState(() => _payAutoHideOverlay = v);
              await NativeBridge.savePaymentShieldConfig(
                autoHideOverlay: _payAutoHideOverlay,
                autoPauseAccessibility: _payAutoPauseA11y,
                customPackages: _payCustomPackages,
              );
            },
          ),
          const Divider(),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('Auto-Pause Accessibility on Payment Apps',
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: c.textPrimary)),
            subtitle: Text(
              'Optional extra guard if a bank app warns on Accessibility. Posts a 1-tap restore notification.',
              style: TextStyle(fontSize: 11.5, color: c.textSecondary),
            ),
            value: _payAutoPauseA11y,
            activeTrackColor: c.cobalt,
            onChanged: (v) async {
              setState(() => _payAutoPauseA11y = v);
              await NativeBridge.savePaymentShieldConfig(
                autoHideOverlay: _payAutoHideOverlay,
                autoPauseAccessibility: _payAutoPauseA11y,
                customPackages: _payCustomPackages,
              );
            },
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: c.cobalt,
                    side: BorderSide(color: c.cobalt),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                    padding: const EdgeInsets.symmetric(vertical: 11),
                  ),
                  icon: Icon(_payManualPaused ? Icons.play_arrow_rounded : Icons.pause_rounded, size: 17),
                  label: Text(
                    _payManualPaused ? 'Resume (${(_payPausedSec / 60).ceil()}m)' : 'Pay Safe (5m)',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                  onPressed: () async {
                    if (_payManualPaused) {
                      await NativeBridge.resumeFromPayment();
                      await ActionHistoryService.recordEvent(
                        actionName: 'Payment Shield Pause Resumed',
                        category: HistoryCategory.shield,
                        triggerSource: TriggerSource.manual,
                        relatedRule: 'Payment Shield',
                      );
                    } else {
                      await NativeBridge.pauseForPayment(minutes: 5);
                      await ActionHistoryService.recordEvent(
                        actionName: 'Pay Safe (5m) Activated',
                        category: HistoryCategory.shield,
                        triggerSource: TriggerSource.manual,
                        relatedRule: 'Payment Shield',
                        details: 'Floating overlays hidden for 5 minutes',
                      );
                    }
                    await _loadAll();
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: c.textPrimary,
                    side: BorderSide(color: c.border),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                    padding: const EdgeInsets.symmetric(vertical: 11),
                  ),
                  icon: const Icon(Icons.account_balance_outlined, size: 16),
                  label: Text(
                    'Bank Apps (${_payCustomPackages.length})',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  onPressed: () async {
                    final res = await AppPickerSheet.show(
                      context,
                      title: 'Protected Payment & Bank Apps',
                      subtitle: 'PhonePe, Paytm, GPay & major banks are included by default',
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
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSwitchboard(KnurloColors c) {
    final hasA11y = _permissions['accessibility'] ?? false;
    return Column(
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('Quick Notification Bar',
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: c.textPrimary)),
          subtitle: Text(
            _settings.persistentNotification
                ? 'Shows Vol -, Vol +, Lock & Power controls in notification shade'
                : (hasA11y
                    ? 'Off — floating pill runs silently via Accessibility without shade notice'
                    : 'Enable Accessibility Service so controls run without a notification'),
            style: TextStyle(fontSize: 11.5, color: c.textSecondary),
          ),
          value: _settings.persistentNotification,
          onChanged: (v) async {
            if (!v && !hasA11y && mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Enable Accessibility Service in Permission Centre to run controls without a notification.'),
                ),
              );
            }
            setState(() => _settings.persistentNotification = v);
            await NativeBridge.setQuickNotificationEnabled(v);
            await _settings.saveAndSync();
            await _loadAll();
          },
        ),
        const Divider(),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('Auto-Hide in Landscape',
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: c.textPrimary)),
          subtitle: Text('Detaches capsule during landscape games & videos',
              style: TextStyle(fontSize: 11.5, color: c.textSecondary)),
          value: _settings.hideInLandscape,
          onChanged: (v) async {
            setState(() => _settings.hideInLandscape = v);
            await _settings.saveAndSync();
          },
        ),
        const Divider(),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('Smart Idle Edge Docking',
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: c.textPrimary)),
          subtitle: Text('Dims and tucks capsule to the edge after 3.5s idle',
              style: TextStyle(fontSize: 11.5, color: c.textSecondary)),
          value: _settings.autoDockIdle,
          onChanged: (v) async {
            setState(() => _settings.autoDockIdle = v);
            await _settings.saveAndSync();
          },
        ),
        const Divider(),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('Double-Tap Pill to Lock',
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: c.textPrimary)),
          value: _settings.doubleTapLock,
          onChanged: (v) async {
            setState(() => _settings.doubleTapLock = v);
            await _settings.saveAndSync();
          },
        ),
        const Divider(),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('Swipe Pill for Volume',
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: c.textPrimary)),
          subtitle: Text('Vertical drag on screen edges, horizontal along nav bar',
              style: TextStyle(fontSize: 11.5, color: c.textSecondary)),
          value: _settings.swipeVolume,
          onChanged: (v) async {
            setState(() => _settings.swipeVolume = v);
            await _settings.saveAndSync();
          },
        ),
        const Divider(),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('Haptic Feedback',
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: c.textPrimary)),
          value: _settings.hapticFeedback,
          onChanged: (v) async {
            setState(() => _settings.hapticFeedback = v);
            await _settings.saveAndSync();
          },
        ),
      ],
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

  void _showA11yHint() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('Accessibility Service is required for this key action.'),
        action: SnackBarAction(
          label: 'Permissions',
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const PermissionCentreScreen()),
          ),
        ),
      ),
    );
  }
}
