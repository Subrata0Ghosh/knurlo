import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../config/app_branding.dart';
import '../models/smart_mode.dart';
import '../services/action_history_service.dart';
import '../services/native_bridge.dart';
import '../theme/app_theme.dart';
import '../widgets/modemint_components.dart';

class DiagnosticsScreen extends StatefulWidget {
  const DiagnosticsScreen({super.key});

  @override
  State<DiagnosticsScreen> createState() => _DiagnosticsScreenState();
}

class _DiagnosticsScreenState extends State<DiagnosticsScreen> with WidgetsBindingObserver {
  bool _loading = true;
  bool _runningProbe = false;
  List<Map<String, dynamic>> _components = [];
  Map<String, dynamic> _scheduler = {};
  List<Map<String, dynamic>> _recentErrors = [];
  Map<String, dynamic> _device = {};
  String _selectedOem = 'Other Android';
  String? _activeSmartMode;

  static const List<String> _oemBrands = [
    'Samsung',
    'Xiaomi / Redmi / POCO',
    'OnePlus',
    'OPPO',
    'Vivo',
    'Realme',
    'Motorola',
    'Other Android',
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadSnapshot();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _loadSnapshot();
    }
  }

  Future<void> _loadSnapshot() async {
    setState(() => _loading = true);
    try {
      final mode = await SmartModeController.getActiveMode();
      final snap = await NativeBridge.getReliabilitySnapshot(activeSmartMode: mode?.name);

      final comps = ((snap['components'] as List?) ?? [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      final sched = snap['scheduler'] is Map
          ? Map<String, dynamic>.from(snap['scheduler'] as Map)
          : <String, dynamic>{};
      final errs = ((snap['recentErrors'] as List?) ?? [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      final dev = snap['device'] is Map
          ? Map<String, dynamic>.from(snap['device'] as Map)
          : <String, dynamic>{};

      if (!mounted) return;
      setState(() {
        _activeSmartMode = mode?.name;
        _components = comps;
        _scheduler = sched;
        _recentErrors = errs;
        _device = dev;
        _selectedOem = _detectOem((dev['manufacturer'] as String?) ?? '');
      });
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _detectOem(String manufacturer) {
    final m = manufacturer.toLowerCase();
    if (m.contains('samsung')) return 'Samsung';
    if (m.contains('xiaomi') || m.contains('redmi') || m.contains('poco')) {
      return 'Xiaomi / Redmi / POCO';
    }
    if (m.contains('oneplus')) return 'OnePlus';
    if (m.contains('oppo')) return 'OPPO';
    if (m.contains('vivo') || m.contains('iqoo')) return 'Vivo';
    if (m.contains('realme')) return 'Realme';
    if (m.contains('motorola') || m.contains('moto')) return 'Motorola';
    return 'Other Android';
  }

  Future<void> _runProbe(String componentId, String title) async {
    if (_runningProbe) return;
    setState(() => _runningProbe = true);
    try {
      final res = await NativeBridge.runDiagnosticProbe(componentId);
      final ok = (res['ok'] as bool?) ?? false;
      final detail = (res['detail'] as String?) ?? 'Probe completed';
      await ActionHistoryService.recordEvent(
        actionName: 'Self-Check: $title',
        category: HistoryCategory.reliability,
        triggerSource: TriggerSource.manual,
        relatedRule: componentId,
        result: ok ? 'success' : 'failed',
        details: detail,
      );
      await _loadSnapshot();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$title: $detail')),
      );
    } finally {
      if (mounted) setState(() => _runningProbe = false);
    }
  }

  Future<void> _previewDiagnosticReport() async {
    final jsonStr = await NativeBridge.generateDiagnosticReport(
      appVersion: AppBranding.version,
      activeSmartMode: _activeSmartMode,
    );
    if (!mounted) return;
    final c = AppTheme.of(context);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: c.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(18, 14, 18, MediaQuery.of(ctx).viewInsets.bottom + 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Sanitized Diagnostic Report',
                    style: AppTheme.editorialDisplay(ctx, size: 20),
                  ),
                ),
                IconButton(
                  icon: Icon(Icons.close_rounded, color: c.textSecondary),
                  onPressed: () => Navigator.pop(ctx),
                ),
              ],
            ),
            Text(
              'Contains zero passwords, messages, app usage lists, notifications, or personal identifiers.',
              style: TextStyle(fontSize: 11.5, color: c.textSecondary),
            ),
            const SizedBox(height: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 280),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: c.background,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: c.border),
                ),
                child: SingleChildScrollView(
                  child: SelectableText(
                    jsonStr,
                    style: TextStyle(fontFamily: 'monospace', fontSize: 10.5, color: c.textPrimary),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            GradientPillButton(
              label: 'Copy Diagnostic JSON',
              icon: Icons.copy_rounded,
              onPressed: () async {
                final messenger = ScaffoldMessenger.of(context);
                await Clipboard.setData(ClipboardData(text: jsonStr));
                if (!ctx.mounted) return;
                Navigator.pop(ctx);
                messenger.showSnackBar(
                  const SnackBar(content: Text('Sanitized diagnostic report copied')),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _clearLogs() async {
    final ok = await ConfirmationBottomSheet.show(
      context,
      icon: Icons.delete_sweep_outlined,
      title: 'Clear Diagnostic Logs?',
      body: 'Removes local service error logs and failure notes while keeping your profiles and permissions intact.',
      confirmLabel: 'Clear Logs',
    );
    if (!ok) return;
    await NativeBridge.clearDiagnosticLogs();
    await _loadSnapshot();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Diagnostic error logs cleared')),
    );
  }

  String _formatTs(dynamic rawMs) {
    final ms = (rawMs is num) ? rawMs.toInt() : 0;
    if (ms <= 0) return 'Never / N/A';
    final dt = DateTime.fromMillisecondsSinceEpoch(ms);
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    final mo = dt.month.toString().padLeft(2, '0');
    final dd = dt.day.toString().padLeft(2, '0');
    return '$mo-$dd $hh:$mm';
  }

  (String, Color) _statusBadge(KnurloColors c, String status) {
    return switch (status) {
      'working' => ('WORKING', c.sage),
      'permission_required' => ('PERMISSION', c.ochre),
      'needs_attention' => ('ATTENTION', c.crimson),
      'disabled' => ('DISABLED', c.textMuted),
      'not_supported' => ('UNSUPPORTED', c.textSecondary),
      _ => ('UNKNOWN', c.textMuted),
    };
  }

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    final attentionCount = _components
        .where((e) => e['status'] == 'needs_attention' || e['status'] == 'permission_required')
        .length;
    final workingCount = _components.where((e) => e['status'] == 'working').length;

    return Scaffold(
      appBar: ModeMintAppBar(
        title: 'Device Reliability',
        subtitle: 'Live service health, scheduled checks & OEM guide',
        accentIndicator: attentionCount > 0 ? c.ochre : c.sage,
        actions: [
          IconButton(
            tooltip: 'Re-check all',
            icon: Icon(Icons.refresh_rounded, color: c.textPrimary),
            onPressed: _loadSnapshot,
          ),
        ],
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator(color: c.signal))
          : RefreshIndicator(
              onRefresh: _loadSnapshot,
              color: c.signal,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 32),
                children: [
                  _buildHealthHeader(c, workingCount: workingCount, attentionCount: attentionCount),
                  const SizedBox(height: 18),

                  StudioSectionLabel(index: '01', title: 'Verified Component Status', accentColor: c.signal),
                  const SizedBox(height: 10),
                  ..._components.map((comp) => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _buildComponentCard(c, comp),
                      )),
                  const SizedBox(height: 14),

                  StudioSectionLabel(index: '02', title: 'Scheduled Task Diagnostics', accentColor: c.cobalt),
                  const SizedBox(height: 10),
                  _buildSchedulerCard(c),
                  const SizedBox(height: 20),

                  StudioSectionLabel(index: '03', title: 'OEM Compatibility Guide', accentColor: c.ochre),
                  const SizedBox(height: 10),
                  _buildOemGuide(c),
                  const SizedBox(height: 20),

                  StudioSectionLabel(index: '04', title: 'Local Error Log & Report', accentColor: c.crimson),
                  const SizedBox(height: 10),
                  _buildReportsAndLogs(c),
                ],
              ),
            ),
    );
  }

  Widget _buildHealthHeader(
    KnurloColors c, {
    required int workingCount,
    required int attentionCount,
  }) {
    final healthy = attentionCount == 0;
    final accent = healthy ? c.sage : c.ochre;
    final mfg = (_device['manufacturer'] as String?) ?? 'Android';
    final model = (_device['model'] as String?) ?? '';
    final androidVer = (_device['androidVersion'] as String?) ?? '';

    return StudioSheet(
      leftAccent: accent,
      padding: const EdgeInsets.all(15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: accent,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  healthy ? 'ALL MONITORED OK' : '$attentionCount NEEDS ATTENTION',
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '$mfg $model • Android $androidVer',
                  style: TextStyle(fontSize: 11.5, color: c.textSecondary),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            healthy
                ? 'Active services verified healthy'
                : 'Action needed on $attentionCount component${attentionCount == 1 ? "" : "s"}',
            style: AppTheme.editorialDisplay(context, size: 22),
          ),
          const SizedBox(height: 4),
          Text(
            '$workingCount verified working out of ${_components.length} monitored checks. Status is tested against live system state, never assumed.',
            style: TextStyle(fontSize: 12, color: c.textSecondary, height: 1.35),
          ),
        ],
      ),
    );
  }

  Widget _buildComponentCard(KnurloColors c, Map<String, dynamic> comp) {
    final id = (comp['id'] as String?) ?? '';
    final title = (comp['title'] as String?) ?? id;
    final status = (comp['status'] as String?) ?? 'unknown';
    final description = (comp['description'] as String?) ?? '';
    final reqPerm = (comp['requiredPermission'] as String?) ?? '';
    final guidance = (comp['guidance'] as String?) ?? '';
    final lastFailure = (comp['lastFailure'] as String?) ?? '';
    final lastSuccessMs = comp['lastSuccessMs'];
    final lastFailureMs = comp['lastFailureMs'];
    final settingsAction = (comp['settingsAction'] as String?) ?? 'app_info';
    final canTest = (comp['canTest'] as bool?) ?? false;

    final badge = _statusBadge(c, status);

    return StudioSheet(
      leftAccent: badge.$2,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: c.textPrimary),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: badge.$2.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: badge.$2.withValues(alpha: 0.4)),
                ),
                child: Text(
                  badge.$1,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: badge.$2,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(description, style: TextStyle(fontSize: 12, color: c.textSecondary)),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: c.background,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: c.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  guidance,
                  style: TextStyle(fontSize: 11.5, color: c.textPrimary, height: 1.35),
                ),
                const SizedBox(height: 6),
                Text(
                  'Requires: $reqPerm',
                  style: TextStyle(fontSize: 10.5, color: c.textMuted),
                ),
                if ((lastSuccessMs is num && lastSuccessMs > 0) ||
                    (lastFailureMs is num && lastFailureMs > 0) ||
                    lastFailure.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 12,
                    runSpacing: 2,
                    children: [
                      if (lastSuccessMs is num && lastSuccessMs > 0)
                        Text(
                          'Last verified: ${_formatTs(lastSuccessMs)}',
                          style: TextStyle(fontFamily: 'monospace', fontSize: 10, color: c.sage),
                        ),
                      if (lastFailure.isNotEmpty)
                        Text(
                          'Issue: $lastFailure${lastFailureMs is num && lastFailureMs > 0 ? " (${_formatTs(lastFailureMs)})" : ""}',
                          style: TextStyle(fontFamily: 'monospace', fontSize: 10, color: c.crimson),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              OutlinedButton.icon(
                onPressed: () => NativeBridge.openReliabilitySettings(settingsAction),
                icon: const Icon(Icons.open_in_new_rounded, size: 15),
                label: const Text('Open Settings'),
              ),
              if (canTest) ...[
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: _runningProbe ? null : () => _runProbe(id, title),
                  icon: const Icon(Icons.play_arrow_rounded, size: 16),
                  label: const Text('Test Now'),
                ),
              ],
              if (id == 'floating_assistant' && guidance.toLowerCase().contains('snoozed')) ...[
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: () async {
                    await NativeBridge.restoreSnoozedPill();
                    await _loadSnapshot();
                  },
                  icon: const Icon(Icons.restore_rounded, size: 16),
                  label: const Text('Restore Pill'),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSchedulerCard(KnurloColors c) {
    final wpEnabled = (_scheduler['wallpaperEnabled'] as bool?) ?? false;
    final wpNext = _formatTs(_scheduler['wallpaperNextScheduledMs']);
    final wpPrev = _formatTs(_scheduler['wallpaperPreviousRunMs']);
    final wpLastResult = (_scheduler['wallpaperLastResult'] as String?) ?? 'disabled';
    final wpFail = (_scheduler['wallpaperFailureReason'] as String?) ?? '';
    final enabledSched = _scheduler['blockerSchedulesEnabledCount'] ?? 0;
    final totalSched = _scheduler['blockerSchedulesTotalCount'] ?? 0;
    final ready = (_scheduler['blockerPermissionsReady'] as bool?) ?? false;
    final bootRecovery = _formatTs(_scheduler['lastBootRecoveryMs']);

    return StudioSheet(
      leftAccent: c.cobalt,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _kvRow(c, 'Wallpaper Engine', wpEnabled ? 'ENABLED' : 'OFF'),
          _kvRow(c, 'Next Wallpaper Run', wpNext),
          _kvRow(c, 'Previous Run', '$wpPrev ($wpLastResult)'),
          if (wpFail.isNotEmpty) _kvRow(c, 'Failure Detail', wpFail, valueColor: c.crimson),
          Divider(height: 16, color: c.border),
          _kvRow(c, 'Blocker Schedules', '$enabledSched active / $totalSched total'),
          _kvRow(c, 'Accessibility Trigger', ready ? 'READY' : 'NEEDS ACCESSIBILITY',
              valueColor: ready ? c.sage : c.ochre),
          _kvRow(c, 'Last Boot Recovery', bootRecovery),
        ],
      ),
    );
  }

  Widget _kvRow(KnurloColors c, String label, String val, {Color? valueColor}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(child: Text(label, style: TextStyle(fontSize: 12, color: c.textSecondary))),
          Text(
            val,
            style: AppTheme.monoReadout(context, size: 11.5, color: valueColor ?? c.textPrimary),
          ),
        ],
      ),
    );
  }

  Widget _buildOemGuide(KnurloColors c) {
    final steps = _oemSteps(_selectedOem);
    return StudioSheet(
      leftAccent: c.ochre,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Select your phone manufacturer for background reliability steps:',
              style: TextStyle(fontSize: 12, color: c.textSecondary)),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _oemBrands.map((brand) {
                final active = _selectedOem == brand;
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: GestureDetector(
                    onTap: () => setState(() => _selectedOem = brand),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: active ? c.textPrimary : c.background,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: active ? c.textPrimary : c.border),
                      ),
                      child: Text(
                        brand,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: active ? c.surface : c.textPrimary,
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 12),
          ...steps.asMap().entries.map((entry) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '0${entry.key + 1}',
                      style: AppTheme.monoReadout(context, size: 11, color: c.ochre),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        entry.value,
                        style: TextStyle(fontSize: 12, color: c.textPrimary, height: 1.35),
                      ),
                    ),
                  ],
                ),
              )),
          const SizedBox(height: 6),
          OutlinedButton.icon(
            onPressed: () => NativeBridge.openReliabilitySettings('battery'),
            icon: const Icon(Icons.battery_saver_outlined, size: 16),
            label: const Text('Open App Battery Settings'),
          ),
        ],
      ),
    );
  }

  List<String> _oemSteps(String oem) {
    return switch (oem) {
      'Samsung' => [
          'Settings -> Apps -> Knurlo -> Battery -> choose "Unrestricted" so One UI does not kill Accessibility or overlays.',
          'Settings -> Battery -> Background usage limits -> Never auto sleeping apps -> add Knurlo.',
          'Pin Knurlo in Recent Apps (tap app icon -> Keep open) if overlays stop overnight.',
        ],
      'Xiaomi / Redmi / POCO' => [
          'Settings -> Apps -> Manage apps -> Knurlo -> enable "Autostart".',
          'In the same App Info screen -> Battery saver -> select "No restrictions".',
          'Settings -> Additional settings -> Accessibility -> Downloaded apps -> Knurlo ON; toggle "Accessibility shortcut" off if unused.',
        ],
      'OnePlus' => [
          'Settings -> Apps -> App management -> Knurlo -> Battery usage -> allow "Allow foreground activity" & "Allow background activity".',
          'Disable "Auto-optimize" for Knurlo so OxygenOS preserves scheduled tasks.',
          'Lock Knurlo in Recent Apps drawer (3 dots -> Lock) if Accessibility disconnects.',
        ],
      'OPPO' => [
          'Settings -> Apps -> App management -> Knurlo -> Battery usage -> enable "Allow background activity" and "Allow auto-launch".',
          'Disable Sleep Standby Optimization under Battery -> More settings if schedules fire late.',
        ],
      'Vivo' => [
          'Settings -> Apps -> See all -> Knurlo -> Battery -> select "Unrestricted".',
          'iManager -> App manager -> Autostart manager -> toggle Knurlo ON.',
        ],
      'Realme' => [
          'Settings -> App management -> App list -> Knurlo -> Battery usage -> enable "Allow background activity" and "Allow auto-launch".',
          'Swipe down on Knurlo card in Recents and tap "Lock" to prevent aggressive memory clearing.',
        ],
      'Motorola' => [
          'Settings -> Apps -> Knurlo -> App battery usage -> set to "Unrestricted".',
          'Turn off Adaptive Battery throttling for Knurlo if wallpaper schedules delay overnight.',
        ],
      _ => [
          'App Info -> Battery -> select "Unrestricted" (or "Don\'t optimize") so Android Doze allows background services.',
          'Re-enable Accessibility Service after OS updates if Android unbinds third-party services automatically.',
          'Keep Notifications enabled if you use the Quick Controls shade widget or Battery Alerts.',
        ],
    };
  }

  Widget _buildReportsAndLogs(KnurloColors c) {
    return StudioSheet(
      leftAccent: c.textMuted,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_recentErrors.isEmpty)
            Text(
              'No recent native runtime errors logged on this device.',
              style: TextStyle(fontSize: 12, color: c.textSecondary),
            )
          else
            ..._recentErrors.take(6).map((err) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: c.background,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: c.border),
                    ),
                    child: Text(
                      '[${_formatTs(err['ts'])}] ${err['component']}: ${err['message']}',
                      style: TextStyle(fontFamily: 'monospace', fontSize: 11, color: c.crimson),
                    ),
                  ),
                )),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _previewDiagnosticReport,
                  icon: const Icon(Icons.description_outlined, size: 16),
                  label: const Text('Diagnostic Report'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _clearLogs,
                  icon: const Icon(Icons.delete_outline_rounded, size: 16),
                  label: const Text('Clear Logs'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
