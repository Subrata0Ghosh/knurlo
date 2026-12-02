import 'package:flutter/material.dart';
import '../models/smart_mode.dart';
import '../services/action_history_service.dart';
import '../theme/app_theme.dart';
import '../widgets/modemint_components.dart';

class ActionHistoryScreen extends StatefulWidget {
  const ActionHistoryScreen({super.key});

  @override
  State<ActionHistoryScreen> createState() => _ActionHistoryScreenState();
}

class _ActionHistoryScreenState extends State<ActionHistoryScreen> {
  bool _loading = true;
  bool _busy = false;
  List<ActionHistoryEntry> _entries = [];
  int _retentionDays = 30;
  String _selectedCategory = 'all';
  String _searchQuery = '';

  static const _filters = [
    ('all', 'All'),
    (HistoryCategory.mode, 'Modes'),
    (HistoryCategory.profile, 'Profiles'),
    (HistoryCategory.blocker, 'Blocker'),
    (HistoryCategory.focus, 'Focus'),
    (HistoryCategory.shield, 'Shield'),
    (HistoryCategory.wallpaper, 'Wallpaper'),
    (HistoryCategory.reliability, 'Health'),
  ];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    try {
      final list = await ActionHistoryService.getHistory();
      final days = await ActionHistoryService.getRetentionDays();
      if (!mounted) return;
      setState(() {
        _entries = list;
        _retentionDays = days;
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<ActionHistoryEntry> get _filtered {
    final q = _searchQuery.trim().toLowerCase();
    return _entries.where((e) {
      if (_selectedCategory != 'all' && e.category != _selectedCategory) {
        return false;
      }
      if (q.isNotEmpty) {
        final hay = '${e.actionName} ${e.relatedRule} ${e.details} ${e.triggerSource}'.toLowerCase();
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList();
  }

  Future<void> _runEmergencyStop() async {
    final ok = await ConfirmationBottomSheet.show(
      context,
      icon: Icons.pan_tool_outlined,
      title: 'Stop Active Routines?',
      body: 'Deactivates active Smart Mode using compare-and-restore (keeping manual edits), turns off Extra Dim & Keep Awake, and pauses unlocked App Blocker rules. Active Strict Focus Lock stays enforced until expiration.',
      confirmLabel: 'Stop Routines',
    );
    if (!ok) return;

    setState(() => _busy = true);
    try {
      final res = await SmartModeController.stopAllActiveRoutines();
      await _loadData();
      if (!mounted) return;
      final summary = <String>[
        if (res.stopped.isNotEmpty) 'Stopped: ${res.stopped.join(", ")}',
        if (res.preservedManual.isNotEmpty) 'Kept manual: ${res.preservedManual.join(", ")}',
        if (res.lockedNotices.isNotEmpty) res.lockedNotices.join(' '),
      ].join('\n');
      showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Routines Updated'),
          content: Text(
            summary.isEmpty ? 'No active routines were running.' : summary,
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Done')),
          ],
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _undoEntry(ActionHistoryEntry entry) async {
    final snapId = entry.undoSnapshotId;
    if (snapId == null || _busy) return;

    setState(() => _busy = true);
    try {
      final report = await ActionHistoryService.restoreSnapshotById(
        snapId,
        triggerSource: TriggerSource.manual,
      );
      await _loadData();
      if (!mounted) return;

      if (report.alreadyRestored) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Snapshot already restored previously')),
        );
        return;
      }

      final parts = <String>[
        if (report.restored.isNotEmpty) 'Restored:\n• ${report.restored.join("\n• ")}',
        if (report.skippedManual.isNotEmpty)
          'Preserved your manual changes:\n• ${report.skippedManual.join("\n• ")}',
        if (report.unsupported.isNotEmpty) 'Skipped:\n• ${report.unsupported.join("\n• ")}',
      ];
      showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Compare & Restore Summary'),
          content: Text(parts.isEmpty ? 'No reversible differences remained.' : parts.join('\n\n')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK')),
          ],
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _clearHistory() async {
    final ok = await ConfirmationBottomSheet.show(
      context,
      icon: Icons.delete_sweep_outlined,
      title: 'Clear Action History?',
      body: 'Removes local history entries from your timeline while preserving active mode safety snapshots.',
      confirmLabel: 'Clear History',
    );
    if (!ok) return;
    await ActionHistoryService.clearAllHistory();
    await _loadData();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Action history cleared')),
    );
  }

  Future<void> _changeRetention(int days) async {
    await ActionHistoryService.setRetentionDays(days);
    await _loadData();
  }

  bool _isToday(int tsMs) {
    final now = DateTime.now();
    final dt = DateTime.fromMillisecondsSinceEpoch(tsMs);
    return dt.year == now.year && dt.month == now.month && dt.day == now.day;
  }

  String _formatTime(int tsMs) {
    final dt = DateTime.fromMillisecondsSinceEpoch(tsMs);
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    if (_isToday(tsMs)) return '$hh:$mm';
    return '${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} $hh:$mm';
  }

  Color _resultColor(KnurloColors c, String result) {
    return switch (result) {
      'success' => c.sage,
      'restored' => c.cobalt,
      'partial' => c.ochre,
      'failed' => c.crimson,
      _ => c.textMuted,
    };
  }

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.of(context);
    final items = _filtered;
    final todayItems = items.where((e) => _isToday(e.timestampMs)).toList();
    final earlierItems = items.where((e) => !_isToday(e.timestampMs)).toList();

    return Scaffold(
      appBar: ModeMintAppBar(
        title: 'Action History',
        subtitle: 'Local timeline & compare-and-restore ledger',
        accentIndicator: c.cobalt,
        actions: [
          IconButton(
            tooltip: 'Clear history',
            icon: Icon(Icons.delete_outline_rounded, color: c.textPrimary),
            onPressed: _entries.isEmpty ? null : _clearHistory,
          ),
        ],
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator(color: c.signal))
          : RefreshIndicator(
              onRefresh: _loadData,
              color: c.signal,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 32),
                children: [
                  _buildEmergencyStopBanner(c),
                  const SizedBox(height: 14),
                  _buildRetentionStrip(c),
                  const SizedBox(height: 14),
                  TextField(
                    decoration: InputDecoration(
                      hintText: 'Search actions, modes, or rules...',
                      prefixIcon: Icon(Icons.search_rounded, color: c.textSecondary, size: 20),
                      isDense: true,
                    ),
                    onChanged: (v) => setState(() => _searchQuery = v),
                  ),
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: _filters.map((f) {
                        final active = _selectedCategory == f.$1;
                        return Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: GestureDetector(
                            onTap: () => setState(() => _selectedCategory = f.$1),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                              decoration: BoxDecoration(
                                color: active ? c.textPrimary : c.surface,
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: active ? c.textPrimary : c.border),
                              ),
                              child: Text(
                                f.$2,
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
                  const SizedBox(height: 18),
                  if (items.isEmpty)
                    EmptyState(
                      icon: Icons.history_toggle_off_rounded,
                      title: 'No Recorded Actions Yet',
                      message:
                          'Smart Modes, App Profile edits, Focus sessions, Blockers, and Diagnostics appear here automatically.',
                    )
                  else ...[
                    if (todayItems.isNotEmpty) ...[
                      StudioSectionLabel(index: '01', title: 'Today', accentColor: c.signal),
                      const SizedBox(height: 8),
                      ...todayItems.map((e) => _buildEntryTile(c, e)),
                      const SizedBox(height: 16),
                    ],
                    if (earlierItems.isNotEmpty) ...[
                      StudioSectionLabel(index: '02', title: 'Earlier', accentColor: c.cobalt),
                      const SizedBox(height: 8),
                      ...earlierItems.map((e) => _buildEntryTile(c, e)),
                    ],
                  ],
                ],
              ),
            ),
    );
  }

  Widget _buildEmergencyStopBanner(KnurloColors c) {
    return StudioSheet(
      leftAccent: c.crimson,
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: c.crimson.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(Icons.pan_tool_outlined, color: c.crimson, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Emergency Control',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: c.textPrimary),
                ),
                Text(
                  'Deactivates active modes & temporary overlays safely (Strict Lock unaffected).',
                  style: TextStyle(fontSize: 11.5, color: c.textSecondary, height: 1.3),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: c.crimson,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            ),
            onPressed: _busy ? null : _runEmergencyStop,
            child: const Text('Stop Routines', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  Widget _buildRetentionStrip(KnurloColors c) {
    const options = [7, 30, 90, 365];
    return Row(
      children: [
        Text('RETENTION', style: AppTheme.studioLabel(context, size: 10)),
        const SizedBox(width: 10),
        Expanded(
          child: Wrap(
            spacing: 6,
            children: options.map((d) {
              final active = _retentionDays == d;
              return GestureDetector(
                onTap: () => _changeRetention(d),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: active ? c.cobalt : c.surface,
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(color: active ? c.cobalt : c.border),
                  ),
                  child: Text(
                    '${d}d',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: active ? Colors.white : c.textSecondary,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
        Text(
          '${_entries.length} logs',
          style: AppTheme.monoReadout(context, size: 11, color: c.textMuted),
        ),
      ],
    );
  }

  Widget _buildEntryTile(KnurloColors c, ActionHistoryEntry e) {
    final resColor = _resultColor(c, e.result);
    final canUndo = e.reversible && !e.undoConsumed && e.undoSnapshotId != null;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: StudioSheet(
        leftAccent: resColor,
        padding: const EdgeInsets.all(13),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  _formatTime(e.timestampMs),
                  style: AppTheme.monoReadout(context, size: 11, color: c.textMuted),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: c.surfaceElevated,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    e.triggerSource.toUpperCase(),
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      color: c.textSecondary,
                    ),
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: resColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    e.result.toUpperCase(),
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      color: resColor,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              e.actionName,
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: c.textPrimary),
            ),
            if (e.details.isNotEmpty) ...[
              const SizedBox(height: 3),
              Text(
                e.details,
                style: TextStyle(fontSize: 12, color: c.textSecondary, height: 1.35),
              ),
            ],
            const SizedBox(height: 8),
            Row(
              children: [
                if (e.relatedRule.isNotEmpty)
                  Expanded(
                    child: Text(
                      e.relatedRule,
                      style: TextStyle(fontSize: 11, color: c.textMuted),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  )
                else
                  const Spacer(),
                if (canUndo)
                  OutlinedButton.icon(
                    onPressed: _busy ? null : () => _undoEntry(e),
                    icon: const Icon(Icons.undo_rounded, size: 15),
                    label: const Text('Undo Safely'),
                  )
                else
                  Text(
                    e.undoConsumed
                        ? 'Restored'
                        : (e.reversible ? 'Snapshot expired' : 'Undo unavailable'),
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 10.5,
                      color: c.textMuted,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
