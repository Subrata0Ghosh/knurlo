import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../models/smart_mode.dart';
import '../services/native_bridge.dart';
import '../theme/app_theme.dart';
import '../widgets/modemint_components.dart';
import 'permission_centre_screen.dart';
import 'settings_screen.dart';
import 'wallpaper_screen.dart';

class PowerToolsScreen extends StatefulWidget {
  final ThemeController? themeController;
  final ValueListenable<int>? refreshSignal;

  const PowerToolsScreen({super.key, this.themeController, this.refreshSignal});

  @override
  State<PowerToolsScreen> createState() => _PowerToolsScreenState();
}

class _PowerToolsScreenState extends State<PowerToolsScreen> with WidgetsBindingObserver {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  bool _torchOn = false;
  bool _keepAwake = false;
  int _ringerMode = 2; // 2=Normal, 1=Vibrate, 0=Silent
  Map<String, dynamic> _battery = {'level': 100, 'isCharging': false, 'temperature': 25.0};
  Map<String, dynamic> _diag = {};
  Map<String, dynamic> _volumes = {};
  bool _extraDimEnabled = false;
  double _extraDimOpacity = 0.35;
  double _extraDimWarmth = 0.0;
  String _shakeAction = 'none';
  bool _wallpaperEnabled = false;
  String _wallpaperMode = 'shuffle';
  String _wallpaperSource = 'gallery';
  int _wallpaperCount = 0;
  bool _chargingAlertEnabled = false;
  int _chargingTargetLevel = 90;
  bool _lowBatteryAlertEnabled = false;
  bool _overheatAlertEnabled = false;
  List<String> _pinnedActions = List<String>.from(SmartModeController.defaultPinnedBenchTools);
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.refreshSignal?.addListener(_onExternalRefresh);
    _loadToolsState();
  }

  void _onExternalRefresh() {
    if (mounted) _loadToolsState();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _loadToolsState();
    }
  }

  @override
  void dispose() {
    widget.refreshSignal?.removeListener(_onExternalRefresh);
    WidgetsBinding.instance.removeObserver(this);
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadToolsState() async {
    final results = await Future.wait([
      NativeBridge.getRingerMode(),
      NativeBridge.getBatteryInfo(),
      NativeBridge.getSystemDiagnostics(),
      NativeBridge.getMultiStreamVolumes(),
      NativeBridge.getExtraDimSettings(),
      NativeBridge.getShakeAction(),
      NativeBridge.getWallpaperConfig(),
      NativeBridge.getChargingAlertConfig(),
      SmartModeController.getPinnedBenchTools(),
      NativeBridge.isTorchOn(),
      NativeBridge.getKeepScreenOnState(),
      NativeBridge.getBatteryAlertsConfig(),
    ]);

    if (mounted) {
      final wp = results[6] as Map<String, dynamic>;
      final dim = results[4] as Map<String, dynamic>;
      final charge = results[7] as Map<String, dynamic>;
      final pinned = results[8] as List<String>;
      final torchOn = results[9] as bool;
      final keepAwake = results[10] as bool;
      final batteryAlerts = results[11] as Map<String, bool>;
      setState(() {
        _ringerMode = results[0] as int;
        _battery = results[1] as Map<String, dynamic>;
        _diag = results[2] as Map<String, dynamic>;
        _volumes = results[3] as Map<String, dynamic>;
        _extraDimEnabled = (dim['enabled'] as bool?) ?? false;
        _extraDimOpacity = ((dim['opacity'] as num?) ?? 0.35).toDouble();
        _extraDimWarmth = ((dim['warmth'] as num?) ?? 0.0).toDouble();
        _shakeAction = results[5] as String;
        _wallpaperEnabled = (wp['enabled'] as bool?) ?? false;
        _wallpaperMode = (wp['mode'] as String?) ?? 'shuffle';
        _wallpaperSource = (wp['source'] as String?) ?? 'gallery';
        final uris = wp['galleryUris'];
        _wallpaperCount = _wallpaperSource == 'folder'
            ? ((wp['folderImageCount'] as num?)?.toInt() ?? 0)
            : (uris is List ? uris.length : 0);
        _chargingAlertEnabled = (charge['enabled'] as bool?) ?? false;
        _chargingTargetLevel = ((charge['targetLevel'] as num?) ?? 90).toInt();
        _lowBatteryAlertEnabled = batteryAlerts['lowBatteryEnabled'] ?? false;
        _overheatAlertEnabled = batteryAlerts['overheatEnabled'] ?? false;
        if (pinned.isNotEmpty) _pinnedActions = pinned;
        _torchOn = torchOn;
        _keepAwake = keepAwake;
        _isLoading = false;
      });
    }
  }

  bool _matchesQuery(List<String> keywords) {
    final q = _searchQuery.trim().toLowerCase();
    if (q.isEmpty) return true;
    return keywords.any((k) => k.toLowerCase().contains(q));
  }

  Future<void> _togglePinAction(String label) async {
    final next = List<String>.from(_pinnedActions);
    if (next.contains(label)) {
      if (next.length > 1) next.remove(label);
    } else {
      next.add(label);
    }
    setState(() => _pinnedActions = next);
    await SmartModeController.savePinnedBenchTools(next);
  }

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    final showBattery = _matchesQuery(['battery', 'charge', 'power', 'temperature', 'voltage', 'health', 'alert']);
    final showAcoustic = _matchesQuery(['sound', 'audio', 'volume', 'media', 'ring', 'alarm', 'notification', 'vibrate', 'silent', 'torch', 'flashlight', 'awake']);
    final showDisplay = _matchesQuery(['wallpaper', 'shuffle', 'display', 'extra dim', 'dim', 'brightness', 'screen']);
    final showDiagnostics = _matchesQuery(['diagnostics', 'ram', 'memory', 'storage', 'cpu', 'android', 'refresh', 'uptime', 'shake', 'gesture']);

    return Scaffold(
      appBar: ModeMintAppBar(
        title: 'Tools',
        subtitle: 'Pocket utility directory & device instruments',
        accentIndicator: c.ochre,
        actions: [
          IconButton(
            tooltip: 'Refresh telemetry',
            icon: Icon(Icons.refresh_rounded, color: c.textSecondary),
            onPressed: _loadToolsState,
          ),
          if (widget.themeController != null)
            IconButton(
              tooltip: 'Settings',
              icon: Icon(Icons.settings_outlined, color: c.textSecondary),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => SettingsScreen(themeController: widget.themeController!),
                ),
              ),
            ),
        ],
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: c.ochre))
          : RefreshIndicator(
              onRefresh: _loadToolsState,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 36),
                children: [
                  _buildSearchBar(c),
                  if (_searchQuery.trim().isEmpty) ...[
                    const SizedBox(height: 14),
                    _buildPinnedRack(c),
                  ],
                  if (showBattery) ...[
                    const SizedBox(height: 20),
                    StudioSectionLabel(index: '01', title: 'Battery & Power', accentColor: c.ochre),
                    const SizedBox(height: 8),
                    _buildBatteryInstrument(c),
                  ],
                  if (showAcoustic) ...[
                    const SizedBox(height: 20),
                    StudioSectionLabel(index: '02', title: 'Acoustic & Switch Deck', accentColor: c.signal),
                    const SizedBox(height: 8),
                    _buildAcousticDeck(c),
                  ],
                  if (showDisplay) ...[
                    const SizedBox(height: 20),
                    StudioSectionLabel(index: '03', title: 'Display & Wallpaper', accentColor: c.plum),
                    const SizedBox(height: 8),
                    _buildDisplayAndWallpaperSection(c),
                  ],
                  if (showDiagnostics) ...[
                    const SizedBox(height: 20),
                    StudioSectionLabel(index: '04', title: 'Diagnostics & Motion', accentColor: c.cobalt),
                    const SizedBox(height: 8),
                    _buildDiagnosticsAndMotionSection(c),
                  ],
                  if (!showBattery && !showAcoustic && !showDisplay && !showDiagnostics) ...[
                    const SizedBox(height: 28),
                    EmptyState(
                      icon: Icons.search_off_rounded,
                      title: 'No matching tools',
                      message: 'No pocket utilities match "$_searchQuery".',
                      actionLabel: 'Clear Search',
                      onAction: () {
                        _searchController.clear();
                        setState(() => _searchQuery = '');
                      },
                    ),
                  ],
                ],
              ),
            ),
    );
  }

  Widget _buildSearchBar(ModeMintColors c) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      decoration: BoxDecoration(
        color: c.well,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: c.rule),
      ),
      child: Row(
        children: [
          Icon(Icons.search_rounded, size: 19, color: c.textSecondary),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _searchController,
              style: TextStyle(color: c.ink, fontSize: 13.5),
              decoration: InputDecoration(
                hintText: 'Search battery, mixer, wallpaper, dim, ram...',
                hintStyle: TextStyle(color: c.textMuted, fontSize: 13),
                border: InputBorder.none,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
              ),
              onChanged: (v) => setState(() => _searchQuery = v),
            ),
          ),
          if (_searchQuery.isNotEmpty)
            GestureDetector(
              onTap: () {
                _searchController.clear();
                setState(() => _searchQuery = '');
              },
              child: Icon(Icons.close_rounded, size: 18, color: c.textSecondary),
            ),
        ],
      ),
    );
  }

  Widget _buildPinnedRack(ModeMintColors c) {
    final items = [
      (
        label: 'Flashlight',
        pinKey: 'Torch',
        icon: _torchOn ? Icons.flashlight_on_rounded : Icons.flashlight_off_outlined,
        active: _torchOn,
        badge: _torchOn ? 'ON' : 'OFF',
        accent: c.ochre,
        onTap: () async {
          final isOn = await NativeBridge.toggleTorch();
          await SmartModeController.recordToolUsage('Flashlight');
          if (mounted) setState(() => _torchOn = isOn);
        },
      ),
      (
        label: 'Keep Awake',
        pinKey: 'Keep Awake',
        icon: Icons.visibility_outlined,
        active: _keepAwake,
        badge: _keepAwake ? 'AWAKE' : 'AUTO',
        accent: c.sage,
        onTap: () async {
          final next = !_keepAwake;
          await NativeBridge.setKeepScreenOn(next);
          await SmartModeController.recordToolUsage('Keep Awake');
          if (mounted) setState(() => _keepAwake = next);
        },
      ),
      (
        label: 'Extra Dim',
        pinKey: 'Extra Dim',
        icon: Icons.brightness_low_rounded,
        active: _extraDimEnabled,
        badge: _extraDimEnabled ? '${(_extraDimOpacity * 100).round()}%' : 'OFF',
        accent: c.plum,
          onTap: () async {
          final next = !_extraDimEnabled;
          await NativeBridge.setExtraDim(
            enable: next,
            opacity: _extraDimOpacity,
            warmth: _extraDimWarmth,
          );
          await SmartModeController.recordToolUsage('Extra Dim');
          if (mounted) setState(() => _extraDimEnabled = next);
        },
      ),
      (
        label: 'Mute Ring',
        pinKey: 'Mute Ring',
        icon: _ringerMode == 2 ? Icons.volume_up_outlined : Icons.volume_off_outlined,
        active: _ringerMode != 2,
        badge: _ringerMode == 2 ? 'RING' : (_ringerMode == 1 ? 'VIB' : 'SILENT'),
        accent: c.signal,
        onTap: () async {
          final next = _ringerMode == 2 ? 0 : 2;
          await _setRingerMode(next);
        },
      ),
      (
        label: 'Lock',
        pinKey: 'Lock',
        icon: Icons.lock_outline_rounded,
        active: false,
        badge: 'KEY',
        accent: c.cobalt,
        onTap: () async {
          await SmartModeController.recordToolUsage('Lock Screen');
          await NativeBridge.lockScreen();
        },
      ),
    ];

    items.sort((a, b) {
      final pa = _pinnedActions.contains(a.pinKey) ? 0 : 1;
      final pb = _pinnedActions.contains(b.pinKey) ? 0 : 1;
      return pa.compareTo(pb);
    });

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('PINNED BENCH STRIP', style: AppTheme.studioLabel(context, size: 10, color: c.textMuted)),
            Text('Hold to pin/unpin', style: TextStyle(fontSize: 11, color: c.textMuted)),
          ],
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 76,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (_, idx) {
              final item = items[idx];
              final isPinned = _pinnedActions.contains(item.pinKey);
              return GestureDetector(
                onTap: item.onTap,
                onLongPress: () => _togglePinAction(item.pinKey),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 140),
                  width: 96,
                  padding: const EdgeInsets.fromLTRB(10, 9, 10, 9),
                  decoration: BoxDecoration(
                    color: item.active ? item.accent.withValues(alpha: 0.13) : c.surface,
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(
                      color: item.active ? item.accent : (isPinned ? c.rule : c.rule.withValues(alpha: 0.6)),
                      width: item.active ? 1.4 : 1,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Icon(item.icon, size: 17, color: item.active ? item.accent : c.ink),
                          Text(
                            item.badge,
                            style: AppTheme.monoReadout(
                              context,
                              size: 9.5,
                              weight: FontWeight.w700,
                              color: item.active ? item.accent : c.textMuted,
                            ),
                          ),
                        ],
                      ),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              item.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: c.ink,
                              ),
                            ),
                          ),
                          if (isPinned)
                            Container(
                              width: 5,
                              height: 5,
                              decoration: BoxDecoration(color: item.accent, shape: BoxShape.circle),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildBatteryInstrument(ModeMintColors c) {
    final level = (_battery['level'] as num?)?.toInt() ?? 100;
    final charging = (_battery['isCharging'] as bool?) ?? false;
    final temp = (_battery['temperature'] as num?)?.toDouble() ?? 25.0;
    final volts = ((_battery['voltageMv'] as num?)?.toInt() ?? 4000) / 1000.0;
    final statusColor = charging ? c.sage : (level < 20 ? c.crimson : c.ochre);

    return StudioSheet(
      leftAccent: statusColor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '$level%',
                style: AppTheme.editorialDisplay(context, size: 36, color: c.ink),
              ),
              const SizedBox(width: 10),
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(color: statusColor.withValues(alpha: 0.45)),
                  ),
                  child: Text(
                    charging ? 'CHARGING' : (level < 20 ? 'LOW CELL' : 'NOMINAL'),
                    style: AppTheme.studioLabel(context, size: 9.5, color: statusColor),
                  ),
                ),
              ),
              const Spacer(),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${temp.toStringAsFixed(1)}°C',
                    style: AppTheme.monoReadout(context, size: 13, weight: FontWeight.w700, color: c.ink),
                  ),
                  Text(
                    '${volts.toStringAsFixed(2)} V · ${(_battery['health'] as String?) ?? 'Good'}',
                    style: AppTheme.monoReadout(context, size: 10.5, color: c.textSecondary),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          StudioMeterBar(progress: (level / 100).clamp(0.0, 1.0), color: statusColor, height: 8),
          const SizedBox(height: 14),
          Divider(height: 1, color: c.rule),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              'Battery Charge Alert',
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: c.ink),
            ),
            subtitle: Text(
              _chargingAlertEnabled
                  ? 'Alerts when charge reaches $_chargingTargetLevel%'
                  : 'Notify before overcharging overnight',
              style: TextStyle(fontSize: 11.5, color: c.textSecondary),
            ),
            value: _chargingAlertEnabled,
            onChanged: (v) async {
              setState(() => _chargingAlertEnabled = v);
              await NativeBridge.saveChargingAlertConfig(
                enabled: v,
                targetLevel: _chargingTargetLevel,
              );
            },
          ),
          if (_chargingAlertEnabled) ...[
            const SizedBox(height: 4),
            Row(
              children: [80, 85, 90, 95, 100].map((target) {
                final selected = _chargingTargetLevel == target;
                return Expanded(
                  child: GestureDetector(
                    onTap: () async {
                      setState(() => _chargingTargetLevel = target);
                      await NativeBridge.saveChargingAlertConfig(
                        enabled: _chargingAlertEnabled,
                        targetLevel: target,
                      );
                    },
                    child: Container(
                      margin: EdgeInsets.only(right: target == 100 ? 0 : 6),
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      decoration: BoxDecoration(
                        color: selected ? c.ochre.withValues(alpha: 0.16) : c.well,
                        borderRadius: BorderRadius.circular(7),
                        border: Border.all(color: selected ? c.ochre : c.rule),
                      ),
                      child: Center(
                        child: Text(
                          '$target%',
                          style: AppTheme.monoReadout(
                            context,
                            size: 11.5,
                            weight: FontWeight.w700,
                            color: selected ? c.ochre : c.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
          Divider(height: 16, color: c.rule),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              'Low Battery Alert (≤15%)',
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: c.ink),
            ),
            subtitle: Text(
              'Notifies when unplugged battery drops to 15%',
              style: TextStyle(fontSize: 11.5, color: c.textSecondary),
            ),
            value: _lowBatteryAlertEnabled,
            onChanged: (v) async {
              setState(() => _lowBatteryAlertEnabled = v);
              await NativeBridge.saveBatteryAlertsConfig(
                lowBatteryEnabled: _lowBatteryAlertEnabled,
                overheatEnabled: _overheatAlertEnabled,
              );
            },
          ),
          Divider(height: 1, color: c.rule),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              'Overheat Protection Alert (≥42°C)',
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: c.ink),
            ),
            subtitle: Text(
              'Warns if battery cell temperature exceeds 42°C',
              style: TextStyle(fontSize: 11.5, color: c.textSecondary),
            ),
            value: _overheatAlertEnabled,
            onChanged: (v) async {
              setState(() => _overheatAlertEnabled = v);
              await NativeBridge.saveBatteryAlertsConfig(
                lowBatteryEnabled: _lowBatteryAlertEnabled,
                overheatEnabled: _overheatAlertEnabled,
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildAcousticDeck(ModeMintColors c) {
    return StudioSheet(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('RINGER PROFILE', style: AppTheme.studioLabel(context, size: 10, color: c.textMuted)),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: c.well,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: c.rule),
            ),
            child: Row(
              children: [
                _ringerKey(c, 2, Icons.notifications_active_outlined, 'Normal'),
                _ringerKey(c, 1, Icons.vibration_rounded, 'Vibrate'),
                _ringerKey(c, 0, Icons.notifications_off_outlined, 'Silent'),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Divider(height: 1, color: c.rule),
          const SizedBox(height: 14),
          Text('CHANNEL MIXER', style: AppTheme.studioLabel(context, size: 10, color: c.textMuted)),
          const SizedBox(height: 10),
          _streamSlider(c, 'media', 'Media', Icons.music_note_outlined, c.signal),
          _streamSlider(c, 'ring', 'Ringtone', Icons.ring_volume_outlined, c.cobalt),
          _streamSlider(c, 'alarm', 'Alarm', Icons.alarm_rounded, c.ochre),
          _streamSlider(c, 'notification', 'Alerts', Icons.notifications_none_rounded, c.sage),
        ],
      ),
    );
  }

  Widget _ringerKey(ModeMintColors c, int mode, IconData icon, String label) {
    final selected = _ringerMode == mode;
    return Expanded(
      child: GestureDetector(
        onTap: () => _setRingerMode(mode),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: selected ? c.surface : Colors.transparent,
            borderRadius: BorderRadius.circular(7),
            border: selected ? Border.all(color: c.rule) : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 15, color: selected ? c.signal : c.textSecondary),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  color: selected ? c.ink : c.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _setRingerMode(int mode) async {
    final ok = await NativeBridge.setRingerMode(mode);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Grant DND access in Permission Centre to switch Silent mode.'),
          action: SnackBarAction(
            label: 'Permissions',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const PermissionCentreScreen()),
            ),
          ),
        ),
      );
      return;
    }
    await SmartModeController.recordToolUsage('Ringer Mode');
    if (mounted) setState(() => _ringerMode = mode);
  }

  Widget _streamSlider(
    ModeMintColors c,
    String key,
    String label,
    IconData icon,
    Color accent,
  ) {
    final stream = _volumes[key] as Map?;
    final current = ((stream?['current'] as num?) ?? 5).toDouble();
    final max = ((stream?['max'] as num?) ?? 15).toDouble().clamp(1.0, 30.0);

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Icon(icon, size: 17, color: accent),
          const SizedBox(width: 8),
          SizedBox(
            width: 68,
            child: Text(label, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: c.ink)),
          ),
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 4,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
              ),
              child: Slider(
                value: current.clamp(0.0, max),
                min: 0,
                max: max,
                divisions: max.toInt(),
                activeColor: accent,
                inactiveColor: c.well,
                onChanged: (v) {
                  setState(() {
                    _volumes[key] = {'current': v.round(), 'max': max.round()};
                  });
                },
                onChangeEnd: (v) => NativeBridge.setSpecificStreamVolume(key, v.round()),
              ),
            ),
          ),
          SizedBox(
            width: 44,
            child: Text(
              '${current.round()}/${max.round()}',
              textAlign: TextAlign.end,
              style: AppTheme.monoReadout(context, size: 11, color: c.textSecondary),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDisplayAndWallpaperSection(ModeMintColors c) {
    final isLight = Theme.of(context).brightness == Brightness.light;
    return StudioSheet(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: c.plum.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: c.plum.withValues(alpha: 0.35)),
                ),
                child: Icon(Icons.wallpaper_rounded, color: c.plum, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Auto Wallpaper Engine',
                      style: AppTheme.editorialDisplay(context, size: 17),
                    ),
                    Text(
                      _wallpaperEnabled
                          ? (_wallpaperMode == 'day_wise'
                              ? 'Active • Day-wise Mon–Sun'
                              : (_wallpaperSource == 'folder'
                                  ? 'Active • Folder shuffle ($_wallpaperCount images)'
                                  : 'Active • Gallery shuffle ($_wallpaperCount images)'))
                          : 'Rotation paused — configure Home or Lock screens',
                      style: TextStyle(fontSize: 12, color: _wallpaperEnabled ? c.plum : c.textSecondary),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: c.ink,
                    side: BorderSide(color: c.rule),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    padding: const EdgeInsets.symmetric(vertical: 11),
                  ),
                  onPressed: () async {
                    final ok = await NativeBridge.applyWallpaperNow();
                    await SmartModeController.recordToolUsage('Wallpaper Shuffle');
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(ok ? 'Wallpaper updated.' : 'Add images first.')),
                      );
                    }
                  },
                  icon: const Icon(Icons.shuffle_rounded, size: 17),
                  label: const Text('Shuffle Now', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: c.plum,
                    foregroundColor: isLight ? Colors.white : const Color(0xFF1A1228),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    padding: const EdgeInsets.symmetric(vertical: 11),
                  ),
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const WallpaperScreen()),
                  ).then((_) => _loadToolsState()),
                  icon: const Icon(Icons.tune_rounded, size: 17),
                  label: const Text('Configure', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Divider(height: 1, color: c.rule),
          const SizedBox(height: 6),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            secondary: Icon(Icons.brightness_4_outlined, color: c.plum, size: 20),
            title: Text(
              'Extra Dim Screen Filter',
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: c.ink),
            ),
            subtitle: Text(
              _extraDimEnabled
                  ? 'Attenuation at ${(_extraDimOpacity * 100).round()}% for dark rooms'
                  : 'Lower display output below Android hardware floor',
              style: TextStyle(fontSize: 11.5, color: c.textSecondary),
            ),
            value: _extraDimEnabled,
            onChanged: (v) async {
              setState(() => _extraDimEnabled = v);
              await NativeBridge.setExtraDim(
                enable: v,
                opacity: _extraDimOpacity,
                warmth: _extraDimWarmth,
              );
              await SmartModeController.recordToolUsage('Extra Dim');
            },
          ),
          Row(
            children: [
              Text('Filter Strength', style: TextStyle(fontSize: 12, color: c.textSecondary)),
              const SizedBox(width: 10),
              Expanded(
                child: Slider(
                  value: _extraDimOpacity.clamp(0.1, 0.7),
                  min: 0.1,
                  max: 0.7,
                  divisions: 12,
                  activeColor: c.plum,
                  onChanged: (v) => setState(() => _extraDimOpacity = v),
                  onChangeEnd: (v) {
                    NativeBridge.setExtraDim(
                      enable: _extraDimEnabled,
                      opacity: v,
                      warmth: _extraDimWarmth,
                    );
                  },
                ),
              ),
              Text(
                '${(_extraDimOpacity * 100).round()}%',
                style: AppTheme.monoReadout(context, size: 12, weight: FontWeight.w700, color: c.plum),
              ),
            ],
          ),
          Row(
            children: [
              Text('Warm Tint', style: TextStyle(fontSize: 12, color: c.textSecondary)),
              const SizedBox(width: 10),
              Expanded(
                child: Slider(
                  value: _extraDimWarmth.clamp(0.0, 1.0),
                  min: 0.0,
                  max: 1.0,
                  divisions: 10,
                  activeColor: c.ochre,
                  onChanged: (v) => setState(() => _extraDimWarmth = v),
                  onChangeEnd: (v) {
                    NativeBridge.setExtraDim(
                      enable: _extraDimEnabled,
                      opacity: _extraDimOpacity,
                      warmth: v,
                    );
                  },
                ),
              ),
              Text(
                _extraDimWarmth < 0.1
                    ? 'Neutral'
                    : '${(_extraDimWarmth * 100).round()}%',
                style: AppTheme.monoReadout(context, size: 11.5, weight: FontWeight.w700, color: c.ochre),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDiagnosticsAndMotionSection(ModeMintColors c) {
    final totalRam = ((_diag['ramTotalMb'] ?? _diag['totalRamMb']) as num?)?.toInt() ?? 0;
    final availRam = ((_diag['ramAvailMb'] ?? _diag['availRamMb']) as num?)?.toInt() ?? 0;
    final usedRam = (_diag['ramUsedMb'] as num?)?.toInt() ?? (totalRam - availRam).clamp(0, totalRam);
    final ramPct = (((_diag['ramPercent'] ?? _diag['ramUsedPercent']) as num?) ?? 0) / 100.0;
    final totalStorage = _diag['storageTotalGb'] ?? _diag['totalStorageGb'] ?? '0';
    final freeStorage = _diag['storageFreeGb'] ?? _diag['freeStorageGb'] ?? '0';
    final storagePct = (((_diag['storagePercent'] ?? _diag['storageUsedPercent']) as num?) ?? 0) / 100.0;

    return StudioSheet(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _metricRow(
            c,
            label: 'RAM Memory',
            value: '$usedRam / $totalRam MB',
            progress: ramPct.clamp(0.0, 1.0),
            color: c.cobalt,
          ),
          const SizedBox(height: 12),
          _metricRow(
            c,
            label: 'Internal Storage',
            value: '$freeStorage GB free of $totalStorage GB',
            progress: storagePct.clamp(0.0, 1.0),
            color: c.sage,
          ),
          const SizedBox(height: 14),
          Divider(height: 1, color: c.rule),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _specPill(c, 'MODEL', '${_diag['brand'] ?? ''} ${_diag['model'] ?? 'Android'}'.trim()),
              _specPill(c, 'OS', 'Android ${_diag['androidVersion'] ?? ''}'),
              _specPill(c, 'DISPLAY', '${_diag['refreshRate'] ?? 60} Hz'),
              _specPill(c, 'UPTIME', '${_diag['uptime'] ?? '--'}'),
            ],
          ),
          const SizedBox(height: 14),
          Divider(height: 1, color: c.rule),
          const SizedBox(height: 12),
          Text('DOUBLE-SHAKE GESTURE', style: AppTheme.studioLabel(context, size: 10, color: c.textMuted)),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: c.well,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: c.rule),
            ),
            child: Row(
              children: [
                _shakeKey(c, 'none', 'Off'),
                _shakeKey(c, 'torch', 'Flashlight'),
                _shakeKey(c, 'lock', 'Lock Screen'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _shakeKey(ModeMintColors c, String key, String label) {
    final selected = _shakeAction == key;
    return Expanded(
      child: GestureDetector(
        onTap: () async {
          setState(() => _shakeAction = key);
          await NativeBridge.setShakeAction(key);
          await SmartModeController.recordToolUsage('Shake Gesture');
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: selected ? c.surface : Colors.transparent,
            borderRadius: BorderRadius.circular(7),
            border: selected ? Border.all(color: c.rule) : null,
          ),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                color: selected ? c.cobalt : c.textSecondary,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _metricRow(
    ModeMintColors c, {
    required String label,
    required String value,
    required double progress,
    required Color color,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: c.ink)),
            Text(value, style: AppTheme.monoReadout(context, size: 11.5, color: c.textSecondary)),
          ],
        ),
        const SizedBox(height: 6),
        StudioMeterBar(progress: progress, color: color, height: 6),
      ],
    );
  }

  Widget _specPill(ModeMintColors c, String k, String v) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: c.well,
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: c.rule),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(k, style: AppTheme.studioLabel(context, size: 9, color: c.textMuted)),
          const SizedBox(height: 1),
          Text(v, style: AppTheme.monoReadout(context, size: 11.5, weight: FontWeight.w700, color: c.ink)),
        ],
      ),
    );
  }
}
