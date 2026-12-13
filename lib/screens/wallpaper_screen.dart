import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../services/action_history_service.dart';
import '../services/native_bridge.dart';
import '../theme/app_theme.dart';
import '../widgets/modemint_components.dart';

class WallpaperScreen extends StatefulWidget {
  const WallpaperScreen({super.key});

  @override
  State<WallpaperScreen> createState() => _WallpaperScreenState();
}

class _WallpaperScreenState extends State<WallpaperScreen> {
  bool _isLoading = true;
  bool _applying = false;

  bool _enabled = false;
  String _mode = 'shuffle'; // 'shuffle', 'day_wise'
  String _source = 'gallery'; // 'gallery', 'folder'
  String _target = 'both'; // 'both', 'home', 'lock'
  int _intervalMinutes = 60;
  bool _shuffleRandom = true;

  List<String> _galleryUris = [];
  String _folderUri = '';
  String _folderName = '';
  int _folderImageCount = 0;
  Map<String, String> _dayUris = {};
  final Map<String, Uint8List> _thumbs = {};

  static const List<(String, String)> _weekDays = [
    ('1', 'Monday'),
    ('2', 'Tuesday'),
    ('3', 'Wednesday'),
    ('4', 'Thursday'),
    ('5', 'Friday'),
    ('6', 'Saturday'),
    ('7', 'Sunday'),
  ];

  static const List<(int, String)> _intervals = [
    (15, '15m'),
    (30, '30m'),
    (60, '1h'),
    (180, '3h'),
    (360, '6h'),
    (720, '12h'),
    (1440, 'Daily'),
  ];

  @override
  void initState() {
    super.initState();
    _loadConfig();
  }

  Future<void> _loadConfig() async {
    final cfg = await NativeBridge.getWallpaperConfig();
    final gallery = List<String>.from((cfg['galleryUris'] as List?) ?? []);
    final dayRaw = (cfg['dayUris'] as Map?) ?? {};
    final days = dayRaw.map((k, v) => MapEntry(k.toString(), v.toString()));

    if (mounted) {
      setState(() {
        _enabled = (cfg['enabled'] as bool?) ?? false;
        _mode = (cfg['mode'] as String?) ?? 'shuffle';
        _source = (cfg['source'] as String?) ?? 'gallery';
        _target = (cfg['target'] as String?) ?? 'both';
        _intervalMinutes = (cfg['intervalMinutes'] as int?) ?? 60;
        _shuffleRandom = (cfg['shuffleRandom'] as bool?) ?? true;
        _galleryUris = gallery;
        _folderUri = (cfg['folderUri'] as String?) ?? '';
        _folderName = (cfg['folderName'] as String?) ?? '';
        _folderImageCount = (cfg['folderImageCount'] as int?) ?? 0;
        _dayUris = days;
        _isLoading = false;
      });
    }

    await _loadMissingThumbs([...gallery, ...days.values]);
  }

  Future<void> _loadMissingThumbs(List<String> uris) async {
    final missing = uris.where((u) => u.isNotEmpty && !_thumbs.containsKey(u)).toSet().toList();
    if (missing.isEmpty) return;
    final res = await NativeBridge.getWallpaperThumbnails(missing);
    if (!mounted || res.isEmpty) return;
    setState(() {
      for (final e in res.entries) {
        try {
          _thumbs[e.key] = base64Decode(e.value);
        } catch (_) {}
      }
    });
  }

  Future<void> _saveConfig() async {
    await NativeBridge.saveWallpaperConfig(
      enabled: _enabled,
      mode: _mode,
      source: _source,
      target: _target,
      intervalMinutes: _intervalMinutes,
      shuffleRandom: _shuffleRandom,
    );
    await ActionHistoryService.recordEvent(
      actionName: _enabled ? 'Wallpaper Automation Saved' : 'Wallpaper Automation Paused',
      category: HistoryCategory.wallpaper,
      triggerSource: _enabled ? TriggerSource.schedule : TriggerSource.manual,
      relatedRule: '$_mode • every ${_intervalMinutes}m',
      details: 'Target: $_target • Source: $_source',
    );
  }

  Future<void> _applyNow() async {
    setState(() => _applying = true);
    final ok = await NativeBridge.applyWallpaperNow();
    await ActionHistoryService.recordEvent(
      actionName: 'Manual Wallpaper Change',
      category: HistoryCategory.wallpaper,
      triggerSource: TriggerSource.manual,
      relatedRule: _mode,
      result: ok ? 'success' : 'failed',
      details: ok ? 'Updated $_target wallpaper' : 'No assigned media available for $_mode',
    );
    if (!mounted) return;
    setState(() => _applying = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Wallpaper updated.'
              : _mode == 'day_wise'
                  ? 'No wallpaper assigned for today yet.'
                  : 'Select images or a folder first.',
        ),
        duration: const Duration(seconds: 2),
      ),
    );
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
        title: 'Wallpaper Manager',
        subtitle: 'Gallery shuffle, folder scan & day-wise',
        actions: [
          IconButton(
            icon: Icon(Icons.refresh_rounded, color: c.textSecondary),
            onPressed: _loadConfig,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadConfig,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            _buildMasterCard(c),
            const SizedBox(height: 14),
            _buildModeAndTargetCard(c),
            const SizedBox(height: 14),
            if (_mode == 'shuffle') _buildShuffleCard(c) else _buildDayWiseCard(c),
          ],
        ),
      ),
    );
  }

  Widget _buildMasterCard(ModeMintColors c) {
    return DashboardCard(
      borderColor: _enabled ? c.mint.withValues(alpha: 0.45) : c.border,
      child: Column(
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: (_enabled ? c.mint : c.textSecondary).withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(Icons.wallpaper_rounded, color: _enabled ? c.mint : c.textSecondary, size: 24),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Auto Wallpaper Changer',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: c.textPrimary)),
                    Text(
                      _enabled
                          ? (_mode == 'day_wise'
                              ? 'Day-wise schedule active'
                              : 'Shuffling every ${_intervalLabel(_intervalMinutes)}')
                          : 'Rotate from Gallery, Folder, or Day-Wise',
                      style: TextStyle(fontSize: 12, color: c.textSecondary),
                    ),
                  ],
                ),
              ),
              Switch(
                value: _enabled,
                onChanged: (v) async {
                  setState(() => _enabled = v);
                  await _saveConfig();
                },
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton.tonalIcon(
              style: FilledButton.styleFrom(
                backgroundColor: c.mint.withValues(alpha: 0.16),
                foregroundColor: c.mint,
                padding: const EdgeInsets.symmetric(vertical: 11),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: _applying ? null : _applyNow,
              icon: _applying
                  ? SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2, color: c.mint),
                    )
                  : const Icon(Icons.auto_awesome_rounded, size: 18),
              label: Text(
                _mode == 'day_wise' ? "Apply Today's Wallpaper Now" : 'Change / Shuffle Now',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildModeAndTargetCard(ModeMintColors c) {
    return DashboardCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Rotation Style', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: c.textPrimary)),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'shuffle', icon: Icon(Icons.shuffle_rounded, size: 17), label: Text('Shuffle / Folder')),
                ButtonSegment(value: 'day_wise', icon: Icon(Icons.calendar_today_rounded, size: 16), label: Text('Day-Wise (Mon–Sun)')),
              ],
              selected: {_mode},
              onSelectionChanged: (sel) async {
                setState(() => _mode = sel.first);
                await _saveConfig();
              },
            ),
          ),
          const SizedBox(height: 16),
          Text('Apply Wallpaper To', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: c.textPrimary)),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'home', label: Text('Home')),
                ButtonSegment(value: 'lock', label: Text('Lock')),
                ButtonSegment(value: 'both', label: Text('Both')),
              ],
              selected: {_target},
              onSelectionChanged: (sel) async {
                setState(() => _target = sel.first);
                await _saveConfig();
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildShuffleCard(ModeMintColors c) {
    return DashboardCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Image Source', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: c.textPrimary)),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'gallery', icon: Icon(Icons.photo_library_outlined, size: 17), label: Text('Gallery Picks')),
                ButtonSegment(value: 'folder', icon: Icon(Icons.folder_open_rounded, size: 17), label: Text('Whole Folder')),
              ],
              selected: {_source},
              onSelectionChanged: (sel) async {
                setState(() => _source = sel.first);
                await _saveConfig();
              },
            ),
          ),
          const SizedBox(height: 14),
          if (_source == 'gallery') ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Selected Images (${_galleryUris.length})',
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: c.textPrimary)),
                FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(
                    backgroundColor: c.mint.withValues(alpha: 0.16),
                    foregroundColor: c.mint,
                  ),
                  icon: const Icon(Icons.add_photo_alternate_rounded, size: 18),
                  label: const Text('Pick from Gallery', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                  onPressed: () async {
                    final res = await NativeBridge.pickWallpaperImages();
                    if (res != null) {
                      setState(() => _galleryUris = res);
                      await _loadMissingThumbs(res);
                      if (_enabled) await _saveConfig();
                    }
                  },
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_galleryUris.isEmpty)
              _buildWallpaperPreviewPlaceholderStrip(c)
            else
              SizedBox(
                height: 112,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _galleryUris.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 10),
                  itemBuilder: (_, idx) {
                    final uri = _galleryUris[idx];
                    final bytes = _thumbs[uri];
                    return Stack(
                      children: [
                        Container(
                          width: 82,
                          height: 112,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: c.mint.withValues(alpha: 0.35)),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(13),
                            child: Container(
                              color: c.surfaceElevated,
                              child: bytes != null
                                  ? Image.memory(bytes, fit: BoxFit.cover)
                                  : Icon(Icons.image_outlined, color: c.textSecondary),
                            ),
                          ),
                        ),
                        Positioned(
                          top: 5,
                          right: 5,
                          child: GestureDetector(
                            onTap: () async {
                              final updated = await NativeBridge.removeWallpaperImage(uri);
                              setState(() => _galleryUris = updated);
                            },
                            child: Container(
                              padding: const EdgeInsets.all(3),
                              decoration: const BoxDecoration(color: Colors.black87, shape: BoxShape.circle),
                              child: const Icon(Icons.close_rounded, size: 13, color: Colors.white),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
          ] else ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: c.well,
                borderRadius: BorderRadius.circular(11),
                border: Border.all(color: c.rule),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: c.plum.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: c.plum.withValues(alpha: 0.35)),
                    ),
                    child: Icon(Icons.folder_outlined, color: c.plum, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _folderUri.isEmpty ? 'No folder selected' : _folderName,
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: c.ink),
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          _folderUri.isEmpty
                              ? 'Includes all images inside folder & subfolders'
                              : '$_folderImageCount images detected in folder',
                          style: TextStyle(fontSize: 12, color: c.textSecondary),
                        ),
                      ],
                    ),
                  ),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: c.plum,
                      foregroundColor: Theme.of(context).brightness == Brightness.light
                          ? Colors.white
                          : const Color(0xFF1A1228),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    onPressed: () async {
                      final res = await NativeBridge.pickWallpaperFolder();
                      if (res != null && mounted) {
                        setState(() {
                          _source = 'folder';
                          _folderUri = (res['folderUri'] as String?) ?? '';
                          _folderName = (res['folderName'] as String?) ?? 'Selected Folder';
                          _folderImageCount = (res['folderImageCount'] as int?) ?? 0;
                        });
                        if (_enabled) await _saveConfig();
                      }
                    },
                    child: const Text('Choose', style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 18),
          Text('CHANGE INTERVAL', style: AppTheme.studioLabel(context, size: 10, color: c.textMuted)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: _intervals.map((item) {
              final mins = item.$1;
              final label = item.$2;
              final selected = _intervalMinutes == mins;
              return GestureDetector(
                onTap: () async {
                  setState(() => _intervalMinutes = mins);
                  await _saveConfig();
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                  decoration: BoxDecoration(
                    color: selected ? c.plum.withValues(alpha: 0.14) : c.well,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: selected ? c.plum : c.rule),
                  ),
                  child: Text(
                    label,
                    style: AppTheme.monoReadout(
                      context,
                      size: 12,
                      weight: FontWeight.w700,
                      color: selected ? c.plum : c.ink,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
          Divider(height: 1, color: c.rule),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('Shuffle Random Order', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: c.ink)),
            subtitle: Text('Turn off to cycle through images in order', style: TextStyle(fontSize: 11.5, color: c.textSecondary)),
            value: _shuffleRandom,
            onChanged: (v) async {
              setState(() => _shuffleRandom = v);
              await _saveConfig();
            },
          ),
        ],
      ),
    );
  }

  Widget _buildDayWiseCard(ModeMintColors c) {
    final todayIso = DateTime.now().weekday.toString();

    return StudioSheet(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('DAY-WISE LEDGER · MON–SUN',
              style: AppTheme.studioLabel(context, size: 10, color: c.plum)),
          const SizedBox(height: 4),
          Text('Day-Wise Wallpapers (Mon – Sun)',
              style: AppTheme.editorialDisplay(context, size: 17.5)),
          const SizedBox(height: 2),
          Text('Assign a dedicated backdrop for each day of the week.',
              style: TextStyle(fontSize: 12, color: c.textSecondary)),
          const SizedBox(height: 14),
          ..._weekDays.map((entry) {
            final dayKey = entry.$1;
            final dayName = entry.$2;
            final uri = _dayUris[dayKey] ?? '';
            final bytes = uri.isNotEmpty ? _thumbs[uri] : null;
            final isToday = dayKey == todayIso;

            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: isToday ? c.plum.withValues(alpha: 0.08) : c.well,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: isToday ? c.plum.withValues(alpha: 0.5) : c.rule),
              ),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: Container(
                      width: 38,
                      height: 48,
                      decoration: BoxDecoration(
                        color: c.surface,
                        border: Border.all(color: c.rule),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: bytes != null
                          ? Image.memory(bytes, fit: BoxFit.cover)
                          : Icon(Icons.image_outlined, size: 17, color: c.textMuted),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(dayName, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: c.ink)),
                            if (isToday) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: c.plum.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(5),
                                  border: Border.all(color: c.plum.withValues(alpha: 0.4)),
                                ),
                                child: Text(
                                  'TODAY',
                                  style: AppTheme.studioLabel(context, size: 9, color: c.plum),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          uri.isEmpty ? 'Not assigned' : 'Wallpaper ready',
                          style: TextStyle(fontSize: 11.5, color: uri.isEmpty ? c.textMuted : c.plum),
                        ),
                      ],
                    ),
                  ),
                  if (uri.isNotEmpty)
                    IconButton(
                      icon: Icon(Icons.close_rounded, size: 18, color: c.textSecondary),
                      onPressed: () async {
                        final updated = await NativeBridge.clearDayWallpaper(dayKey);
                        setState(() => _dayUris = updated);
                      },
                    ),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: c.plum,
                      side: BorderSide(color: c.plum.withValues(alpha: 0.6)),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    onPressed: () async {
                      final updated = await NativeBridge.pickDayWallpaper(dayKey);
                      if (updated != null) {
                        setState(() => _dayUris = updated);
                        final pickedUri = updated[dayKey];
                        if (pickedUri != null) await _loadMissingThumbs([pickedUri]);
                      }
                    },
                    child: Text(uri.isEmpty ? 'Set' : 'Change', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  String _intervalLabel(int mins) {
    if (mins >= 1440) return 'day';
    if (mins >= 60) return '${mins ~/ 60}h';
    return '${mins}m';
  }

  Widget _buildWallpaperPreviewPlaceholderStrip(ModeMintColors c) {
    final samples = [
      ('Gallery\nShuffle', Icons.photo_library_outlined, c.cobalt),
      ('Folder\nRotation', Icons.folder_outlined, c.plum),
      ('Day-Wise\nMon–Sun', Icons.calendar_today_outlined, c.sage),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 102,
          child: Row(
            children: samples.map((s) {
              return Expanded(
                child: Padding(
                  padding: EdgeInsets.only(right: s == samples.last ? 0 : 8),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () async {
                      final res = await NativeBridge.pickWallpaperImages();
                      if (res != null) {
                        setState(() => _galleryUris = res);
                        await _loadMissingThumbs(res);
                      }
                    },
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        color: c.well,
                        border: Border.all(color: c.rule),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(s.$2, color: s.$3, size: 21),
                          const SizedBox(height: 8),
                          Text(
                            s.$1,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: c.ink,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              height: 1.2,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Tap any slot or "Pick from Gallery" to enqueue wallpapers.',
          style: TextStyle(fontSize: 11.5, color: c.textSecondary),
        ),
      ],
    );
  }
}
