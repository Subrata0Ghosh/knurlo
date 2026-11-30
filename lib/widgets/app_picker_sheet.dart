import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../services/native_bridge.dart';
import '../theme/app_theme.dart';
import 'modemint_components.dart';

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
      backgroundColor: AppTheme.of(context).background,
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
    final c = AppTheme.of(context);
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
            decoration: BoxDecoration(color: c.border, borderRadius: BorderRadius.circular(10)),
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
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: c.textPrimary),
                      ),
                      const SizedBox(height: 2),
                      Text(widget.subtitle, style: TextStyle(fontSize: 12, color: c.textSecondary)),
                    ],
                  ),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: c.mint,
                    foregroundColor: const Color(0xFF062018),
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
              style: TextStyle(color: c.textPrimary, fontSize: 14),
              decoration: InputDecoration(
                hintText: 'Search installed apps...',
                hintStyle: TextStyle(color: c.textMuted),
                prefixIcon: Icon(Icons.search_rounded, color: c.textSecondary, size: 20),
                filled: true,
                fillColor: c.surface,
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: c.border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: c.border),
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
                _filterChip(c, 'Social', 'social'),
                const SizedBox(width: 8),
                _filterChip(c, 'All Apps', 'all'),
                const SizedBox(width: 8),
                _filterChip(c, 'Payments', 'payment'),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: _loading
                ? Center(child: CircularProgressIndicator(color: c.mint))
                : items.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(20),
                        child: EmptyState(
                          icon: Icons.apps_outlined,
                          title: 'No Matching Apps',
                          message: 'Try switching to "All Apps" or clearing your search.',
                          actionLabel: 'Show All Apps',
                          onAction: () => setState(() => _filter = 'all'),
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
                                color: isSelected ? c.mint.withValues(alpha: 0.12) : c.surface,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: isSelected ? c.mint.withValues(alpha: 0.5) : c.border,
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
                                            color: c.surfaceElevated,
                                            child: Icon(Icons.apps_rounded, size: 18, color: c.textSecondary),
                                          ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          name,
                                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: c.textPrimary),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        Text(
                                          pkg,
                                          style: TextStyle(fontSize: 11, color: c.textMuted),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ],
                                    ),
                                  ),
                                  Icon(
                                    isSelected ? Icons.check_circle_rounded : Icons.circle_outlined,
                                    color: isSelected ? c.mint : c.textMuted,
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

  Widget _filterChip(ModeMintColors c, String label, String value) {
    final active = _filter == value;
    return GestureDetector(
      onTap: () => setState(() => _filter = value),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: active ? c.mint.withValues(alpha: 0.16) : c.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: active ? c.mint : c.border),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            color: active ? c.mint : c.textSecondary,
          ),
        ),
      ),
    );
  }
}
