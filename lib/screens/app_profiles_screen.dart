import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../models/app_profile.dart';
import '../services/action_history_service.dart';
import '../services/native_bridge.dart';
import '../theme/app_theme.dart';
import '../widgets/modemint_components.dart';
import 'permission_centre_screen.dart';

/// Context-Aware Floating Console manager & per-app profile editor.
class AppProfilesScreen extends StatefulWidget {
  const AppProfilesScreen({super.key});

  @override
  State<AppProfilesScreen> createState() => _AppProfilesScreenState();
}

class _AppProfilesScreenState extends State<AppProfilesScreen> {
  bool _loading = true;
  bool _profilesEnabled = true;
  bool _hasAccessibility = false;
  bool _hasOverlay = false;
  String _activeForegroundPkg = '';
  String _activeProfileSource = 'default';

  AppControlProfile _defaultProfile = AppControlProfile.forPreset(
    packageName: AppControlProfile.defaultPackage,
    appName: 'Default Console Layout',
    preset: 'custom',
  );
  final Map<String, AppControlProfile> _profileMap = {};
  List<Map<String, dynamic>> _installedApps = [];
  final Map<String, Uint8List?> _iconCache = {};
  final Set<String> _iconFetchInFlight = {};

  String _searchQuery = '';
  String _filter = 'all'; // all, configured, excluded, payment

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    try {
      final perms = await NativeBridge.checkPermissions();
      final cfg = await NativeBridge.getAppProfilesConfig();
      final apps = await NativeBridge.getInstalledApps(includeIcons: false);

      final parsedMap = <String, AppControlProfile>{};
      final rawList = (cfg['profiles'] as List?) ?? [];
      for (final item in rawList) {
        if (item is Map) {
          final p = AppControlProfile.fromMap(item);
          if (p.packageName.isNotEmpty) {
            parsedMap[p.packageName] = p;
          }
        }
      }

      AppControlProfile defProf = _defaultProfile;
      if (cfg['defaultProfile'] is Map) {
        defProf = AppControlProfile.fromMap(
          Map<dynamic, dynamic>.from(cfg['defaultProfile'] as Map),
        ).copyWith(
          packageName: AppControlProfile.defaultPackage,
          appName: 'Default Console Layout',
        );
      }

      apps.sort((a, b) {
        final pkgA = (a['packageName'] as String?) ?? '';
        final pkgB = (b['packageName'] as String?) ?? '';
        final hasA = parsedMap.containsKey(pkgA) ? 0 : 1;
        final hasB = parsedMap.containsKey(pkgB) ? 0 : 1;
        if (hasA != hasB) return hasA.compareTo(hasB);
        return ((a['appName'] as String?) ?? '').toLowerCase().compareTo(
              ((b['appName'] as String?) ?? '').toLowerCase(),
            );
      });

      if (!mounted) return;
      setState(() {
        _hasAccessibility = perms['accessibility'] ?? false;
        _hasOverlay = perms['overlay'] ?? false;
        _profilesEnabled = (cfg['enabled'] as bool?) ?? true;
        _activeForegroundPkg = (cfg['activeForegroundPkg'] as String?) ?? '';
        _activeProfileSource = (cfg['activeProfileSource'] as String?) ?? 'default';
        _defaultProfile = defProf;
        _profileMap
          ..clear()
          ..addAll(parsedMap);
        _installedApps = apps;
      });
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _toggleProfilesEnabled(bool enabled) async {
    setState(() => _profilesEnabled = enabled);
    await NativeBridge.setContextProfilesEnabled(enabled);
    await ActionHistoryService.recordEvent(
      actionName: enabled ? 'Context App Profiles Enabled' : 'Context App Profiles Paused',
      category: HistoryCategory.profile,
      triggerSource: TriggerSource.manual,
      relatedRule: 'Context Console',
      details: enabled
          ? 'Floating console adapts to foreground apps'
          : 'Floating console locked to Default Layout across all apps',
    );
  }

  void _scheduleIconFetch(String packageName) {
    if (_iconCache.containsKey(packageName) || _iconFetchInFlight.contains(packageName)) {
      return;
    }
    _iconFetchInFlight.add(packageName);
    Future.microtask(() async {
      try {
        final icons = await NativeBridge.getAppIcons([packageName]);
        final b64 = icons[packageName];
        if (!mounted) return;
        setState(() {
          _iconCache[packageName] = (b64 != null && b64.isNotEmpty) ? base64Decode(b64) : null;
        });
      } catch (_) {
        _iconCache[packageName] = null;
      } finally {
        _iconFetchInFlight.remove(packageName);
      }
    });
  }

  List<Map<String, dynamic>> get _filteredApps {
    final q = _searchQuery.trim().toLowerCase();
    return _installedApps.where((app) {
      final pkg = (app['packageName'] as String?) ?? '';
      final name = (app['appName'] as String?) ?? '';
      final isPayment = (app['isPayment'] as bool?) ?? false;
      final profile = _profileMap[pkg];

      if (q.isNotEmpty &&
          !name.toLowerCase().contains(q) &&
          !pkg.toLowerCase().contains(q)) {
        return false;
      }
      switch (_filter) {
        case 'configured':
          return profile != null;
        case 'excluded':
          return profile != null && profile.visibilityMode == 'exclude';
        case 'payment':
          return isPayment || (profile?.preset == 'payment');
        default:
          return true;
      }
    }).toList();
  }

  Future<void> _openEditor({
    required String packageName,
    required String appName,
    bool isPaymentProtected = false,
  }) async {
    final isDefault = packageName == AppControlProfile.defaultPackage;
    final existing = isDefault ? _defaultProfile : _profileMap[packageName];
    final initial = existing ??
        AppControlProfile.forPreset(
          packageName: packageName,
          appName: appName,
          preset: isPaymentProtected ? 'payment' : 'custom',
        );

    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => _ProfileEditorScreen(
          initialProfile: initial,
          existingProfile: existing,
          isDefaultProfile: isDefault,
          isPaymentProtected: isPaymentProtected,
          appIconBytes: _iconCache[packageName],
        ),
      ),
    );
    if (result == true) {
      await _loadData();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    final filtered = _filteredApps;

    return Scaffold(
      appBar: ModeMintAppBar(
        title: 'App Profiles',
        subtitle: 'Context-aware floating console per application',
        accentIndicator: c.signal,
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator(color: c.signal))
          : RefreshIndicator(
              onRefresh: _loadData,
              color: c.signal,
              child: CustomScrollView(
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(18, 12, 18, 10),
                    sliver: SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildMasterConsoleHeader(c),
                          if (!_hasAccessibility) ...[
                            const SizedBox(height: 12),
                            _buildA11yNotice(c),
                          ],
                          const SizedBox(height: 18),
                          StudioSectionLabel(
                            index: '01',
                            title: 'Default Console Fallback',
                            accentColor: c.signal,
                          ),
                          const SizedBox(height: 8),
                          _buildDefaultProfileTile(c),
                          const SizedBox(height: 18),
                          StudioSectionLabel(
                            index: '02',
                            title: 'Installed App Directory',
                            accentColor: c.cobalt,
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            decoration: InputDecoration(
                              hintText: 'Search apps or package name...',
                              prefixIcon: Icon(Icons.search_rounded, color: c.textSecondary, size: 20),
                              isDense: true,
                            ),
                            onChanged: (v) => setState(() => _searchQuery = v),
                          ),
                          const SizedBox(height: 10),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                _filterChip(c, 'all', 'All (${_installedApps.length})'),
                                const SizedBox(width: 8),
                                _filterChip(c, 'configured', 'Configured (${_profileMap.length})'),
                                const SizedBox(width: 8),
                                _filterChip(
                                  c,
                                  'excluded',
                                  'Excluded (${_profileMap.values.where((p) => p.visibilityMode == 'exclude').length})',
                                ),
                                const SizedBox(width: 8),
                                _filterChip(c, 'payment', 'Payment Apps'),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (filtered.isEmpty)
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(18, 16, 18, 36),
                      sliver: SliverToBoxAdapter(
                        child: EmptyState(
                          icon: Icons.apps_outage_outlined,
                          title: 'No Matching Apps',
                          message: 'Try clearing your search or switching back to All Apps.',
                          actionLabel: 'Reset Filter',
                          onAction: () => setState(() {
                            _searchQuery = '';
                            _filter = 'all';
                          }),
                        ),
                      ),
                    )
                  else
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(18, 4, 18, 32),
                      sliver: SliverList.separated(
                        itemCount: filtered.length,
                        separatorBuilder: (_, _) => Divider(height: 1, color: c.border),
                        itemBuilder: (context, idx) {
                          final app = filtered[idx];
                          final pkg = (app['packageName'] as String?) ?? '';
                          final name = (app['appName'] as String?) ?? pkg;
                          final isPayment = (app['isPayment'] as bool?) ?? false;
                          _scheduleIconFetch(pkg);
                          final prof = _profileMap[pkg];

                          return _buildAppRow(
                            c,
                            packageName: pkg,
                            appName: name,
                            isPayment: isPayment,
                            profile: prof,
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
    );
  }

  Widget _buildMasterConsoleHeader(KnurloColors c) {
    final activeColor = _profilesEnabled ? c.signal : c.textMuted;
    return StudioSheet(
      leftAccent: activeColor,
      padding: const EdgeInsets.all(14),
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
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                          decoration: BoxDecoration(
                            color: _profilesEnabled ? c.signal : c.surfaceElevated,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            _profilesEnabled ? 'CONTEXT ACTIVE' : 'DEFAULT ONLY',
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: _profilesEnabled ? Colors.white : c.textSecondary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            '${_profileMap.length} customized',
                            style: AppTheme.monoReadout(context, size: 11.5, color: c.textSecondary),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'App-Aware Floating Console',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: c.textPrimary),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _activeForegroundPkg.isNotEmpty
                          ? 'Last context: $_activeForegroundPkg ($_activeProfileSource)'
                          : 'Automatically swaps action keys, opacity & Keep Awake per foreground app.',
                      style: TextStyle(fontSize: 11.5, color: c.textSecondary),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              Switch(
                value: _profilesEnabled,
                onChanged: _toggleProfilesEnabled,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildA11yNotice(KnurloColors c) {
    return StudioSheet(
      leftAccent: c.ochre,
      backgroundColor: c.secondaryBackground,
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.accessibility_new_rounded, color: c.ochre, size: 19),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Accessibility needed for automatic switching',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: c.textPrimary),
                ),
                const SizedBox(height: 3),
                Text(
                  _hasOverlay
                      ? 'Overlay permission is active for Default Layout, but package detection needs Accessibility enabled. Screen content and passwords are never read.'
                      : 'Enable Accessibility Service to detect foreground app changes and launch the floating console.',
                  style: TextStyle(fontSize: 11.5, color: c.textSecondary, height: 1.35),
                ),
                const SizedBox(height: 6),
                GestureDetector(
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const PermissionCentreScreen()),
                  ).then((_) => _loadData()),
                  child: Text(
                    'Open Permission Centre ->',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: c.signal,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDefaultProfileTile(KnurloColors c) {
    final enabledCount = _defaultProfile.enabledActions.length;
    return StudioSheet(
      padding: const EdgeInsets.all(14),
      onTap: () => _openEditor(
        packageName: AppControlProfile.defaultPackage,
        appName: 'Default Console Layout',
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: c.surfaceElevated,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: c.border),
            ),
            child: Icon(Icons.tune_rounded, color: c.signal, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Default Console Layout',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: c.textPrimary),
                ),
                const SizedBox(height: 2),
                Text(
                  '$enabledCount actions active • Fallback for unconfigured apps',
                  style: TextStyle(fontSize: 11.5, color: c.textSecondary),
                ),
              ],
            ),
          ),
          Text(
            'EDIT',
            style: AppTheme.monoReadout(context, size: 11, color: c.signal),
          ),
          const SizedBox(width: 4),
          Icon(Icons.chevron_right_rounded, color: c.textMuted, size: 18),
        ],
      ),
    );
  }

  Widget _filterChip(KnurloColors c, String id, String label) {
    final active = _filter == id;
    return GestureDetector(
      onTap: () => setState(() => _filter = id),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: active ? c.textPrimary : c.surface,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: active ? c.textPrimary : c.border),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: active ? c.surface : c.textSecondary,
          ),
        ),
      ),
    );
  }

  Widget _buildAppRow(
    KnurloColors c, {
    required String packageName,
    required String appName,
    required bool isPayment,
    required AppControlProfile? profile,
  }) {
    final iconBytes = _iconCache[packageName];

    String statusLabel = 'DEFAULT';
    Color statusColor = c.textMuted;
    String subtitle = packageName;

    if (isPayment) {
      statusLabel = 'PAY SHIELD';
      statusColor = c.cobalt;
      subtitle = 'Protected by Payment Shield (auto-hides overlay)';
    } else if (profile != null) {
      if (profile.visibilityMode == 'exclude') {
        statusLabel = 'EXCLUDED';
        statusColor = c.crimson;
        subtitle = 'Console & overlays excluded in this app';
      } else if (profile.visibilityMode == 'hide') {
        statusLabel = 'HIDDEN';
        statusColor = c.ochre;
        subtitle = 'Console auto-hides while open';
      } else {
        final presetTag = profile.preset.toUpperCase();
        final activeKeys = profile.enabledActions.length;
        statusLabel = '$presetTag · $activeKeys';
        statusColor = c.sage;
        final extras = <String>[
          if (profile.autoKeepAwake) 'Awake',
          if (profile.autoExtraDim) 'Extra Dim',
        ];
        subtitle = extras.isEmpty
            ? profile.enabledActions.take(4).map((e) => actionMetaById(e.id).shortLabel).join(', ')
            : '${extras.join(" • ")} • $activeKeys keys';
      }
    }

    return InkWell(
      onTap: () => _openEditor(
        packageName: packageName,
        appName: appName,
        isPaymentProtected: isPayment,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 11),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: iconBytes != null
                  ? Image.memory(iconBytes, width: 38, height: 38, fit: BoxFit.cover)
                  : Container(
                      width: 38,
                      height: 38,
                      color: c.surfaceElevated,
                      alignment: Alignment.center,
                      child: Icon(Icons.android_rounded, size: 20, color: c.textMuted),
                    ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    appName,
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: c.textPrimary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(fontSize: 11.5, color: c.textSecondary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              decoration: BoxDecoration(
                color: statusColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: statusColor.withValues(alpha: 0.35)),
              ),
              child: Text(
                statusLabel,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: statusColor,
                ),
              ),
            ),
            const SizedBox(width: 4),
            Icon(Icons.chevron_right_rounded, color: c.textMuted, size: 18),
          ],
        ),
      ),
    );
  }
}

class _ProfileEditorScreen extends StatefulWidget {
  final AppControlProfile initialProfile;
  final AppControlProfile? existingProfile;
  final bool isDefaultProfile;
  final bool isPaymentProtected;
  final Uint8List? appIconBytes;

  const _ProfileEditorScreen({
    required this.initialProfile,
    required this.existingProfile,
    required this.isDefaultProfile,
    required this.isPaymentProtected,
    this.appIconBytes,
  });

  @override
  State<_ProfileEditorScreen> createState() => _ProfileEditorScreenState();
}

class _ProfileEditorScreenState extends State<_ProfileEditorScreen> {
  late AppControlProfile _draft;
  bool _saving = false;

  static const _presets = [
    ('video', 'Video', Icons.play_circle_outline_rounded),
    ('navigation', 'Navigation', Icons.navigation_outlined),
    ('reading', 'Reading', Icons.menu_book_outlined),
    ('gaming', 'Gaming', Icons.sports_esports_outlined),
    ('payment', 'Payment', Icons.verified_user_outlined),
    ('custom', 'Custom', Icons.tune_rounded),
  ];

  @override
  void initState() {
    super.initState();
    _draft = widget.initialProfile;
  }

  void _applyPreset(String preset) {
    final generated = AppControlProfile.forPreset(
      packageName: _draft.packageName,
      appName: _draft.appName,
      preset: preset,
    );
    setState(() => _draft = generated);
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await NativeBridge.saveAppProfile(_draft.toMap());
      final snapId = await ActionHistoryService.saveRestoreSnapshot(
        kind: 'app_profile',
        label: _draft.appName,
        items: const [],
        activeModeName: _draft.packageName,
        previousAppProfileMap: widget.existingProfile?.toMap(),
      );
      await ActionHistoryService.recordEvent(
        actionName: 'Saved ${_draft.appName} Profile',
        category: HistoryCategory.profile,
        triggerSource: TriggerSource.manual,
        relatedRule: '${_draft.preset} (${_draft.visibilityMode})',
        details: '${_draft.enabledActions.length} actions enabled',
        reversible: true,
        undoSnapshotId: snapId,
      );
      if (mounted) Navigator.pop(context, true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _resetToDefault() async {
    if (widget.isDefaultProfile) {
      _applyPreset('custom');
      return;
    }
    final ok = await ConfirmationBottomSheet.show(
      context,
      icon: Icons.restart_alt_rounded,
      title: 'Reset ${widget.initialProfile.appName}?',
      body: 'Removes custom console rules for this app so it inherits your Default Console Layout.',
      confirmLabel: 'Reset to Default',
    );
    if (!ok) return;

    setState(() => _saving = true);
    try {
      await NativeBridge.deleteAppProfile(_draft.packageName);
      final snapId = await ActionHistoryService.saveRestoreSnapshot(
        kind: 'app_profile',
        label: _draft.appName,
        items: const [],
        activeModeName: _draft.packageName,
        previousAppProfileMap: widget.existingProfile?.toMap(),
      );
      await ActionHistoryService.recordEvent(
        actionName: 'Reset ${_draft.appName} to Default',
        category: HistoryCategory.profile,
        triggerSource: TriggerSource.manual,
        relatedRule: _draft.packageName,
        details: 'Restored inheritance from Default Console Layout',
        reversible: widget.existingProfile != null,
        undoSnapshotId: widget.existingProfile != null ? snapId : null,
      );
      if (mounted) Navigator.pop(context, true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    final showActionsEditor = _draft.visibilityMode == 'show';

    return Scaffold(
      appBar: ModeMintAppBar(
        title: widget.isDefaultProfile ? 'Default Console' : _draft.appName,
        subtitle: widget.isDefaultProfile ? 'Fallback profile' : _draft.packageName,
        accentIndicator: c.signal,
        actions: [
          TextButton(
            onPressed: _saving ? null : _resetToDefault,
            child: Text(
              'Reset',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: c.textSecondary),
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 14),
          child: GradientPillButton(
            label: _saving ? 'Saving...' : 'Save App Profile',
            icon: Icons.check_rounded,
            onPressed: _saving ? null : _save,
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
        children: [
          _buildIdentityAndPreview(c),
          if (widget.isPaymentProtected) ...[
            const SizedBox(height: 12),
            StudioSheet(
              leftAccent: c.cobalt,
              backgroundColor: c.secondaryBackground,
              padding: const EdgeInsets.all(12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.verified_user_outlined, color: c.cobalt, size: 18),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Payment Shield Priority: While banking/UPI protection is active, Knurlo automatically hides overlays and restores them once you leave.',
                      style: TextStyle(fontSize: 12, color: c.textPrimary, height: 1.35),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 18),

          StudioSectionLabel(index: '01', title: 'Preset Blueprint', accentColor: c.signal),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _presets.map((p) {
              final active = _draft.preset == p.$1;
              return GestureDetector(
                onTap: () => _applyPreset(p.$1),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                  decoration: BoxDecoration(
                    color: active ? c.signal : c.surface,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: active ? c.signal : c.border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(p.$3, size: 14, color: active ? Colors.white : c.textSecondary),
                      const SizedBox(width: 6),
                      Text(
                        p.$2,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: active ? Colors.white : c.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 18),

          StudioSectionLabel(index: '02', title: 'Visibility & Privacy Behavior', accentColor: c.cobalt),
          const SizedBox(height: 10),
          _buildVisibilitySelector(c),
          const SizedBox(height: 18),

          if (showActionsEditor) ...[
            StudioSectionLabel(index: '03', title: 'Appearance & Display Behavior', accentColor: c.ochre),
            const SizedBox(height: 10),
            _buildAppearanceCard(c),
            const SizedBox(height: 18),

            StudioSectionLabel(
              index: '04',
              title: 'Console Keys (Drag to Reorder)',
              accentColor: c.sage,
            ),
            const SizedBox(height: 6),
            Text(
              'Choose active actions and drag handles to set the 3-column floating console grid order.',
              style: TextStyle(fontSize: 11.5, color: c.textSecondary),
            ),
            const SizedBox(height: 10),
            _buildActionsReorderList(c),
          ],
        ],
      ),
    );
  }

  Widget _buildIdentityAndPreview(KnurloColors c) {
    final enabled = _draft.enabledActions;
    final hidden = _draft.visibilityMode != 'show';

    return StudioSheet(
      leftAccent: hidden ? c.crimson : c.signal,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(9),
                child: widget.appIconBytes != null
                    ? Image.memory(widget.appIconBytes!, width: 42, height: 42, fit: BoxFit.cover)
                    : Container(
                        width: 42,
                        height: 42,
                        color: c.surfaceElevated,
                        alignment: Alignment.center,
                        child: Icon(
                          widget.isDefaultProfile ? Icons.tune_rounded : Icons.android_rounded,
                          color: c.signal,
                          size: 22,
                        ),
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _draft.appName,
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: c.textPrimary),
                    ),
                    Text(
                      hidden
                          ? (_draft.visibilityMode == 'exclude'
                              ? 'App Excluded • Zero overlay interference'
                              : 'Hidden in App • Pill suppressed')
                          : '${enabled.length} keys • Size: ${_draft.pillSize.toUpperCase()}',
                      style: TextStyle(fontSize: 11.5, color: c.textSecondary),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF141614),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: c.border),
            ),
            child: hidden
                ? Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.visibility_off_outlined, color: c.crimson, size: 16),
                      const SizedBox(width: 8),
                      Text(
                        _draft.visibilityMode == 'exclude'
                            ? 'EXCLUDED: CONSOLE OFF'
                            : 'HIDDEN WHILE APP ACTIVE',
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          color: Colors.white70,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  )
                : enabled.isEmpty
                    ? const Center(
                        child: Text(
                          'NO ACTIONS ENABLED — CAPSULE LOCK ONLY',
                          style: TextStyle(
                            fontFamily: 'monospace',
                            color: Colors.white60,
                            fontSize: 11,
                          ),
                        ),
                      )
                    : Opacity(
                        opacity: _draft.activeOpacity < 0 ? 0.92 : _draft.activeOpacity.clamp(0.3, 1.0),
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: enabled.map((item) {
                            final meta = actionMetaById(item.id);
                            return Container(
                              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                              decoration: BoxDecoration(
                                color: const Color(0xFF232622),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: Colors.white12),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(meta.icon, size: 13, color: c.signal),
                                  const SizedBox(width: 5),
                                  Text(
                                    meta.shortLabel,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                        ),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildVisibilitySelector(KnurloColors c) {
    final options = [
      ('show', 'Show Console', 'Use custom controls when this app opens'),
      ('hide', 'Hide in App', 'Temporarily hide floating capsule in this app'),
      if (!widget.isDefaultProfile)
        ('exclude', 'Exclude App', 'Never show overlay, Keep Awake or Extra Dim here'),
    ];

    return StudioSheet(
      padding: EdgeInsets.zero,
      child: Column(
        children: options.asMap().entries.map((entry) {
          final i = entry.key;
          final o = entry.value;
          final selected = _draft.visibilityMode == o.$1;
          return Column(
            children: [
              InkWell(
                onTap: () => setState(() => _draft = _draft.copyWith(visibilityMode: o.$1)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                  child: Row(
                    children: [
                      Icon(
                        selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                        size: 18,
                        color: selected ? c.signal : c.textMuted,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(o.$2,
                                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: c.textPrimary)),
                            Text(o.$3, style: TextStyle(fontSize: 11.5, color: c.textSecondary)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (i < options.length - 1) Divider(height: 1, color: c.border),
            ],
          );
        }).toList(),
      ),
    );
  }

  Widget _buildAppearanceCard(KnurloColors c) {
    final sizes = [('inherit', 'Inherit'), ('small', 'Small'), ('medium', 'Medium'), ('large', 'Large')];
    final customOpacity = _draft.activeOpacity >= 0;

    return StudioSheet(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('CAPSULE SCALE', style: AppTheme.studioLabel(context, size: 10)),
          const SizedBox(height: 8),
          Row(
            children: sizes.map((s) {
              final active = _draft.pillSize == s.$1;
              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: GestureDetector(
                    onTap: () => setState(() => _draft = _draft.copyWith(pillSize: s.$1)),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        color: active ? c.textPrimary : c.background,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: active ? c.textPrimary : c.border),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        s.$2,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: active ? c.surface : c.textPrimary,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
          Divider(height: 1, color: c.border),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Custom Active Opacity',
                        style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: c.textPrimary)),
                    Text(
                      customOpacity
                          ? 'Pinned to ${(_draft.activeOpacity * 100).round()}% for this app'
                          : 'Inheriting global console opacity',
                      style: TextStyle(fontSize: 11.5, color: c.textSecondary),
                    ),
                  ],
                ),
              ),
              Switch(
                value: customOpacity,
                onChanged: (v) => setState(() => _draft = _draft.copyWith(activeOpacity: v ? 0.72 : -1.0)),
              ),
            ],
          ),
          if (customOpacity)
            Slider(
              value: _draft.activeOpacity.clamp(0.30, 1.0),
              min: 0.30,
              max: 1.0,
              divisions: 14,
              onChanged: (v) => setState(() => _draft = _draft.copyWith(activeOpacity: v)),
            ),
          Divider(height: 1, color: c.border),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('Auto Keep Screen Awake',
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: c.textPrimary)),
            subtitle: Text('Prevents screen sleep while this app is active (clears on exit)',
                style: TextStyle(fontSize: 11.5, color: c.textSecondary)),
            value: _draft.autoKeepAwake,
            onChanged: (v) => setState(() => _draft = _draft.copyWith(autoKeepAwake: v)),
          ),
          Divider(height: 1, color: c.border),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('Auto Extra Dim Filter',
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: c.textPrimary)),
            subtitle: Text('Applies low-light comfort overlay automatically without changing global default',
                style: TextStyle(fontSize: 11.5, color: c.textSecondary)),
            value: _draft.autoExtraDim,
            onChanged: (v) => setState(() => _draft = _draft.copyWith(autoExtraDim: v)),
          ),
          if (_draft.autoExtraDim) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('PROFILE DIM INTENSITY', style: AppTheme.studioLabel(context, size: 10)),
                Text('${(_draft.extraDimOpacity * 100).round()}%',
                    style: AppTheme.monoReadout(context, size: 11.5, color: c.signal)),
              ],
            ),
            Slider(
              value: _draft.extraDimOpacity.clamp(0.15, 0.70),
              min: 0.15,
              max: 0.70,
              divisions: 11,
              onChanged: (v) => setState(() => _draft = _draft.copyWith(extraDimOpacity: v)),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildActionsReorderList(KnurloColors c) {
    final items = List<ProfileActionEntry>.from(_draft.actions);

    return StudioSheet(
      padding: EdgeInsets.zero,
      child: ReorderableListView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        buildDefaultDragHandles: false,
        itemCount: items.length,
        onReorder: (oldIndex, newIndex) {
          setState(() {
            var target = newIndex;
            if (target > oldIndex) target -= 1;
            final moved = items.removeAt(oldIndex);
            items.insert(target, moved);
            _draft = _draft.copyWith(actions: items);
          });
        },
        itemBuilder: (context, index) {
          final entry = items[index];
          final meta = actionMetaById(entry.id);
          return Container(
            key: ValueKey(entry.id),
            decoration: BoxDecoration(
              border: index < items.length - 1
                  ? Border(bottom: BorderSide(color: c.border, width: 1))
                  : null,
            ),
            child: ListTile(
              dense: true,
              leading: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ReorderableDragStartListener(
                    index: index,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Icon(Icons.drag_indicator_rounded, color: c.textMuted, size: 20),
                    ),
                  ),
                  Icon(meta.icon, size: 19, color: entry.enabled ? c.signal : c.textMuted),
                ],
              ),
              title: Text(
                meta.label,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: entry.enabled ? c.textPrimary : c.textSecondary,
                ),
              ),
              subtitle: Text(
                meta.description,
                style: TextStyle(fontSize: 11, color: c.textMuted),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: Switch(
                value: entry.enabled,
                onChanged: (v) {
                  setState(() {
                    items[index] = entry.copyWith(enabled: v);
                    _draft = _draft.copyWith(actions: items);
                  });
                },
              ),
            ),
          );
        },
      ),
    );
  }
}
