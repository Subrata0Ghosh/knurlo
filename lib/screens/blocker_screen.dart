import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../services/native_bridge.dart';
import '../theme/app_theme.dart';
import '../widgets/app_picker_sheet.dart';

class BlockerScreen extends StatefulWidget {
  const BlockerScreen({super.key});

  @override
  State<BlockerScreen> createState() => _BlockerScreenState();
}

class _BlockerScreenState extends State<BlockerScreen> {
  bool _isLoading = true;
  bool _a11yGranted = false;

  // All-App Short-Video Guard state
  String _shortsMode = 'off'; // 'off', 'block', 'limit'
  int _shortsDailyLimit = 10;
  int _shortsCountToday = 0;
  bool _ytShorts = true;
  bool _igReels = true;
  bool _fbReels = true;
  bool _snapSpotlight = false;
  bool _dedicatedShortApps = true;
  List<String> _customShortApps = [];

  // Scheduled App Blocker state
  bool _blockerEnabled = false;
  bool _strictNow = false;
  List<String> _blockedPackages = [];
  List<Map<String, dynamic>> _schedules = [];
  Map<String, Map<String, dynamic>> _installedByPkg = {};
  final Map<String, Uint8List> _iconCache = {};

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  Future<void> _loadAll() async {
    final perms = await NativeBridge.checkPermissions();
    final shorts = await NativeBridge.getShortsConfig();
    final blocker = await NativeBridge.getAppBlockerConfig();
    final installed = await NativeBridge.getInstalledApps(includeIcons: false);

    final byPkg = <String, Map<String, dynamic>>{};
    for (final app in installed) {
      final pkg = app['packageName'] as String? ?? '';
      if (pkg.isNotEmpty) {
        byPkg[pkg] = app;
      }
    }

    final blockedList = List<String>.from((blocker['blockedPackages'] as List?) ?? []);
    if (blockedList.isNotEmpty) {
      final missing = blockedList.where((p) => !_iconCache.containsKey(p)).toList();
      if (missing.isNotEmpty) {
        final icons = await NativeBridge.getAppIcons(missing);
        for (final e in icons.entries) {
          try {
            _iconCache[e.key] = base64Decode(e.value);
          } catch (_) {}
        }
      }
    }

    final rawSchedules = (blocker['schedules'] as List?) ?? [];
    final schedules = rawSchedules.map((e) => Map<String, dynamic>.from(e as Map)).toList();

    if (schedules.isEmpty) {
      schedules.add({
        'id': 'default_work',
        'name': 'Focus Hours',
        'startMinutes': 9 * 60,
        'endMinutes': 17 * 60,
        'days': [1, 2, 3, 4, 5],
        'enabled': true,
      });
    }

    if (mounted) {
      setState(() {
        _a11yGranted = perms['accessibility'] ?? false;
        _shortsMode = (shorts['mode'] as String?) ?? 'off';
        _shortsDailyLimit = (shorts['dailyLimit'] as int?) ?? 10;
        _shortsCountToday = (shorts['countToday'] as int?) ?? 0;
        _ytShorts = (shorts['youtubeShorts'] as bool?) ?? true;
        _igReels = (shorts['instagramReels'] as bool?) ?? true;
        _fbReels = (shorts['facebookReels'] as bool?) ?? true;
        _snapSpotlight = (shorts['snapchatSpotlight'] as bool?) ?? false;
        _dedicatedShortApps = (shorts['dedicatedShortApps'] as bool?) ?? true;
        _customShortApps = List<String>.from((shorts['customShortApps'] as List?) ?? []);
        _blockerEnabled = (blocker['enabled'] as bool?) ?? false;
        _strictNow = (blocker['strictNow'] as bool?) ?? false;
        _blockedPackages = List<String>.from((blocker['blockedPackages'] as List?) ?? []);
        _schedules = schedules;
        _installedByPkg = byPkg;
        _isLoading = false;
      });
    }
  }

  Future<void> _saveShorts() async {
    await NativeBridge.saveShortsConfig(
      mode: _shortsMode,
      dailyLimit: _shortsDailyLimit,
      youtubeShorts: _ytShorts,
      instagramReels: _igReels,
      facebookReels: _fbReels,
      snapchatSpotlight: _snapSpotlight,
      dedicatedShortApps: _dedicatedShortApps,
      customShortApps: _customShortApps,
    );
  }

  Future<void> _saveBlocker() async {
    await NativeBridge.saveAppBlockerConfig(
      enabled: _blockerEnabled,
      strictNow: _strictNow,
      blockedPackages: _blockedPackages,
      schedules: _schedules,
    );
  }

  String _formatMinutes(int totalMins) {
    final h = (totalMins ~/ 60) % 24;
    final m = totalMins % 60;
    final period = h >= 12 ? 'PM' : 'AM';
    final h12 = h % 12 == 0 ? 12 : h % 12;
    return '${h12.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')} $period';
  }

  String _formatDays(List<dynamic> daysRaw) {
    final days = daysRaw.map((e) => (e as num).toInt()).toSet();
    if (days.length == 7) return 'Every day';
    if (days.length == 5 && !days.contains(6) && !days.contains(7)) return 'Mon – Fri';
    if (days.length == 2 && days.contains(6) && days.contains(7)) return 'Weekends';
    const names = {1: 'Mon', 2: 'Tue', 3: 'Wed', 4: 'Thu', 5: 'Fri', 6: 'Sat', 7: 'Sun'};
    final sorted = days.toList()..sort();
    return sorted.map((d) => names[d] ?? '').join(', ');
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
        title: const Text('App & Shorts Blocker'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: AppTheme.textSecondary),
            onPressed: _loadAll,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadAll,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            if (!_a11yGranted) _buildAccessibilityWarning(),
            _buildShortsGuardCard(),
            const SizedBox(height: 16),
            _buildAppBlockerCard(),
          ],
        ),
      ),
    );
  }

  Widget _buildAccessibilityWarning() {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(14),
      decoration: AppTheme.cardDecoration(
        color: AppTheme.accentWarning.withValues(alpha: 0.1),
        borderColor: AppTheme.accentWarning.withValues(alpha: 0.35),
      ),
      child: Row(
        children: [
          const Icon(Icons.shield_outlined, color: AppTheme.accentWarning, size: 22),
          const SizedBox(width: 12),
          const Expanded(
            child: Text(
              'Enable Accessibility Service so app schedules & YouTube Shorts limits can enforce in the background.',
              style: TextStyle(fontSize: 12.5, color: AppTheme.textPrimary, height: 1.35),
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: NativeBridge.openAccessibilitySettings,
            child: const Text('Enable', style: TextStyle(color: AppTheme.accentWarning, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  Widget _buildShortsGuardCard() {
    final pct = _shortsDailyLimit > 0 ? (_shortsCountToday / _shortsDailyLimit).clamp(0.0, 1.0) : 0.0;
    final limitReached = _shortsMode == 'limit' && _shortsCountToday >= _shortsDailyLimit;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: AppTheme.cardDecoration(
        borderColor: _shortsMode != 'off'
            ? AppTheme.primaryPower.withValues(alpha: 0.45)
            : AppTheme.border,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: AppTheme.primaryPowerGlow,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.play_disabled_rounded, color: AppTheme.primaryPower, size: 22),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Short-Video & Reels Guard',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppTheme.textPrimary),
                    ),
                    Text(
                      'Block only Shorts/Reels across apps • Keeps YouTube study videos open',
                      style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'off', label: Text('Off')),
              ButtonSegment(value: 'block', label: Text('Block All')),
              ButtonSegment(value: 'limit', label: Text('Daily Limit')),
            ],
            selected: {_shortsMode},
            style: ButtonStyle(
              backgroundColor: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.selected)) {
                  return AppTheme.primaryPower.withValues(alpha: 0.22);
                }
                return AppTheme.surfaceElevated;
              }),
              foregroundColor: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.selected)) return AppTheme.primaryPower;
                return AppTheme.textSecondary;
              }),
            ),
            onSelectionChanged: (sel) async {
              setState(() => _shortsMode = sel.first);
              await _saveShorts();
            },
          ),
          if (_shortsMode == 'block') ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.surfaceElevated,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Row(
                children: [
                  Icon(Icons.school_rounded, color: AppTheme.accentSuccess, size: 18),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Blocks ONLY short-video feeds (Shorts/Reels). Long YouTube study lectures & Instagram DMs stay usable.',
                      style: TextStyle(fontSize: 12, color: AppTheme.textSecondary, height: 1.35),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (_shortsMode == 'limit') ...[
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Today: $_shortsCountToday / $_shortsDailyLimit Shorts',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: limitReached ? AppTheme.primaryPower : AppTheme.textPrimary,
                  ),
                ),
                InkWell(
                  onTap: () async {
                    await NativeBridge.resetShortsToday();
                    setState(() => _shortsCountToday = 0);
                  },
                  child: const Text(
                    'Reset today',
                    style: TextStyle(fontSize: 12, color: AppTheme.primaryVolume, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: pct,
                minHeight: 7,
                backgroundColor: AppTheme.surfaceElevated,
                color: limitReached ? AppTheme.primaryPower : AppTheme.accentWarning,
              ),
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Max Shorts / day:', style: TextStyle(fontSize: 13, color: AppTheme.textSecondary)),
                Text(
                  '$_shortsDailyLimit videos',
                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: AppTheme.primaryPower),
                ),
              ],
            ),
            Slider(
              value: _shortsDailyLimit.toDouble().clamp(1, 50),
              min: 1,
              max: 50,
              divisions: 49,
              activeColor: AppTheme.primaryPower,
              onChanged: (v) {
                setState(() => _shortsDailyLimit = v.toInt());
              },
              onChangeEnd: (_) => _saveShorts(),
            ),
            Wrap(
              spacing: 8,
              children: [3, 5, 10, 15, 25].map((preset) {
                final selected = _shortsDailyLimit == preset;
                return ChoiceChip(
                  label: Text('$preset'),
                  selected: selected,
                  selectedColor: AppTheme.primaryPower.withValues(alpha: 0.2),
                  backgroundColor: AppTheme.surfaceElevated,
                  labelStyle: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: selected ? AppTheme.primaryPower : AppTheme.textSecondary,
                  ),
                  onSelected: (_) async {
                    setState(() => _shortsDailyLimit = preset);
                    await _saveShorts();
                  },
                );
              }).toList(),
            ),
          ],
          if (_shortsMode != 'off') ...[
            const SizedBox(height: 16),
            const Divider(color: AppTheme.border, height: 1),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Protected Short-Video Feeds',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppTheme.textPrimary),
                ),
                TextButton.icon(
                  onPressed: _pickCustomShortApps,
                  icon: const Icon(Icons.add_rounded, size: 16, color: AppTheme.primaryPower),
                  label: Text(
                    'Custom (${_customShortApps.length})',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppTheme.primaryPower),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _shortTargetChip('YouTube Shorts', _ytShorts, (v) async {
                  setState(() => _ytShorts = v);
                  await _saveShorts();
                }),
                _shortTargetChip('Instagram Reels', _igReels, (v) async {
                  setState(() => _igReels = v);
                  await _saveShorts();
                }),
                _shortTargetChip('FB Reels', _fbReels, (v) async {
                  setState(() => _fbReels = v);
                  await _saveShorts();
                }),
                _shortTargetChip('Spotlight', _snapSpotlight, (v) async {
                  setState(() => _snapSpotlight = v);
                  await _saveShorts();
                }),
                _shortTargetChip('TikTok/Moj/Josh', _dedicatedShortApps, (v) async {
                  setState(() => _dedicatedShortApps = v);
                  await _saveShorts();
                }),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildAppBlockerCard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: AppTheme.cardDecoration(
        borderColor: _blockerEnabled ? AppTheme.primaryVolume.withValues(alpha: 0.45) : AppTheme.border,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: AppTheme.primaryVolumeGlow,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.app_blocking_rounded, color: AppTheme.primaryVolume, size: 22),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Scheduled App Blocker',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppTheme.textPrimary),
                    ),
                    Text(
                      'Restrict social apps during set time periods',
                      style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                    ),
                  ],
                ),
              ),
              Switch(
                value: _blockerEnabled,
                onChanged: (v) async {
                  setState(() => _blockerEnabled = v);
                  await _saveBlocker();
                },
              ),
            ],
          ),
          const SizedBox(height: 14),
          // Strict block override toggle
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: AppTheme.surfaceElevated.withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                const Icon(Icons.lock_clock_rounded, color: AppTheme.accentWarning, size: 18),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Block selected apps right now (ignore schedule)',
                    style: TextStyle(fontSize: 12.5, color: AppTheme.textPrimary, fontWeight: FontWeight.w500),
                  ),
                ),
                Switch(
                  value: _strictNow,
                  onChanged: (v) async {
                    setState(() {
                      _strictNow = v;
                      if (v) _blockerEnabled = true;
                    });
                    await _saveBlocker();
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Selected Apps Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Restricted Apps (${_blockedPackages.length})',
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppTheme.textPrimary),
              ),
              FilledButton.tonalIcon(
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.primaryVolume.withValues(alpha: 0.16),
                  foregroundColor: AppTheme.primaryVolume,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                ),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Select Apps', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                onPressed: _pickBlockedApps,
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (_blockedPackages.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppTheme.surfaceElevated.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppTheme.border),
              ),
              child: const Text(
                'No apps selected yet. Tap "Select Apps" to pick Instagram, Facebook, YouTube, X, or any app from your phone.',
                style: TextStyle(fontSize: 12.5, color: AppTheme.textSecondary, height: 1.4),
              ),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _blockedPackages.map((pkg) {
                final info = _installedByPkg[pkg];
                final label = (info?['appName'] as String?) ?? pkg.split('.').last;
                final bytes = _iconCache[pkg];
                return Chip(
                  backgroundColor: AppTheme.surfaceElevated,
                  side: const BorderSide(color: AppTheme.border),
                  avatar: bytes != null
                      ? ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: Image.memory(bytes, width: 20, height: 20, fit: BoxFit.cover),
                        )
                      : const Icon(Icons.apps_rounded, size: 16, color: AppTheme.textSecondary),
                  label: Text(label, style: const TextStyle(fontSize: 12, color: AppTheme.textPrimary)),
                  deleteIcon: const Icon(Icons.close_rounded, size: 15, color: AppTheme.textSecondary),
                  onDeleted: () async {
                    setState(() => _blockedPackages.remove(pkg));
                    await _saveBlocker();
                  },
                );
              }).toList(),
            ),

          const SizedBox(height: 20),
          const Divider(color: AppTheme.border, height: 1),
          const SizedBox(height: 16),

          // Time Periods Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Blocked Time Periods',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppTheme.textPrimary),
              ),
              TextButton.icon(
                onPressed: () => _openScheduleEditor(),
                icon: const Icon(Icons.schedule_rounded, size: 17, color: AppTheme.accentSuccess),
                label: const Text(
                  '+ Add Period',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppTheme.accentSuccess),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ..._schedules.asMap().entries.map((entry) {
            final idx = entry.key;
            final s = entry.value;
            final start = (s['startMinutes'] as num?)?.toInt() ?? 540;
            final end = (s['endMinutes'] as num?)?.toInt() ?? 1020;
            final enabled = (s['enabled'] as bool?) ?? true;
            final days = (s['days'] as List?) ?? [1, 2, 3, 4, 5, 6, 7];

            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: AppTheme.surfaceElevated.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: enabled ? AppTheme.accentSuccess.withValues(alpha: 0.35) : AppTheme.border,
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: () => _openScheduleEditor(editIndex: idx, existing: s),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            (s['name'] as String?) ?? 'Focus Block',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${_formatMinutes(start)} – ${_formatMinutes(end)} • ${_formatDays(days)}',
                            style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Switch(
                    value: enabled,
                    onChanged: (v) async {
                      setState(() => _schedules[idx]['enabled'] = v);
                      await _saveBlocker();
                    },
                  ),
                  if (_schedules.length > 1)
                    IconButton(
                      icon: const Icon(Icons.delete_outline_rounded, size: 19, color: AppTheme.textTertiary),
                      onPressed: () async {
                        setState(() => _schedules.removeAt(idx));
                        await _saveBlocker();
                      },
                    ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Future<void> _pickBlockedApps() async {
    final result = await AppPickerSheet.show(
      context,
      title: 'Select Apps to Restrict',
      subtitle: 'Social & distracting apps appear first',
      initialSelected: _blockedPackages.toSet(),
      defaultFilter: 'social',
    );
    if (result != null) {
      setState(() {
        _blockedPackages = result.toList();
        if (_blockedPackages.isNotEmpty) _blockerEnabled = true;
      });
      await _saveBlocker();
    }
  }

  Future<void> _openScheduleEditor({int? editIndex, Map<String, dynamic>? existing}) async {
    final nameCtrl = TextEditingController(text: (existing?['name'] as String?) ?? 'Social Detox');
    int startMins = (existing?['startMinutes'] as num?)?.toInt() ?? 9 * 60;
    int endMins = (existing?['endMinutes'] as num?)?.toInt() ?? 17 * 60;
    final days = Set<int>.from(
      ((existing?['days'] as List?) ?? [1, 2, 3, 4, 5, 6, 7]).map((e) => (e as num).toInt()),
    );

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                editIndex == null ? 'Add Blocked Time Period' : 'Edit Time Period',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppTheme.textPrimary),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: nameCtrl,
                style: const TextStyle(color: AppTheme.textPrimary),
                decoration: InputDecoration(
                  labelText: 'Schedule Label',
                  labelStyle: const TextStyle(color: AppTheme.textSecondary),
                  filled: true,
                  fillColor: AppTheme.surface,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: _timePickerTile(
                      label: 'Start Time',
                      timeStr: _formatMinutes(startMins),
                      onTap: () async {
                        final picked = await showTimePicker(
                          context: ctx,
                          initialTime: TimeOfDay(hour: startMins ~/ 60, minute: startMins % 60),
                        );
                        if (picked != null) {
                          setModal(() => startMins = picked.hour * 60 + picked.minute);
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _timePickerTile(
                      label: 'End Time',
                      timeStr: _formatMinutes(endMins),
                      onTap: () async {
                        final picked = await showTimePicker(
                          context: ctx,
                          initialTime: TimeOfDay(hour: endMins ~/ 60, minute: endMins % 60),
                        );
                        if (picked != null) {
                          setModal(() => endMins = picked.hour * 60 + picked.minute);
                        }
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              const Text('Active Days', style: TextStyle(fontSize: 13, color: AppTheme.textSecondary)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                children: const [
                  MapEntry(1, 'M'),
                  MapEntry(2, 'T'),
                  MapEntry(3, 'W'),
                  MapEntry(4, 'T'),
                  MapEntry(5, 'F'),
                  MapEntry(6, 'S'),
                  MapEntry(7, 'S'),
                ].map((entry) {
                  final active = days.contains(entry.key);
                  return GestureDetector(
                    onTap: () {
                      setModal(() {
                        if (active && days.length > 1) {
                          days.remove(entry.key);
                        } else {
                          days.add(entry.key);
                        }
                      });
                    },
                    child: Container(
                      width: 38,
                      height: 38,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: active ? AppTheme.accentSuccess.withValues(alpha: 0.2) : AppTheme.surface,
                        shape: BoxShape.circle,
                        border: Border.all(color: active ? AppTheme.accentSuccess : AppTheme.border),
                      ),
                      child: Text(
                        entry.value,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: active ? AppTheme.accentSuccess : AppTheme.textSecondary,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.accentSuccess,
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Save Schedule', style: TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (saved == true) {
      final entry = <String, dynamic>{
        'id': existing?['id'] ?? DateTime.now().millisecondsSinceEpoch.toString(),
        'name': nameCtrl.text.trim().isEmpty ? 'Focus Block' : nameCtrl.text.trim(),
        'startMinutes': startMins,
        'endMinutes': endMins,
        'days': days.toList()..sort(),
        'enabled': true,
      };
      setState(() {
        if (editIndex != null) {
          _schedules[editIndex] = entry;
        } else {
          _schedules.add(entry);
        }
        _blockerEnabled = true;
      });
      await _saveBlocker();
    }
  }

  Widget _shortTargetChip(String label, bool active, ValueChanged<bool> onChanged) {
    return FilterChip(
      label: Text(label, style: TextStyle(fontSize: 12, color: active ? AppTheme.primaryPower : AppTheme.textSecondary)),
      selected: active,
      selectedColor: AppTheme.primaryPower.withValues(alpha: 0.18),
      backgroundColor: AppTheme.surfaceElevated,
      checkmarkColor: AppTheme.primaryPower,
      side: BorderSide(color: active ? AppTheme.primaryPower.withValues(alpha: 0.5) : AppTheme.border),
      onSelected: onChanged,
    );
  }

  Future<void> _pickCustomShortApps() async {
    final res = await AppPickerSheet.show(
      context,
      title: 'Add Short-Video Apps',
      subtitle: 'Selected apps will count under your Short-Video Guard',
      initialSelected: _customShortApps.toSet(),
      defaultFilter: 'social',
    );
    if (res != null) {
      setState(() => _customShortApps = res.toList());
      await _saveShorts();
    }
  }

  Widget _timePickerTile({
    required String label,
    required String timeStr,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: AppTheme.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppTheme.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(fontSize: 11, color: AppTheme.textSecondary)),
            const SizedBox(height: 4),
            Text(
              timeStr,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppTheme.textPrimary),
            ),
          ],
        ),
      ),
    );
  }
}
