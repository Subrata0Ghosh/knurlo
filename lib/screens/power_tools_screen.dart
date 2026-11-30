import 'dart:async';
import 'package:flutter/material.dart';
import '../services/native_bridge.dart';
import '../theme/app_theme.dart';

class PowerToolsScreen extends StatefulWidget {
  const PowerToolsScreen({super.key});

  @override
  State<PowerToolsScreen> createState() => _PowerToolsScreenState();
}

class _PowerToolsScreenState extends State<PowerToolsScreen> {
  bool _isLoading = true;
  Map<String, dynamic> _diagnostics = {};
  Map<String, dynamic> _volumes = {};
  Map<String, dynamic> _batteryInfo = {'level': 100, 'isCharging': false, 'temperature': 25.0};
  bool _extraDimEnabled = false;
  double _extraDimOpacity = 0.35;
  String _shakeAction = 'none';
  bool _isTorchOn = false;
  bool _isScreenAwake = false;
  int _ringerMode = 2;

  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    _loadAllData();
    _refreshTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (mounted) _refreshDynamicData();
    });
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadAllData() async {
    final diag = await NativeBridge.getSystemDiagnostics();
    final vols = await NativeBridge.getMultiStreamVolumes();
    final dim = await NativeBridge.getExtraDimSettings();
    final shake = await NativeBridge.getShakeAction();
    final ringer = await NativeBridge.getRingerMode();
    final battery = await NativeBridge.getBatteryInfo();

    if (mounted) {
      setState(() {
        _diagnostics = diag;
        _volumes = vols;
        _batteryInfo = battery;
        _extraDimEnabled = (dim['enabled'] as bool?) ?? false;
        _extraDimOpacity = ((dim['opacity'] as num?) ?? 0.35).toDouble();
        _shakeAction = shake;
        _ringerMode = ringer;
        _isLoading = false;
      });
    }
  }

  Future<void> _refreshDynamicData() async {
    final diag = await NativeBridge.getSystemDiagnostics();
    final vols = await NativeBridge.getMultiStreamVolumes();
    final battery = await NativeBridge.getBatteryInfo();
    final ringer = await NativeBridge.getRingerMode();
    if (mounted) {
      setState(() {
        _diagnostics = diag;
        _volumes = vols;
        _batteryInfo = battery;
        _ringerMode = ringer;
      });
    }
  }

  Future<void> _setStreamVolume(String stream, int volume) async {
    await NativeBridge.setSpecificStreamVolume(stream, volume);
    final vols = await NativeBridge.getMultiStreamVolumes();
    if (mounted) setState(() => _volumes = vols);
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator(color: AppTheme.primaryVolume)),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Tools & Diagnostics'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: AppTheme.textSecondary),
            onPressed: _loadAllData,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadAllData,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 30),
          children: [
            _buildQuickUtilitiesCard(),
            const SizedBox(height: 14),
            _buildExtraDimCard(),
            const SizedBox(height: 14),
            _buildMultiStreamVolumeCard(),
            const SizedBox(height: 14),
            _buildMotionGesturesCard(),
            const SizedBox(height: 14),
            _buildDeviceDiagnosticsCard(),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickUtilitiesCard() {
    final batteryPct = _batteryInfo['level'] as int? ?? 100;
    final isCharging = _batteryInfo['isCharging'] as bool? ?? false;
    final batteryTemp = _batteryInfo['temperature'] as double? ?? 25.0;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: AppTheme.cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('Essential Utilities',
                  style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: AppTheme.textPrimary)),
              const Spacer(),
              Icon(
                isCharging ? Icons.battery_charging_full_rounded : Icons.battery_std_rounded,
                size: 16,
                color: isCharging ? AppTheme.accentSuccess : AppTheme.primaryVolume,
              ),
              const SizedBox(width: 4),
              Text('$batteryPct% • ${batteryTemp.toStringAsFixed(1)}°C',
                  style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary)),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _toggleTile(
                  icon: _isTorchOn ? Icons.flashlight_on_rounded : Icons.flashlight_off_rounded,
                  title: 'Torch',
                  subtitle: _isTorchOn ? 'ON' : 'OFF',
                  isActive: _isTorchOn,
                  activeColor: AppTheme.accentWarning,
                  onTap: () async {
                    final res = await NativeBridge.toggleTorch(!_isTorchOn);
                    setState(() => _isTorchOn = res);
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _toggleTile(
                  icon: Icons.coffee_rounded,
                  title: 'Keep Awake',
                  subtitle: _isScreenAwake ? 'Active' : 'Off',
                  isActive: _isScreenAwake,
                  activeColor: AppTheme.accentSuccess,
                  onTap: () async {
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
            decoration: BoxDecoration(
              color: AppTheme.surfaceElevated.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _ringerChip('Normal', Icons.notifications_active_rounded, 2),
                _ringerChip('Vibrate', Icons.vibration_rounded, 1),
                _ringerChip('Silent', Icons.notifications_off_rounded, 0),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _ringerChip(String label, IconData icon, int mode) {
    final selected = _ringerMode == mode;
    return GestureDetector(
      onTap: () async {
        final ok = await NativeBridge.setRingerMode(mode);
        if (ok) {
          setState(() => _ringerMode = mode);
        } else if (mounted && mode == 0) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text('Grant Do Not Disturb access for Silent mode'),
              action: SnackBarAction(
                label: 'Grant',
                onPressed: NativeBridge.openDndSettings,
              ),
            ),
          );
        }
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? AppTheme.primaryVolume.withValues(alpha: 0.18) : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: selected ? Border.all(color: AppTheme.primaryVolume) : null,
        ),
        child: Row(
          children: [
            Icon(icon, size: 15, color: selected ? AppTheme.primaryVolume : AppTheme.textSecondary),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? AppTheme.primaryVolume : AppTheme.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildExtraDimCard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: AppTheme.cardDecoration(
        borderColor: _extraDimEnabled ? AppTheme.primaryVolume.withValues(alpha: 0.45) : AppTheme.border,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.nightlight_round, color: AppTheme.primaryVolume, size: 22),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Extra Dim Filter',
                        style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: AppTheme.textPrimary)),
                    Text('Auto-disables inside PhonePe/Paytm for security',
                        style: TextStyle(fontSize: 11.5, color: AppTheme.textSecondary)),
                  ],
                ),
              ),
              Switch(
                value: _extraDimEnabled,
                onChanged: (v) async {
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
                const Text('Dim Intensity', style: TextStyle(fontSize: 12.5, color: AppTheme.textSecondary)),
                Text('${(_extraDimOpacity * 100).toInt()}%',
                    style: const TextStyle(fontWeight: FontWeight.w700, color: AppTheme.primaryVolume)),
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

  Widget _buildMultiStreamVolumeCard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: AppTheme.cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.tune_rounded, color: AppTheme.accentSuccess, size: 20),
              SizedBox(width: 8),
              Text('Volume Channels',
                  style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: AppTheme.textPrimary)),
            ],
          ),
          const SizedBox(height: 12),
          _volumeRow('Media', Icons.music_note_rounded, 'media', AppTheme.primaryVolume),
          _volumeRow('Ring', Icons.notifications_active_rounded, 'ring', AppTheme.accentSuccess),
          _volumeRow('Alarm', Icons.alarm_rounded, 'alarm', AppTheme.accentWarning),
          _volumeRow('Alerts', Icons.chat_bubble_outline_rounded, 'notification', Colors.purpleAccent),
        ],
      ),
    );
  }

  Widget _volumeRow(String label, IconData icon, String key, Color color) {
    final data = (_volumes[key] as Map?) ?? {};
    final current = (data['current'] as int?) ?? 5;
    final max = (data['max'] as int?) ?? 15;
    final isMuted = (data['isMuted'] as bool?) ?? false;

    return Row(
      children: [
        Icon(icon, color: isMuted ? AppTheme.textMuted : color, size: 18),
        const SizedBox(width: 8),
        SizedBox(
          width: 56,
          child: Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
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
              color: isMuted ? AppTheme.primaryPower : AppTheme.textPrimary,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMotionGesturesCard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: AppTheme.cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.vibration_rounded, color: AppTheme.accentWarning, size: 20),
              SizedBox(width: 8),
              Text('Double-Shake Gesture',
                  style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: AppTheme.textPrimary)),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _shakeChip('Off', 'none', Icons.block_rounded),
              const SizedBox(width: 8),
              _shakeChip('Torch', 'torch', Icons.flashlight_on_rounded),
              const SizedBox(width: 8),
              _shakeChip('Lock', 'lock', Icons.screen_lock_portrait_rounded),
            ],
          ),
        ],
      ),
    );
  }

  Widget _shakeChip(String label, String action, IconData icon) {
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
            color: selected ? AppTheme.accentWarning.withValues(alpha: 0.18) : AppTheme.surfaceElevated,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: selected ? AppTheme.accentWarning : AppTheme.border),
          ),
          child: Column(
            children: [
              Icon(icon, size: 18, color: selected ? AppTheme.accentWarning : AppTheme.textSecondary),
              const SizedBox(height: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? AppTheme.accentWarning : AppTheme.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDeviceDiagnosticsCard() {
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

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: AppTheme.cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.memory_rounded, color: AppTheme.primaryVolume, size: 20),
              const SizedBox(width: 8),
              const Text('Device Diagnostics',
                  style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: AppTheme.textPrimary)),
              const Spacer(),
              Text('Android $osVer',
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppTheme.accentSuccess)),
            ],
          ),
          const SizedBox(height: 14),
          _metricBar('RAM', '$ramUsed / $ramTotal MB ($ramPercent%)', ramPercent / 100.0, AppTheme.primaryVolume),
          const SizedBox(height: 12),
          _metricBar('Storage', '$storageUsed / $storageTotal GB ($storagePercent%)', storagePercent / 100.0,
              AppTheme.accentSuccess),
          const SizedBox(height: 14),
          Text('$brand $model • $refreshRate Hz • Uptime $uptime',
              style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary)),
        ],
      ),
    );
  }

  Widget _metricBar(String title, String value, double pct, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(title, style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary)),
            Text(value, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.textPrimary)),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(5),
          child: LinearProgressIndicator(
            value: pct.clamp(0.0, 1.0),
            minHeight: 6,
            backgroundColor: AppTheme.surfaceElevated,
            color: color,
          ),
        ),
      ],
    );
  }

  Widget _toggleTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool isActive,
    required Color activeColor,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: isActive ? activeColor.withValues(alpha: 0.16) : AppTheme.surfaceElevated,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: isActive ? activeColor : AppTheme.border),
        ),
        child: Row(
          children: [
            Icon(icon, color: isActive ? activeColor : AppTheme.textSecondary, size: 20),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                Text(subtitle,
                    style: TextStyle(fontSize: 11, color: isActive ? activeColor : AppTheme.textSecondary)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
