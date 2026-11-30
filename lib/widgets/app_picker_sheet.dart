import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../services/native_bridge.dart';
import '../theme/app_theme.dart';

/// Clean bottom sheet to select installed apps from the user's device.
class AppPickerSheet extends StatefulWidget {
  final String title;
  final String subtitle;
  final Set<String> initialSelected;
  final String defaultFilter; // 'all', 'social', 'payment'

  const AppPickerSheet({
    super.key,
    required this.title,
    required this.subtitle,
    required this.initialSelected,
    this.defaultFilter = 'social',
  });

  static Future<Set<String>?> show(
    BuildContext context, {
    required String title,
    required String subtitle,
    required Set<String> initialSelected,
    String defaultFilter = 'social',
  }) {
    return showModalBottomSheet<Set<String>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => AppPickerSheet(
        title: title,
        subtitle: subtitle,
        initialSelected: initialSelected,
        defaultFilter: defaultFilter,
      ),
    );
  }

  @override
  State<AppPickerSheet> createState() => _AppPickerSheetState();
}

class _AppPickerSheetState extends State<AppPickerSheet> {
  List<Map<String, dynamic>> _apps = [];
  final Map<String, Uint8List?> _decodedIcons = {};
  late Set<String> _selected;
  String _search = '';
  late String _filter;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _selected = Set<String>.from(widget.initialSelected);
    _filter = widget.defaultFilter;
    _loadApps();
  }

  Future<void> _loadApps() async {
    final apps = await NativeBridge.getInstalledApps(includeIcons: false);
    if (!mounted) return;
    setState(() {
      _apps = apps;
      _loading = false;
    });

    // Lazy-load app icons in small batches so real phones with 200+ apps never lag or OOM
    final pkgs = apps
        .map((a) => a['packageName'] as String? ?? '')
        .where((p) => p.isNotEmpty)
        .toList();
    for (var i = 0; i < pkgs.length; i += 25) {
      if (!mounted) return;
      final batch = pkgs.sublist(i, (i + 25).clamp(0, pkgs.length));
      final icons = await NativeBridge.getAppIcons(batch);
      if (!mounted) return;
      if (icons.isNotEmpty) {
        setState(() {
          for (final entry in icons.entries) {
            try {
              _decodedIcons[entry.key] = base64Decode(entry.value);
            } catch (_) {}
          }
        });
      }
    }
  }

  List<Map<String, dynamic>> get _filteredApps {
    final q = _search.trim().toLowerCase();
    return _apps.where((app) {
      final isSocial = (app['isSocial'] as bool?) ?? false;
      final isPayment = (app['isPayment'] as bool?) ?? false;
      final pkg = (app['packageName'] as String?) ?? '';
      final name = (app['appName'] as String?) ?? '';

      if (_filter == 'social' && !isSocial && !_selected.contains(pkg)) return false;
      if (_filter == 'payment' && !isPayment && !_selected.contains(pkg)) return false;

      if (q.isEmpty) return true;
      return name.toLowerCase().contains(q) || pkg.toLowerCase().contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.of(context).size.height * 0.84;
    final items = _filteredApps;

    return SizedBox(
      height: height,
      child: Column(
        children: [
          const SizedBox(height: 10),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: AppTheme.border,
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.title,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        widget.subtitle,
                        style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                      ),
                    ],
                  ),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.primaryVolume,
                    foregroundColor: Colors.black,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: () => Navigator.pop(context, _selected),
                  child: Text('Done (${_selected.length})', style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: TextField(
              style: const TextStyle(color: AppTheme.textPrimary, fontSize: 14),
              decoration: InputDecoration(
                hintText: 'Search installed apps...',
                hintStyle: const TextStyle(color: AppTheme.textTertiary),
                prefixIcon: const Icon(Icons.search_rounded, color: AppTheme.textSecondary, size: 20),
                filled: true,
                fillColor: AppTheme.surface,
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: AppTheme.border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: AppTheme.border),
                ),
              ),
              onChanged: (v) => setState(() => _search = v),
            ),
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                _filterChip('Social', 'social'),
                const SizedBox(width: 8),
                _filterChip('All Apps', 'all'),
                const SizedBox(width: 8),
                _filterChip('Payments', 'payment'),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator(color: AppTheme.primaryVolume))
                : items.isEmpty
                    ? const Center(
                        child: Text(
                          'No matching apps found. Try "All Apps".',
                          style: TextStyle(color: AppTheme.textSecondary, fontSize: 13),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                        itemCount: items.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 6),
                        itemBuilder: (context, idx) {
                          final app = items[idx];
                          final pkg = (app['packageName'] as String?) ?? '';
                          final name = (app['appName'] as String?) ?? pkg;
                          final isSelected = _selected.contains(pkg);
                          final iconBytes = _decodedIcons[pkg];

                          return InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () {
                              setState(() {
                                if (isSelected) {
                                  _selected.remove(pkg);
                                } else {
                                  _selected.add(pkg);
                                }
                              });
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? AppTheme.primaryVolume.withValues(alpha: 0.12)
                                    : AppTheme.surface,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: isSelected
                                      ? AppTheme.primaryVolume.withValues(alpha: 0.5)
                                      : AppTheme.border,
                                ),
                              ),
                              child: Row(
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(10),
                                    child: iconBytes != null
                                        ? Image.memory(iconBytes, width: 34, height: 34, fit: BoxFit.cover)
                                        : Container(
                                            width: 34,
                                            height: 34,
                                            color: AppTheme.surfaceElevated,
                                            child: const Icon(Icons.apps_rounded, size: 18, color: AppTheme.textSecondary),
                                          ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          name,
                                          style: const TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w600,
                                            color: AppTheme.textPrimary,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        Text(
                                          pkg,
                                          style: const TextStyle(fontSize: 11, color: AppTheme.textTertiary),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ],
                                    ),
                                  ),
                                  Icon(
                                    isSelected ? Icons.check_circle_rounded : Icons.circle_outlined,
                                    color: isSelected ? AppTheme.primaryVolume : AppTheme.textTertiary,
                                    size: 22,
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }

  Widget _filterChip(String label, String value) {
    final active = _filter == value;
    return GestureDetector(
      onTap: () => setState(() => _filter = value),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: active ? AppTheme.primaryVolume.withValues(alpha: 0.18) : AppTheme.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: active ? AppTheme.primaryVolume : AppTheme.border),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            color: active ? AppTheme.primaryVolume : AppTheme.textSecondary,
          ),
        ),
      ),
    );
  }
}
