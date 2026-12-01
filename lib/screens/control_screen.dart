import 'package:flutter/material.dart';
import '../models/app_settings.dart';
import '../models/smart_mode.dart';
import '../services/native_bridge.dart';
import '../theme/app_theme.dart';
import '../widgets/app_picker_sheet.dart';
import '../widgets/modemint_components.dart';
import 'permission_centre_screen.dart';
import 'settings_screen.dart';

class ControlScreen extends StatefulWidget {
  final ThemeController themeController;
  final VoidCallback? onStateChanged;

  const ControlScreen({
    super.key,
    required this.themeController,
    this.onStateChanged,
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

  int _currentVolume = 7;
  int _maxVolume = 15;
  bool _isMuted = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadAll();
  }

  @override
  void dispose() {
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

    if (value && !hasA11y) {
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

    if (value && !hasA11y && !hasOverlay) {
      final go = await ConfirmationBottomSheet.show(
        context,
        icon: Icons.layers_outlined,
        title: 'Overlay Permission Needed',
        body: 'Enable Accessibility Service or "Display over other apps" permission for Azovyn.',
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
        title: 'Control',
        subtitle: 'Virtual keys, floating pill & Payment Shield',
        actions: [
          IconButton(
            tooltip: 'Settings',
            icon: Icon(Icons.settings_outlined, color: c.textSecondary),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => SettingsScreen(themeController: widget.themeController)),
            ).then((_) => _loadAll()),
          ),
        ],
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator(color: c.mint))
          : RefreshIndicator(
              onRefresh: _loadAll,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [
                  _buildFloatingPillConfigurator(
                    c,
                    isRunning: isRunning,
                  ),
                  const SizedBox(height: 16),

                  const SectionHeader(title: 'Virtual Hardware Keys'),
                  const SizedBox(height: 10),
                  DashboardCard(
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: QuickActionButton(
                                icon: Icons.lock_outline_rounded,
                                label: 'Lock Screen',
                                accentColor: c.mint,
                                isActive: true,
                                onTap: () async {
                                  await SmartModeController.recordToolUsage('Lock Screen');
                                  final ok = await NativeBridge.lockScreen();
                                  if (!ok && context.mounted) _showA11yHint();
                                },
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: QuickActionButton(
                                icon: Icons.power_settings_new_rounded,
                                label: 'Power Menu',
                                accentColor: c.danger,
                                isActive: true,
                                onTap: () async {
                                  await SmartModeController.recordToolUsage('Power Menu');
                                  final ok = await NativeBridge.showPowerMenu();
                                  if (!ok && context.mounted) _showA11yHint();
                                },
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: QuickActionButton(
                                icon: Icons.screenshot_rounded,
                                label: 'Screenshot',
                                accentColor: c.teal,
                                isActive: true,
                                onTap: () async {
                                  await SmartModeController.recordToolUsage('Screenshot');
                                  final ok = await NativeBridge.takeScreenshot();
                                  if (!ok && context.mounted) _showA11yHint();
                                },
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            color: c.surfaceElevated,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    _isMuted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                                    color: _isMuted ? c.warning : c.mint,
                                    size: 18,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    'Media Volume ($_currentVolume / $_maxVolume)',
                                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: c.textPrimary),
                                  ),
                                  const Spacer(),
                                  TextButton(
                                    style: TextButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                      minimumSize: Size.zero,
                                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                    ),
                                    onPressed: NativeBridge.openVolumePanel,
                                    child: Text('System Panel', style: TextStyle(fontSize: 12, color: c.teal)),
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
                  ),
                  const SizedBox(height: 16),

                  const SectionHeader(title: 'Position & Appearance'),
                  const SizedBox(height: 10),
                  _buildPositionCard(c),
                  const SizedBox(height: 16),

                  const SectionHeader(title: 'Payment Shield (PhonePe / Paytm)'),
                  const SizedBox(height: 10),
                  _buildPaymentShieldCard(c),
                  const SizedBox(height: 16),

                  const SectionHeader(title: 'Button Configuration'),
                  const SizedBox(height: 10),
                  _buildBehaviorCard(c),
                  const SizedBox(height: 16),

                  const SectionHeader(
                    title: 'Permissions',
                    actionLabel: 'Manage All',
                  ),
                  const SizedBox(height: 10),
                  FeatureStatusCard(
                    icon: Icons.security_rounded,
                    title: 'Permission Configuration',
                    subtitle: 'Accessibility: ${a11yOk ? "Ready" : "Needed"} • Overlay: ${overlayOk ? "Ready" : "Needed"}',
                    statusText: (a11yOk && overlayOk) ? 'READY' : 'SETUP',
                    isActive: a11yOk && overlayOk,
                    activeColor: (a11yOk && overlayOk) ? c.mint : c.warning,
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

  Widget _buildPositionCard(ModeMintColors c) {
    final positions = [
      ('left_edge', 'Left Edge', Icons.align_horizontal_left_rounded),
      ('right_edge', 'Right Edge', Icons.align_horizontal_right_rounded),
      ('nav_left', 'Nav Left', Icons.south_west_rounded),
      ('nav_center', 'Nav Center', Icons.south_rounded),
      ('nav_right', 'Nav Right', Icons.south_east_rounded),
    ];

    return DashboardCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Floating Control Placement',
                        style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: c.textPrimary)),
                    const SizedBox(height: 2),
                    Text('Place on screen edges or mobile navigation bar',
                        style: TextStyle(fontSize: 12, color: c.textSecondary)),
                  ],
                ),
              ),
              _buildMiniPhonePreview(_settings.pillPosition, c),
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
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                  decoration: BoxDecoration(
                    color: selected ? c.mint.withValues(alpha: 0.16) : c.surfaceElevated,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: selected ? c.mint : c.border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(item.$3, size: 15, color: selected ? c.mint : c.textSecondary),
                      const SizedBox(width: 6),
                      Text(
                        item.$2,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                          color: selected ? c.mint : c.textPrimary,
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
                Text('Nav Bar Bottom Offset', style: TextStyle(fontSize: 12.5, color: c.textSecondary)),
                Text('${_settings.navBottomMarginDp} dp',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: c.mint)),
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
                Text('Vertical Edge Height', style: TextStyle(fontSize: 12.5, color: c.textSecondary)),
                Text('${(_settings.edgeYPercent * 100).toInt()}%',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: c.mint)),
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
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Pill Size', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: c.textPrimary)),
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

  Widget _buildFloatingPillConfigurator(ModeMintColors c, {required bool isRunning}) {
    final pillActive = isRunning && !_payManualPaused;
    final accent = _payManualPaused ? c.warning : (pillActive ? c.teal : c.textMuted);
    final isNav = _settings.isNavBarMode;
    final sizeScale = _settings.pillSize == 'small'
        ? 0.85
        : (_settings.pillSize == 'large' ? 1.18 : 1.0);
    final opacityPct = (_settings.activeOpacity * 100).round();

    return DashboardCard(
      borderColor: pillActive ? c.teal.withValues(alpha: 0.45) : c.border,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          'Custom Overlay',
                          style: TextStyle(
                            color: c.textPrimary,
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            _payManualPaused ? 'PAY PAUSED' : (isRunning ? 'ACTIVE' : 'OFF'),
                            style: TextStyle(
                              color: accent,
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      isRunning
                          ? 'Docked at ${_positionLabel(_settings.pillPosition)} • Auto-hides in landscape'
                          : 'Enable floating control capsule above apps',
                      style: TextStyle(color: c.textSecondary, fontSize: 12),
                    ),
                  ],
                ),
              ),
              Switch(value: _settings.overlayEnabled, onChanged: _toggleService),
            ],
          ),
          const SizedBox(height: 14),
          Center(
            child: InkWell(
              borderRadius: BorderRadius.circular(999),
              onTap: () => _toggleService(!_settings.overlayEnabled),
              child: Container(
                width: 132,
                height: 132,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      accent.withValues(alpha: pillActive ? 0.34 : 0.14),
                      c.violet.withValues(alpha: pillActive ? 0.16 : 0.05),
                      Colors.transparent,
                    ],
                  ),
                ),
                child: Center(
                  child: Container(
                    width: 84,
                    height: 84,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: c.surfaceElevated,
                      border: Border.all(
                        color: accent.withValues(alpha: pillActive ? 0.55 : 0.25),
                        width: 1.5,
                      ),
                    ),
                    child: Center(
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        width: (isNav ? 42.0 : 16.0) * sizeScale,
                        height: (isNav ? 16.0 : 42.0) * sizeScale,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: pillActive
                                ? [
                                    c.mint.withValues(alpha: _settings.activeOpacity),
                                    c.teal.withValues(alpha: _settings.activeOpacity),
                                    c.violet.withValues(alpha: _settings.activeOpacity),
                                  ]
                                : [c.textMuted, c.border],
                          ),
                          boxShadow: pillActive
                              ? [
                                  BoxShadow(
                                    color: c.teal.withValues(alpha: 0.45),
                                    blurRadius: 12,
                                  ),
                                ]
                              : null,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: c.surfaceElevated,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: c.border),
            ),
            child: Column(
              children: [
                _gestureRow(
                  c,
                  label: 'Single Tap',
                  value: 'Quick Pad Menu',
                  color: c.teal,
                  onTap: () => _toggleService(!_settings.overlayEnabled),
                ),
                const Divider(height: 8),
                _gestureRow(
                  c,
                  label: 'Double Tap',
                  value: _settings.doubleTapLock ? 'Lock Screen' : 'Off',
                  color: _settings.doubleTapLock ? c.mint : c.textMuted,
                  onTap: () async {
                    setState(() => _settings.doubleTapLock = !_settings.doubleTapLock);
                    await _settings.saveAndSync();
                  },
                ),
                const Divider(height: 8),
                _gestureRow(
                  c,
                  label: 'Swipe Gesture',
                  value: _settings.swipeVolume ? 'Volume Adjust' : 'Off',
                  color: _settings.swipeVolume ? c.violet : c.textMuted,
                  onTap: () async {
                    setState(() => _settings.swipeVolume = !_settings.swipeVolume);
                    await _settings.saveAndSync();
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Active Pill Opacity', style: TextStyle(fontSize: 12.5, color: c.textSecondary)),
              Text(
                '$opacityPct%',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: c.teal,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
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

  Widget _gestureRow(
    ModeMintColors c, {
    required String label,
    required String value,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        child: Row(
          children: [
            Text(label, style: TextStyle(color: c.textSecondary, fontSize: 12.5)),
            const Spacer(),
            Text(value, style: TextStyle(color: color, fontSize: 12.5, fontWeight: FontWeight.w700)),
            const SizedBox(width: 4),
            Icon(Icons.chevron_right_rounded, size: 16, color: c.textSecondary),
          ],
        ),
      ),
    );
  }

  Widget _buildPaymentShieldCard(ModeMintColors c) {
    final active = _payAutoHideOverlay || _payAutoPauseA11y || _payManualPaused;
    final shieldColor = _payManualPaused ? c.warning : (active ? c.mint : c.teal);

    return DashboardCard(
      borderColor: active ? c.mint.withValues(alpha: 0.45) : c.border,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Column(
              children: [
                Container(
                  width: 98,
                  height: 98,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        shieldColor.withValues(alpha: 0.30),
                        shieldColor.withValues(alpha: 0.08),
                        Colors.transparent,
                      ],
                    ),
                  ),
                  child: Center(
                    child: Container(
                      width: 62,
                      height: 62,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: shieldColor.withValues(alpha: 0.16),
                        border: Border.all(color: shieldColor.withValues(alpha: 0.5), width: 1.5),
                      ),
                      child: Icon(Icons.qr_code_scanner_rounded, color: shieldColor, size: 28),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Payment Shield',
                  style: TextStyle(color: c.textPrimary, fontSize: 16, fontWeight: FontWeight.w800),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: shieldColor.withValues(alpha: 0.13),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: shieldColor.withValues(alpha: 0.4)),
            ),
            child: Row(
              children: [
                Icon(
                  _payManualPaused ? Icons.pause_circle_filled_rounded : Icons.verified_user_rounded,
                  color: shieldColor,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _payManualPaused
                            ? 'Pay Safe Timer Active (${(_payPausedSec / 60).ceil()}m left)'
                            : (_payAutoHideOverlay
                                ? 'Overlay Auto-Hide Armed for Payment Apps'
                                : 'Manual Overlay Control Only'),
                        style: TextStyle(
                          color: shieldColor,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Hides floating overlays inside UPI & bank apps so Android security checks allow taps; does not alter or inspect transactions.',
                        style: TextStyle(color: c.textSecondary, fontSize: 11, height: 1.3),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('Auto-Hide Overlays on Payment Apps',
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: c.textPrimary)),
            subtitle: Text(
              'Detaches pill & Extra Dim automatically inside PhonePe, Paytm, GPay, BHIM & bank apps.',
              style: TextStyle(fontSize: 11.5, color: c.textSecondary),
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
          const Divider(),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('Auto-Pause Accessibility on Payment Apps',
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: c.textPrimary)),
            subtitle: Text(
              'Optional extra protection if a payment app flags Accessibility. Posts a 1-tap restore notification.',
              style: TextStyle(fontSize: 11.5, color: c.textSecondary),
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
                    foregroundColor: _payManualPaused ? c.mint : c.teal,
                    side: BorderSide(color: (_payManualPaused ? c.mint : c.teal).withValues(alpha: 0.45)),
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
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                  icon: const Icon(Icons.add_moderator_outlined, size: 17),
                  label: Text(
                    'Bank Apps (${_payCustomPackages.length})',
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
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

  Widget _buildBehaviorCard(ModeMintColors c) {
    final hasA11y = _permissions['accessibility'] ?? false;
    return DashboardCard(
      child: Column(
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('Quick Notification Bar',
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: c.textPrimary)),
            subtitle: Text(
              _settings.persistentNotification
                  ? 'Shows Vol -, Vol +, Lock & Power controls in notification shade'
                  : (hasA11y
                      ? 'Off — floating pill stays active with no shade notifications'
                      : 'Enable Accessibility Service so controls run without a notification'),
              style: TextStyle(fontSize: 11.5, color: c.textSecondary),
            ),
            value: _settings.persistentNotification,
            onChanged: (v) async {
              if (!v && !hasA11y && mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Enable Accessibility Service in Permission Centre to run floating controls with no notification.'),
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
            subtitle: Text('Hides pill during landscape games & videos',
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
            subtitle: Text('Dims and tucks pill after 3.5s idle',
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
            subtitle: Text('Vertical swipe on edge, horizontal on Nav Bar',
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
      ),
    );
  }

  Widget _buildMiniPhonePreview(String pos, ModeMintColors c) {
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
        color: c.background,
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: c.border, width: 1.5),
      ),
      child: Align(
        alignment: pillAlign,
        child: Container(
          width: horizontal ? 11 : 4,
          height: horizontal ? 4 : 13,
          decoration: BoxDecoration(
            color: c.mint,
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
