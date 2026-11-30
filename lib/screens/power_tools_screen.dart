import 'package:flutter/material.dart';
import '../config/app_branding.dart';
import '../models/smart_mode.dart';
import '../services/native_bridge.dart';
import '../theme/app_theme.dart';
import '../widgets/modemint_components.dart';
import 'permission_centre_screen.dart';
import 'settings_screen.dart';
import 'wallpaper_screen.dart';

class PowerToolsScreen extends StatefulWidget {
  final ThemeController? themeController;

  const PowerToolsScreen({super.key, this.themeController});

  @override
  State<PowerToolsScreen> createState() => _PowerToolsScreenState();
}

class _PowerToolsScreenState extends State<PowerToolsScreen> with WidgetsBindingObserver {
  bool _isLoading = true;
  Map<String, dynamic> _diagnostics = {};
  Map<String, dynamic> _volumes = {};
  Map<String, dynamic> _batteryInfo = {'level': 100, 'isCharging': false, 'temperature': 25.0};
  Map<String, dynamic> _wallpaperCfg = {};
  bool _chargingAlertEnabled = false;
  int _chargingAlertTarget = 90;
  bool _extraDimEnabled = false;
  double _extraDimOpacity = 0.35;
  String _shakeAction = 'none';
  bool _isTorchOn = false;
  bool _isScreenAwake = false;
  int _ringerMode = 2;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadAllData();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _loadAllData();
    }
  }

  Future<void> _loadAllData() async {
    try {
      final diag = await NativeBridge.getSystemDiagnostics();
      final vols = await NativeBridge.getMultiStreamVolumes();
      final dim = await NativeBridge.getExtraDimSettings();
      final shake = await NativeBridge.getShakeAction();
      final ringer = await NativeBridge.getRingerMode();
      final battery = await NativeBridge.getBatteryInfo();
      final wp = await NativeBridge.getWallpaperConfig();
      final charging = await NativeBridge.getChargingAlertConfig();

      if (mounted) {
        setState(() {
          _diagnostics = diag;
          _volumes = vols;
          _batteryInfo = battery;
          _wallpaperCfg = wp;
          _chargingAlertEnabled = (charging['enabled'] as bool?) ?? false;
          _chargingAlertTarget = (charging['targetLevel'] as int?) ?? 90;
          _extraDimEnabled = (dim['enabled'] as bool?) ?? false;
          _extraDimOpacity = ((dim['opacity'] as num?) ?? 0.35).toDouble();
          _shakeAction = shake;
          _ringerMode = ringer;
        });
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _setStreamVolume(String stream, int volume) async {
    await NativeBridge.setSpecificStreamVolume(stream, volume);
    final vols = await NativeBridge.getMultiStreamVolumes();
    if (mounted) setState(() => _volumes = vols);
  }

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    if (_isLoading) {
      return Scaffold(
        body: Center(child: CircularProgressIndicator(color: c.mint)),
      );
    }

    return Scaffold(
      appBar: ModeMintAppBar(
        title: 'Tools',
        subtitle: 'Battery, wallpaper, audio & diagnostics',
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: Icon(Icons.refresh_rounded, color: c.textSecondary),
            onPressed: _loadAllData,
          ),
          if (widget.themeController != null)
            IconButton(
              tooltip: 'Settings',
              icon: Icon(Icons.settings_outlined, color: c.textSecondary),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => SettingsScreen(themeController: widget.themeController!)),
              ).then((_) => _loadAllData()),
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadAllData,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            const SectionHeader(title: 'Device Utilities'),
            const SizedBox(height: 10),
            _buildBatteryAndChargingCard(c),
            const SizedBox(height: 14),
            _buildQuickUtilitiesCard(c),
            const SizedBox(height: 14),
            _buildMultiStreamVolumeCard(c),
            const SizedBox(height: 14),
            _buildDeviceDiagnosticsCard(c),
            const SizedBox(height: 20),
            const SectionHeader(title: 'Display'),
            const SizedBox(height: 10),
            _buildWallpaperCard(c),
            const SizedBox(height: 14),
            _buildExtraDimCard(c),
            const SizedBox(height: 20),
            const SectionHeader(title: 'Automation'),
            const SizedBox(height: 10),
            _buildMotionGesturesCard(c),
          ],
        ),
      ),
    );
  }

  Widget _buildBatteryAndChargingCard(ModeMintColors c) {
    final pct = (_batteryInfo['level'] as int?) ?? 100;
    final isCharging = (_batteryInfo['isCharging'] as bool?) ?? false;
    final temp = ((_batteryInfo['temperature'] as num?) ?? 25.0).toDouble();
    final voltageMv = (_batteryInfo['voltageMv'] as int?) ?? 0;
    final plugged = (_batteryInfo['pluggedType'] as String?) ?? (isCharging ? 'Charging' : 'On Battery');
    final health = (_batteryInfo['health'] as String?) ?? 'Good';

    return DashboardCard(
      borderColor: isCharging ? c.mint.withValues(alpha: 0.45) : c.border,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isCharging ? Icons.battery_charging_full_rounded : Icons.battery_std_rounded,
                color: isCharging ? c.mint : c.teal,
                size: 24,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Battery & Charging',
                        style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: c.textPrimary)),
                    Text('$plugged • Health: $health', style: TextStyle(fontSize: 12, color: c.textSecondary)),
                  ],
                ),
              ),
              Text('$pct%', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: isCharging ? c.mint : c.textPrimary)),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _telemetryChip(c, 'Temp', '${temp.toStringAsFixed(1)}°C'),
              const SizedBox(width: 8),
              _telemetryChip(c, 'Voltage', voltageMv > 0 ? '${(voltageMv / 1000).toStringAsFixed(2)}V' : '—'),
              const SizedBox(width: 8),
              _telemetryChip(c, 'Alert', _chargingAlertEnabled ? '$_chargingAlertTarget%' : 'Off'),
            ],
          ),
          const SizedBox(height: 10),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: Text('Charging Target Notification ($_chargingAlertTarget%)',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: c.textPrimary)),
            subtitle: Text('Notifies while ${AppBranding.appName} service runs (alerts only; cannot cut hardware power)', style: TextStyle(fontSize: 11.5, color: c.textSecondary)),
            value: _chargingAlertEnabled,
            onChanged: (v) async {
              setState(() => _chargingAlertEnabled = v);
              await NativeBridge.saveChargingAlertConfig(enabled: v, targetLevel: _chargingAlertTarget);
            },
          ),
          if (!isCharging && pct <= 20)
            Container(
              margin: const EdgeInsets.only(top: 6),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: c.warning.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: c.warning.withValues(alpha: 0.45)),
              ),
              child: Row(
                children: [
                  Icon(Icons.battery_alert_rounded, color: c.warning, size: 17),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Low battery ($pct%): Connect a charger soon.',
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: c.warning),
                    ),
                  ),
                ],
              ),
            ),
          if (temp >= 42.0)
            Container(
              margin: const EdgeInsets.only(top: 6),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: c.danger.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: c.danger.withValues(alpha: 0.45)),
              ),
              child: Row(
                children: [
                  Icon(Icons.thermostat_rounded, color: c.danger, size: 17),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Elevated battery temperature (${temp.toStringAsFixed(1)}°C). Pause fast charging or heavy apps if warm.',
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: c.danger),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _telemetryChip(ModeMintColors c, String label, String value) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(color: c.surfaceElevated, borderRadius: BorderRadius.circular(10)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: TextStyle(fontSize: 10.5, color: c.textSecondary)),
            const SizedBox(height: 2),
            Text(value, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: c.textPrimary)),
          ],
        ),
      ),
    );
  }

  Widget _buildWallpaperCard(ModeMintColors c) {
    final enabled = (_wallpaperCfg['enabled'] as bool?) ?? false;
    final mode = (_wallpaperCfg['mode'] as String?) ?? 'shuffle';
    final source = (_wallpaperCfg['source'] as String?) ?? 'gallery';
    final galleryCount = ((_wallpaperCfg['galleryUris'] as List?) ?? []).length;
    final folderCount = (_wallpaperCfg['folderImageCount'] as int?) ?? 0;

    final subtitle = mode == 'day_wise'
        ? 'Day-wise schedule (Mon–Sun)'
        : source == 'folder'
            ? 'Folder shuffle ($folderCount images)'
            : 'Gallery shuffle ($galleryCount images)';

    return DashboardCard(
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const WallpaperScreen())).then((_) => _loadAllData()),
      borderColor: enabled ? c.teal.withValues(alpha: 0.45) : c.border,
      child: Column(
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: (enabled ? c.teal : c.textSecondary).withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(Icons.wallpaper_rounded, color: enabled ? c.teal : c.textSecondary, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Wallpaper Manager',
                        style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: c.textPrimary)),
                    Text('${enabled ? "Active" : "Paused"} • $subtitle',
                        style: TextStyle(fontSize: 12, color: c.textSecondary)),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: c.textSecondary),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: c.mint,
                    side: BorderSide(color: c.mint.withValues(alpha: 0.4)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  icon: const Icon(Icons.auto_awesome_rounded, size: 17),
                  label: const Text('Shuffle Now', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                  onPressed: () async {
                    await SmartModeController.recordToolUsage('Wallpaper');
                    final ok = await NativeBridge.applyWallpaperNow();
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(ok ? 'Wallpaper updated.' : 'Add images or a folder in Wallpaper Manager first.')),
                      );
                    }
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.tonal(
                  style: FilledButton.styleFrom(
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const WallpaperScreen()))
                      .then((_) => _loadAllData()),
                  child: const Text('Configure', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildQuickUtilitiesCard(ModeMintColors c) {
    return DashboardCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Quick Utilities', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: c.textPrimary)),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: QuickActionButton(
                  icon: _isTorchOn ? Icons.flashlight_on_rounded : Icons.flashlight_off_rounded,
                  label: _isTorchOn ? 'Torch ON' : 'Torch OFF',
                  accentColor: c.warning,
                  isActive: _isTorchOn,
                  onTap: () async {
                    await SmartModeController.recordToolUsage('Flashlight');
                    final res = await NativeBridge.toggleTorch(!_isTorchOn);
                    setState(() => _isTorchOn = res);
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: QuickActionButton(
                  icon: Icons.coffee_rounded,
                  label: _isScreenAwake ? 'Awake ON' : 'Keep Awake',
                  accentColor: c.mint,
                  isActive: _isScreenAwake,
                  onTap: () async {
                    await SmartModeController.recordToolUsage('Keep Awake');
                    final next = !_isScreenAwake;
                    await NativeBridge.setKeepScreenOn(next);
                    setState(() => _isScreenAwake = next);
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: BoxDecoration(color: c.surfaceElevated, borderRadius: BorderRadius.circular(14)),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _ringerChip(c, 'Normal', Icons.notifications_active_rounded, 2),
                _ringerChip(c, 'Vibrate', Icons.vibration_rounded, 1),
                _ringerChip(c, 'Silent', Icons.notifications_off_rounded, 0),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _ringerChip(ModeMintColors c, String label, IconData icon, int mode) {
    final selected = _ringerMode == mode;
    return GestureDetector(
      onTap: () async {
        final ok = await NativeBridge.setRingerMode(mode);
        if (ok) {
          await SmartModeController.recordToolUsage('Ringer: $label');
          setState(() => _ringerMode = mode);
        } else if (mounted && mode == 0) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text('Grant Do Not Disturb access for Silent mode'),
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
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? c.mint.withValues(alpha: 0.16) : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: selected ? Border.all(color: c.mint) : null,
        ),
        child: Row(
          children: [
            Icon(icon, size: 15, color: selected ? c.mint : c.textSecondary),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? c.mint : c.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildExtraDimCard(ModeMintColors c) {
    return DashboardCard(
      borderColor: _extraDimEnabled ? c.teal.withValues(alpha: 0.45) : c.border,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.nightlight_round, color: c.teal, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Extra Dim Filter',
                        style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: c.textPrimary)),
                    Text('Auto-disables inside payment apps for security',
                        style: TextStyle(fontSize: 11.5, color: c.textSecondary)),
                  ],
                ),
              ),
              Switch(
                value: _extraDimEnabled,
                onChanged: (v) async {
                  await SmartModeController.recordToolUsage('Extra Dim');
                  setState(() => _extraDimEnabled = v);
                  await NativeBridge.setExtraDim(enable: v, opacity: _extraDimOpacity);
                },
              ),
            ],
          ),
          if (_extraDimEnabled) ...[
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Dim Intensity', style: TextStyle(fontSize: 12.5, color: c.textSecondary)),
                Text('${(_extraDimOpacity * 100).toInt()}%',
                    style: TextStyle(fontWeight: FontWeight.w700, color: c.teal)),
              ],
            ),
            Slider(
              value: _extraDimOpacity.clamp(0.10, 0.70),
              min: 0.10,
              max: 0.70,
              divisions: 12,
              onChanged: (v) async {
                setState(() => _extraDimOpacity = v);
                await NativeBridge.setExtraDim(enable: true, opacity: v);
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMultiStreamVolumeCard(ModeMintColors c) {
    return DashboardCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.tune_rounded, color: c.mint, size: 20),
              const SizedBox(width: 8),
              Text('Volume Channels',
                  style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: c.textPrimary)),
            ],
          ),
          const SizedBox(height: 12),
          _volumeRow(c, 'Media', Icons.music_note_rounded, 'media', c.mint),
          _volumeRow(c, 'Ring', Icons.notifications_active_rounded, 'ring', c.teal),
          _volumeRow(c, 'Alarm', Icons.alarm_rounded, 'alarm', c.warning),
          _volumeRow(c, 'Alerts', Icons.chat_bubble_outline_rounded, 'notification', c.teal),
        ],
      ),
    );
  }

  Widget _volumeRow(ModeMintColors c, String label, IconData icon, String key, Color color) {
    final data = (_volumes[key] as Map?) ?? {};
    final current = (data['current'] as int?) ?? 5;
    final max = (data['max'] as int?) ?? 15;
    final isMuted = (data['isMuted'] as bool?) ?? false;

    return Row(
      children: [
        Icon(icon, color: isMuted ? c.textMuted : color, size: 18),
        const SizedBox(width: 8),
        SizedBox(
          width: 56,
          child: Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: c.textPrimary)),
        ),
        Expanded(
          child: Slider(
            value: current.toDouble().clamp(0.0, max.toDouble()),
            min: 0,
            max: max.toDouble(),
            divisions: max > 0 ? max : 15,
            activeColor: color,
            onChanged: (v) => _setStreamVolume(key, v.toInt()),
          ),
        ),
        SizedBox(
          width: 28,
          child: Text(
            isMuted ? '0' : '$current',
            textAlign: TextAlign.end,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: isMuted ? c.danger : c.textPrimary,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMotionGesturesCard(ModeMintColors c) {
    return DashboardCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.vibration_rounded, color: c.warning, size: 20),
              const SizedBox(width: 8),
              Text('Double-Shake Gesture',
                  style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: c.textPrimary)),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _shakeChip(c, 'Off', 'none', Icons.block_rounded),
              const SizedBox(width: 8),
              _shakeChip(c, 'Torch', 'torch', Icons.flashlight_on_rounded),
              const SizedBox(width: 8),
              _shakeChip(c, 'Lock', 'lock', Icons.screen_lock_portrait_rounded),
            ],
          ),
        ],
      ),
    );
  }

  Widget _shakeChip(ModeMintColors c, String label, String action, IconData icon) {
    final selected = _shakeAction == action;
    return Expanded(
      child: InkWell(
        onTap: () async {
          setState(() => _shakeAction = action);
          await NativeBridge.setShakeAction(action);
        },
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: selected ? c.warning.withValues(alpha: 0.16) : c.surfaceElevated,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: selected ? c.warning : c.border),
          ),
          child: Column(
            children: [
              Icon(icon, size: 18, color: selected ? c.warning : c.textSecondary),
              const SizedBox(height: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? c.warning : c.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDeviceDiagnosticsCard(ModeMintColors c) {
    final ramUsed = (_diagnostics['ramUsedMb'] as int?) ?? 0;
    final ramTotal = (_diagnostics['ramTotalMb'] as int?) ?? 4000;
    final ramPercent = (_diagnostics['ramPercent'] as int?) ?? 0;
    final storageUsed = (_diagnostics['storageUsedGb'] as String?) ?? '0';
    final storageTotal = (_diagnostics['storageTotalGb'] as String?) ?? '0';
    final storagePercent = (_diagnostics['storagePercent'] as int?) ?? 0;
    final model = (_diagnostics['model'] as String?) ?? 'Android';
    final brand = (_diagnostics['brand'] as String?) ?? '';
    final osVer = (_diagnostics['androidVersion'] as String?) ?? '';
    final refreshRate = (_diagnostics['refreshRate'] as int?) ?? 60;
    final uptime = (_diagnostics['uptime'] as String?) ?? '0h 0m';

    return DashboardCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.memory_rounded, color: c.mint, size: 20),
              const SizedBox(width: 8),
              Text('Device Diagnostics',
                  style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: c.textPrimary)),
              const Spacer(),
              Text('Android $osVer', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: c.mint)),
            ],
          ),
          const SizedBox(height: 14),
          _metricBar(c, 'RAM', '$ramUsed / $ramTotal MB ($ramPercent%)', ramPercent / 100.0, c.mint),
          const SizedBox(height: 12),
          _metricBar(c, 'Storage', '$storageUsed / $storageTotal GB ($storagePercent%)', storagePercent / 100.0, c.teal),
          const SizedBox(height: 14),
          Text('$brand $model • $refreshRate Hz • Uptime $uptime',
              style: TextStyle(fontSize: 12, color: c.textSecondary)),
        ],
      ),
    );
  }

  Widget _metricBar(ModeMintColors c, String title, String value, double pct, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(title, style: TextStyle(fontSize: 12, color: c.textSecondary)),
            Text(value, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: c.textPrimary)),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(5),
          child: LinearProgressIndicator(
            value: pct.clamp(0.0, 1.0),
            minHeight: 6,
            backgroundColor: c.surfaceElevated,
            color: color,
          ),
        ),
      ],
    );
  }
}
