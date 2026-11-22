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
  bool _extraDimEnabled = false;
  double _extraDimOpacity = 0.35;
  String _shakeAction = 'none'; // 'none', 'torch', 'lock'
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

    if (mounted) {
      setState(() {
        _diagnostics = diag;
        _volumes = vols;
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
    if (mounted) {
      setState(() {
        _diagnostics = diag;
        _volumes = vols;
      });
    }
  }

  Future<void> _toggleExtraDim(bool enable) async {
    setState(() => _extraDimEnabled = enable);
    await NativeBridge.setExtraDim(enable: enable, opacity: _extraDimOpacity);
  }

  Future<void> _setExtraDimOpacity(double value) async {
    setState(() => _extraDimOpacity = value);
    if (_extraDimEnabled) {
      await NativeBridge.setExtraDim(enable: true, opacity: value);
    }
  }

  Future<void> _setShakeAction(String action) async {
    setState(() => _shakeAction = action);
    await NativeBridge.setShakeAction(action);
  }

  Future<void> _setStreamVolume(String stream, int volume) async {
    await NativeBridge.setSpecificStreamVolume(stream, volume);
    final vols = await NativeBridge.getMultiStreamVolumes();
    if (mounted) {
      setState(() => _volumes = vols);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator(color: AppTheme.accentPrimary)),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Android Power Tools & Diagnostics'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loadAllData,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadAllData,
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          children: [
            _buildExtraDimCard(),
            const SizedBox(height: 18),
            _buildMultiStreamVolumeCard(),
            const SizedBox(height: 18),
            _buildMotionGesturesCard(),
            const SizedBox(height: 18),
            _buildDeviceDiagnosticsCard(),
            const SizedBox(height: 18),
            _buildQuickTogglesCard(),
            const SizedBox(height: 30),
          ],
        ),
      ),
    );
  }

  // --- 1. Extra Dim / Night Screen Filter ---
  Widget _buildExtraDimCard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.cardBackground,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: _extraDimEnabled ? AppTheme.accentPrimary.withValues(alpha: 0.5) : AppTheme.divider,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.accentPrimary.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.nightlight_round, color: AppTheme.accentPrimary, size: 24),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Extra Dim Screen Filter',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                    ),
                    Text(
                      'Lowers brightness below hardware limit for night reading',
                      style: TextStyle(fontSize: 12, color: AppTheme.textSecondary.withValues(alpha: 0.8)),
                    ),
                  ],
                ),
              ),
              Switch(
                value: _extraDimEnabled,
                activeThumbColor: AppTheme.accentPrimary,
                onChanged: _toggleExtraDim,
              ),
            ],
          ),
          if (_extraDimEnabled) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                const Text('Dim Intensity:', style: TextStyle(fontSize: 13, color: AppTheme.textSecondary)),
                const Spacer(),
                Text(
                  '${(_extraDimOpacity * 100).toInt()}%',
                  style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.accentPrimary),
                ),
              ],
            ),
            Slider(
              value: _extraDimOpacity,
              min: 0.10,
              max: 0.70,
              divisions: 12,
              activeColor: AppTheme.accentPrimary,
              inactiveColor: AppTheme.surface,
              onChanged: _setExtraDimOpacity,
            ),
          ],
        ],
      ),
    );
  }

  // --- 2. Multi-Stream Volume Center ---
  Widget _buildMultiStreamVolumeCard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.cardBackground,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.tune_rounded, color: AppTheme.accentSuccess, size: 22),
              SizedBox(width: 10),
              Text(
                'Multi-Channel Volume Mixer',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Adjust separate volume channels without physical volume rockers',
            style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
          ),
          const SizedBox(height: 16),
          _buildVolumeRow(
            label: 'Media / Music',
            icon: Icons.music_note_rounded,
            streamKey: 'media',
            color: AppTheme.accentPrimary,
          ),
          const SizedBox(height: 10),
          _buildVolumeRow(
            label: 'Ring & Calls',
            icon: Icons.notifications_active_rounded,
            streamKey: 'ring',
            color: AppTheme.accentSuccess,
          ),
          const SizedBox(height: 10),
          _buildVolumeRow(
            label: 'Alarms',
            icon: Icons.alarm_rounded,
            streamKey: 'alarm',
            color: AppTheme.accentWarning,
          ),
          const SizedBox(height: 10),
          _buildVolumeRow(
            label: 'Notifications',
            icon: Icons.chat_bubble_outline_rounded,
            streamKey: 'notification',
            color: Colors.purpleAccent,
          ),
        ],
      ),
    );
  }

  Widget _buildVolumeRow({
    required String label,
    required IconData icon,
    required String streamKey,
    required Color color,
  }) {
    final streamData = (_volumes[streamKey] as Map?) ?? {};
    final current = (streamData['current'] as int?) ?? 5;
    final max = (streamData['max'] as int?) ?? 15;
    final isMuted = (streamData['isMuted'] as bool?) ?? false;

    return Row(
      children: [
        Icon(icon, color: isMuted ? AppTheme.textMuted : color, size: 20),
        const SizedBox(width: 8),
        SizedBox(
          width: 85,
          child: Text(
            label,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.textPrimary),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        Expanded(
          child: Slider(
            value: current.toDouble().clamp(0.0, max.toDouble()),
            min: 0,
            max: max.toDouble(),
            divisions: max > 0 ? max : 15,
            activeColor: color,
            inactiveColor: AppTheme.surface,
            onChanged: (val) => _setStreamVolume(streamKey, val.toInt()),
          ),
        ),
        SizedBox(
          width: 32,
          child: Text(
            isMuted ? 'Muted' : '$current',
            textAlign: TextAlign.end,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: isMuted ? AppTheme.accentDanger : AppTheme.textPrimary,
            ),
          ),
        ),
      ],
    );
  }

  // --- 3. Motion Gestures (Moto Actions style) ---
  Widget _buildMotionGesturesCard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.cardBackground,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.vibration_rounded, color: AppTheme.accentWarning, size: 22),
              SizedBox(width: 10),
              Text(
                'Motion Shake Gestures (Moto Actions)',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Shake phone twice to trigger instant action when buttons fail',
            style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _buildShakeChoiceChip('Off', 'none', Icons.block_rounded),
              const SizedBox(width: 8),
              _buildShakeChoiceChip('Flashlight', 'torch', Icons.flashlight_on_rounded),
              const SizedBox(width: 8),
              _buildShakeChoiceChip('Lock Screen', 'lock', Icons.screen_lock_portrait_rounded),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildShakeChoiceChip(String label, String action, IconData icon) {
    final isSelected = _shakeAction == action;
    return Expanded(
      child: InkWell(
        onTap: () => _setShakeAction(action),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: isSelected ? AppTheme.accentWarning.withValues(alpha: 0.2) : AppTheme.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isSelected ? AppTheme.accentWarning : AppTheme.divider,
            ),
          ),
          child: Column(
            children: [
              Icon(icon, size: 18, color: isSelected ? AppTheme.accentWarning : AppTheme.textSecondary),
              const SizedBox(height: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                  color: isSelected ? AppTheme.accentWarning : AppTheme.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // --- 4. System & Hardware Diagnostics Hub ---
  Widget _buildDeviceDiagnosticsCard() {
    final ramUsed = (_diagnostics['ramUsedMb'] as int?) ?? 0;
    final ramTotal = (_diagnostics['ramTotalMb'] as int?) ?? 4000;
    final ramPercent = (_diagnostics['ramPercent'] as int?) ?? 0;

    final storageUsed = (_diagnostics['storageUsedGb'] as String?) ?? '0';
    final storageTotal = (_diagnostics['storageTotalGb'] as String?) ?? '0';
    final storagePercent = (_diagnostics['storagePercent'] as int?) ?? 0;

    final model = (_diagnostics['model'] as String?) ?? 'Android Device';
    final brand = (_diagnostics['brand'] as String?) ?? 'Google';
    final osVer = (_diagnostics['androidVersion'] as String?) ?? '16';
    final sdk = (_diagnostics['sdkInt'] as int?) ?? 36;
    final refreshRate = (_diagnostics['refreshRate'] as int?) ?? 60;
    final width = (_diagnostics['screenWidth'] as int?) ?? 1080;
    final height = (_diagnostics['screenHeight'] as int?) ?? 2400;
    final uptime = (_diagnostics['uptime'] as String?) ?? '0h 0m';

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.cardBackground,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.memory_rounded, color: AppTheme.accentPrimary, size: 22),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Diagnostics & Specs',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppTheme.accentSuccess.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  'Android $osVer (API $sdk)',
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppTheme.accentSuccess),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          // RAM progress
          _buildMetricProgressBar(
            title: 'RAM Memory',
            valueText: '$ramUsed MB / $ramTotal MB ($ramPercent%)',
            percentage: ramPercent / 100.0,
            barColor: ramPercent > 85 ? AppTheme.accentDanger : AppTheme.accentPrimary,
          ),
          const SizedBox(height: 14),
          // Storage progress
          _buildMetricProgressBar(
            title: 'Internal Storage',
            valueText: '$storageUsed GB / $storageTotal GB ($storagePercent%)',
            percentage: storagePercent / 100.0,
            barColor: storagePercent > 85 ? AppTheme.accentWarning : AppTheme.accentSuccess,
          ),
          const SizedBox(height: 16),
          const Divider(color: AppTheme.divider),
          const SizedBox(height: 12),
          // Specs Grid
          Row(
            children: [
              Expanded(
                child: _buildSpecItem(Icons.phone_android_rounded, 'Device', '$brand $model'),
              ),
              Expanded(
                child: _buildSpecItem(Icons.speed_rounded, 'Display', '$refreshRate Hz ($width x $height)'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _buildSpecItem(Icons.timer_rounded, 'Uptime', uptime),
              ),
              Expanded(
                child: _buildSpecItem(Icons.security_rounded, 'Root / Security', 'Enforced SELinux'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMetricProgressBar({
    required String title,
    required String valueText,
    required double percentage,
    required Color barColor,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(title, style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary)),
            Text(valueText, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppTheme.textPrimary)),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: percentage.clamp(0.0, 1.0),
            backgroundColor: AppTheme.surface,
            color: barColor,
            minHeight: 8,
          ),
        ),
      ],
    );
  }

  Widget _buildSpecItem(IconData icon, String label, String value) {
    return Row(
      children: [
        Icon(icon, size: 16, color: AppTheme.textSecondary),
        const SizedBox(width: 6),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: const TextStyle(fontSize: 10, color: AppTheme.textSecondary)),
              Text(
                value,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.textPrimary),
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ],
    );
  }

  // --- 5. Quick Toggles ---
  Widget _buildQuickTogglesCard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.cardBackground,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Quick System Toggles',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _buildToggleTile(
                  icon: Icons.flashlight_on_rounded,
                  title: 'Torch',
                  subtitle: _isTorchOn ? 'ON' : 'OFF',
                  isActive: _isTorchOn,
                  onTap: () async {
                    final res = await NativeBridge.toggleTorch();
                    setState(() => _isTorchOn = res);
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildToggleTile(
                  icon: Icons.coffee_rounded,
                  title: 'Caffeine',
                  subtitle: _isScreenAwake ? 'Active' : 'Off',
                  isActive: _isScreenAwake,
                  onTap: () async {
                    final next = !_isScreenAwake;
                    await NativeBridge.setKeepScreenOn(next);
                    setState(() => _isScreenAwake = next);
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildToggleTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool isActive,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: isActive ? AppTheme.accentPrimary.withValues(alpha: 0.15) : AppTheme.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isActive ? AppTheme.accentPrimary : AppTheme.divider,
          ),
        ),
        child: Row(
          children: [
            Icon(icon, color: isActive ? AppTheme.accentPrimary : AppTheme.textSecondary, size: 22),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppTheme.textPrimary)),
                Text(subtitle, style: TextStyle(fontSize: 11, color: isActive ? AppTheme.accentPrimary : AppTheme.textSecondary)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
