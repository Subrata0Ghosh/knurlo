import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../services/native_bridge.dart';
import '../theme/app_theme.dart';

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
  }

  Future<void> _applyNow() async {
    setState(() => _applying = true);
    final ok = await NativeBridge.applyWallpaperNow();
    if (!mounted) return;
    setState(() => _applying = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Wallpaper updated!'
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
    if (_isLoading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator(color: AppTheme.primaryVolume)),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Auto Wallpaper'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: AppTheme.textSecondary),
            onPressed: _loadConfig,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadConfig,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            _buildMasterCard(),
            const SizedBox(height: 14),
            _buildModeAndTargetCard(),
            const SizedBox(height: 14),
            if (_mode == 'shuffle') _buildShuffleCard() else _buildDayWiseCard(),
          ],
        ),
      ),
    );
  }

  Widget _buildMasterCard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: AppTheme.cardDecoration(
        borderColor: _enabled ? AppTheme.primaryVolume.withValues(alpha: 0.45) : AppTheme.border,
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: _enabled ? AppTheme.primaryVolumeGlow : AppTheme.surfaceElevated,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  Icons.wallpaper_rounded,
                  color: _enabled ? AppTheme.primaryVolume : AppTheme.textSecondary,
                  size: 24,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Auto Wallpaper Changer',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppTheme.textPrimary),
                    ),
                    Text(
                      _enabled
                          ? (_mode == 'day_wise' ? 'Day-wise schedule active' : 'Shuffling every ${_intervalLabel(_intervalMinutes)}')
                          : 'Rotate from Gallery, Folder, or Day-Wise',
                      style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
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
                backgroundColor: AppTheme.primaryVolume.withValues(alpha: 0.16),
                foregroundColor: AppTheme.primaryVolume,
                padding: const EdgeInsets.symmetric(vertical: 11),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: _applying ? null : _applyNow,
              icon: _applying
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.primaryVolume),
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

  Widget _buildModeAndTargetCard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: AppTheme.cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Rotation Style',
              style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: AppTheme.textPrimary)),
          const SizedBox(height: 10),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(
                value: 'shuffle',
                icon: Icon(Icons.shuffle_rounded, size: 17),
                label: Text('Shuffle / Folder'),
              ),
              ButtonSegment(
                value: 'day_wise',
                icon: Icon(Icons.calendar_today_rounded, size: 16),
                label: Text('Day-Wise (Mon–Sun)'),
              ),
            ],
            selected: {_mode},
            onSelectionChanged: (sel) async {
              setState(() => _mode = sel.first);
              await _saveConfig();
            },
          ),
          const SizedBox(height: 16),
          const Text('Apply Wallpaper To',
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: AppTheme.textPrimary)),
          const SizedBox(height: 8),
          SegmentedButton<String>(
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
        ],
      ),
    );
  }

  Widget _buildShuffleCard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: AppTheme.cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Image Source',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppTheme.textPrimary)),
          const SizedBox(height: 10),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(
                value: 'gallery',
                icon: Icon(Icons.photo_library_outlined, size: 17),
                label: Text('Gallery Picks'),
              ),
              ButtonSegment(
                value: 'folder',
                icon: Icon(Icons.folder_open_rounded, size: 17),
                label: Text('Whole Folder'),
              ),
            ],
            selected: {_source},
            onSelectionChanged: (sel) async {
              setState(() => _source = sel.first);
              await _saveConfig();
            },
          ),
          const SizedBox(height: 14),

          if (_source == 'gallery') ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Selected Images (${_galleryUris.length})',
                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                ),
                FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.accentSuccess.withValues(alpha: 0.16),
                    foregroundColor: AppTheme.accentSuccess,
                  ),
                  icon: const Icon(Icons.add_photo_alternate_rounded, size: 18),
                  label: const Text('Pick from Gallery', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                  onPressed: () async {
                    final res = await NativeBridge.pickWallpaperImages();
                    if (res != null) {
                      setState(() => _galleryUris = res);
                      await _loadMissingThumbs(res);
                    }
                  },
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_galleryUris.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppTheme.surfaceElevated.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppTheme.border),
                ),
                child: const Text(
                  'Tap "Pick from Gallery" to select multiple wallpapers to shuffle.',
                  style: TextStyle(fontSize: 12.5, color: AppTheme.textSecondary),
                ),
              )
            else
              SizedBox(
                height: 86,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _galleryUris.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (_, idx) {
                    final uri = _galleryUris[idx];
                    final bytes = _thumbs[uri];
                    return Stack(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            width: 66,
                            height: 86,
                            color: AppTheme.surfaceElevated,
                            child: bytes != null
                                ? Image.memory(bytes, fit: BoxFit.cover)
                                : const Icon(Icons.image_outlined, color: AppTheme.textSecondary),
                          ),
                        ),
                        Positioned(
                          top: 3,
                          right: 3,
                          child: GestureDetector(
                            onTap: () async {
                              final updated = await NativeBridge.removeWallpaperImage(uri);
                              setState(() => _galleryUris = updated);
                            },
                            child: Container(
                              padding: const EdgeInsets.all(2),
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
                color: AppTheme.surfaceElevated.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppTheme.border),
              ),
              child: Row(
                children: [
                  const Icon(Icons.folder_rounded, color: AppTheme.accentWarning, size: 28),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _folderUri.isEmpty ? 'No folder selected' : _folderName,
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppTheme.textPrimary),
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          _folderUri.isEmpty
                              ? 'Includes all images inside folder & subfolders'
                              : '$_folderImageCount images detected in folder',
                          style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                        ),
                      ],
                    ),
                  ),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.accentWarning,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    onPressed: () async {
                      final res = await NativeBridge.pickWallpaperFolder();
                      if (res != null && mounted) {
                        setState(() {
                          _folderUri = (res['folderUri'] as String?) ?? '';
                          _folderName = (res['folderName'] as String?) ?? 'Selected Folder';
                          _folderImageCount = (res['folderImageCount'] as int?) ?? 0;
                        });
                      }
                    },
                    child: const Text('Choose', style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 18),
          const Text('Change Interval',
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: AppTheme.textPrimary)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _intervals.map((item) {
              final mins = item.$1;
              final label = item.$2;
              final selected = _intervalMinutes == mins;
              return ChoiceChip(
                label: Text(label),
                selected: selected,
                selectedColor: AppTheme.primaryVolume.withValues(alpha: 0.2),
                backgroundColor: AppTheme.surfaceElevated,
                labelStyle: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: selected ? AppTheme.primaryVolume : AppTheme.textSecondary,
                ),
                onSelected: (_) async {
                  setState(() => _intervalMinutes = mins);
                  await _saveConfig();
                },
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Shuffle Random Order', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
            subtitle: const Text('Turn off to cycle through images in order',
                style: TextStyle(fontSize: 11.5, color: AppTheme.textSecondary)),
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

  Widget _buildDayWiseCard() {
    final todayIso = DateTime.now().weekday.toString();

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: AppTheme.cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Day-Wise Wallpapers (Mon – Sun)',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppTheme.textPrimary)),
          const SizedBox(height: 4),
          const Text(
            'Set a dedicated wallpaper for each day of the week.',
            style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
          ),
          const SizedBox(height: 14),
          ..._weekDays.map((entry) {
            final dayKey = entry.$1;
            final dayName = entry.$2;
            final uri = _dayUris[dayKey] ?? '';
            final bytes = uri.isNotEmpty ? _thumbs[uri] : null;
            final isToday = dayKey == todayIso;

            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: isToday ? AppTheme.primaryVolume.withValues(alpha: 0.1) : AppTheme.surfaceElevated.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: isToday ? AppTheme.primaryVolume.withValues(alpha: 0.5) : AppTheme.border),
              ),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      width: 40,
                      height: 50,
                      color: AppTheme.surface,
                      child: bytes != null
                          ? Image.memory(bytes, fit: BoxFit.cover)
                          : const Icon(Icons.image_outlined, size: 18, color: AppTheme.textTertiary),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              dayName,
                              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppTheme.textPrimary),
                            ),
                            if (isToday) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                decoration: BoxDecoration(
                                  color: AppTheme.primaryVolume.withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: const Text('TODAY',
                                    style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: AppTheme.primaryVolume)),
                              ),
                            ],
                          ],
                        ),
                        Text(
                          uri.isEmpty ? 'Not assigned' : 'Wallpaper ready',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: uri.isEmpty ? AppTheme.textTertiary : AppTheme.accentSuccess,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (uri.isNotEmpty)
                    IconButton(
                      icon: const Icon(Icons.close_rounded, size: 18, color: AppTheme.textSecondary),
                      onPressed: () async {
                        final updated = await NativeBridge.clearDayWallpaper(dayKey);
                        setState(() => _dayUris = updated);
                      },
                    ),
                  FilledButton.tonal(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.surface,
                      foregroundColor: AppTheme.primaryVolume,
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
}
