import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/models/reading_models.dart';
import '../../core/models/session_models.dart';
import '../../core/providers/history_provider.dart';
import '../../core/services/export_service.dart';
import '../../core/theme/app_theme.dart';

// ── Channel visual config (mirrors DeviceMonitor) ─────────────────────────────

class _ChCfg {
  final String label;
  final String unit;
  final Color  color;
  final double minY;
  final double maxY;
  const _ChCfg(this.label, this.unit, this.color, this.minY, this.maxY);
}

const _channelCfg = {
  'ECG':      _ChCfg('ECG',      'mV',   ClinicalColors.ecgBlue,        -2.0, 3.0),
  'SpO2':     _ChCfg('SpO₂',     '%',    ClinicalColors.spo2Teal,        70.0, 101.0),
  'Pressure': _ChCfg('Pressure', 'mmHg', ClinicalColors.pressurePurple,  40.0, 200.0),
};

// ── Root screen ───────────────────────────────────────────────────────────────

class HistoryScreen extends ConsumerWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedId = ref.watch(selectedSessionIdProvider);
    final isWide     = MediaQuery.sizeOf(context).width >= 720;

    if (isWide) {
      return Scaffold(
        appBar: AppBar(title: const Text('History & Playback')),
        body: Row(
          children: [
            SizedBox(
              width: 360,
              child: _SessionListPanel(
                onSelected: (id) =>
                    ref.read(selectedSessionIdProvider.notifier).state = id,
              ),
            ),
            const VerticalDivider(width: 1),
            Expanded(
              child: selectedId == null
                  ? const _NoSelectionPlaceholder()
                  : const _PlaybackPanel(),
            ),
          ],
        ),
      );
    }

    // ── Narrow: list OR playback ──────────────────────────────────────────────
    if (selectedId != null) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('Session Playback'),
          leading: BackButton(
            onPressed: () =>
                ref.read(selectedSessionIdProvider.notifier).state = null,
          ),
        ),
        body: const _PlaybackPanel(),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('History & Playback')),
      body: _SessionListPanel(
        onSelected: (id) =>
            ref.read(selectedSessionIdProvider.notifier).state = id,
      ),
    );
  }
}

// ── No-selection placeholder ──────────────────────────────────────────────────

class _NoSelectionPlaceholder extends StatelessWidget {
  const _NoSelectionPlaceholder();

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.touch_app_outlined,
             size: 64, color: cs.onSurfaceVariant.withValues(alpha: 0.4)),
        const SizedBox(height: 12),
        Text('Select a session to view playback',
             style: Theme.of(context).textTheme.titleMedium?.copyWith(
               color: cs.onSurfaceVariant)),
      ]),
    );
  }
}

// ── Session list panel ────────────────────────────────────────────────────────

class _SessionListPanel extends ConsumerWidget {
  final void Function(int sessionId) onSelected;
  const _SessionListPanel({required this.onSelected});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sessionsAsync   = ref.watch(filteredSessionsProvider);
    final deviceOptions   = ref.watch(sessionDeviceOptionsProvider);
    final deviceFilter    = ref.watch(sessionDeviceFilterProvider);
    final dateRange       = ref.watch(sessionDateRangeProvider);
    final selectedId      = ref.watch(selectedSessionIdProvider);

    return Column(children: [
      // ── Filter bar ───────────────────────────────────────────────────────
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
        child: Row(children: [
          // Device dropdown
          Expanded(
            child: DropdownButtonFormField<String?>(
              initialValue: deviceFilter,
              decoration: const InputDecoration(
                labelText: 'Device',
                isDense: true,
                contentPadding:
                    EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              ),
              items: [
                const DropdownMenuItem(value: null, child: Text('All devices')),
                ...deviceOptions.map((s) =>
                    DropdownMenuItem(value: s, child: Text(s))),
              ],
              onChanged: (v) =>
                  ref.read(sessionDeviceFilterProvider.notifier).state = v,
            ),
          ),
          const SizedBox(width: 8),
          // Date range picker
          _DateRangeButton(
            range: dateRange,
            onChanged: (r) =>
                ref.read(sessionDateRangeProvider.notifier).state = r,
          ),
        ]),
      ),

      // Active filters row
      if (deviceFilter != null || dateRange != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
          child: Row(children: [
            if (deviceFilter != null)
              _FilterChip(
                label: deviceFilter,
                onRemove: () =>
                    ref.read(sessionDeviceFilterProvider.notifier).state = null,
              ),
            if (dateRange != null) ...[
              const SizedBox(width: 6),
              _FilterChip(
                label:
                    '${DateFormat('dd/MM').format(dateRange.start)} – '
                    '${DateFormat('dd/MM').format(dateRange.end)}',
                onRemove: () =>
                    ref.read(sessionDateRangeProvider.notifier).state = null,
              ),
            ],
          ]),
        ),

      const Divider(height: 1),

      // ── Session list ─────────────────────────────────────────────────────
      Expanded(
        child: sessionsAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error:   (e, _) => _ErrorState(
            message: e.toString(),
            onRetry: () => ref.invalidate(allSessionsProvider),
          ),
          data: (sessions) {
            if (sessions.isEmpty) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.history_outlined,
                         size: 48,
                         color: Theme.of(context)
                             .colorScheme
                             .onSurfaceVariant
                             .withValues(alpha: 0.4)),
                    const SizedBox(height: 12),
                    Text(
                      deviceFilter != null || dateRange != null
                          ? 'No sessions match the current filters.'
                          : 'No sessions yet.\nStart a simulation to record data.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant),
                    ),
                  ]),
                ),
              );
            }
            return RefreshIndicator(
              onRefresh: () async => ref.invalidate(allSessionsProvider),
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
                itemCount: sessions.length,
                separatorBuilder: (_, __) => const SizedBox(height: 6),
                itemBuilder: (_, i) => _SessionCard(
                  session:    sessions[i],
                  isSelected: sessions[i].sessionId == selectedId,
                  onTap:      () => onSelected(sessions[i].sessionId),
                ),
              ),
            );
          },
        ),
      ),
    ]);
  }
}

// ── Session card ──────────────────────────────────────────────────────────────

class _SessionCard extends StatelessWidget {
  final SessionModel session;
  final bool         isSelected;
  final VoidCallback onTap;
  const _SessionCard({
    required this.session,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs      = Theme.of(context).colorScheme;
    final isDark  = Theme.of(context).brightness == Brightness.dark;

    return Card(
      color: isSelected
          ? cs.primaryContainer.withValues(alpha: isDark ? 0.3 : 0.2)
          : null,
      shape: isSelected
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: cs.primary, width: 1.5),
            )
          : null,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              // Device serial
              Expanded(
                child: Row(children: [
                  Icon(Icons.monitor_heart_outlined,
                       size: 16, color: cs.primary),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      session.deviceSerial,
                      style: const TextStyle(
                          fontWeight: FontWeight.w600, fontSize: 13),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ]),
              ),
              // Status badge
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: session.isActive
                      ? ClinicalColors.online.withValues(alpha: 0.15)
                      : cs.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  session.isActive ? 'ACTIVE' : session.formattedDuration,
                  style: TextStyle(
                    fontSize:   11,
                    fontWeight: FontWeight.bold,
                    color:      session.isActive
                        ? ClinicalColors.online
                        : cs.onSurfaceVariant,
                  ),
                ),
              ),
            ]),
            const SizedBox(height: 6),
            // Patient
            Row(children: [
              Icon(Icons.person_outline, size: 14, color: cs.onSurfaceVariant),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  session.patientName,
                  style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ]),
            const SizedBox(height: 4),
            // Start time
            Row(children: [
              Icon(Icons.schedule_outlined,
                   size: 14, color: cs.onSurfaceVariant),
              const SizedBox(width: 4),
              Text(
                session.formattedStart,
                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
              ),
              const SizedBox(width: 8),
              Text(
                'ID #${session.sessionId}',
                style: TextStyle(
                    fontSize: 11,
                    color: cs.onSurfaceVariant.withValues(alpha: 0.6)),
              ),
            ]),
          ]),
        ),
      ),
    );
  }
}

// ── Playback panel ────────────────────────────────────────────────────────────

class _PlaybackPanel extends ConsumerStatefulWidget {
  const _PlaybackPanel();

  @override
  ConsumerState<_PlaybackPanel> createState() => _PlaybackPanelState();
}

class _PlaybackPanelState extends ConsumerState<_PlaybackPanel> {
  var _visibleChannels = const {'ECG', 'SpO2', 'Pressure'};
  bool _exporting = false;

  Future<void> _doExport(
    BuildContext context,
    SessionModel session,
    Map<String, List<ReadingDto>> grouped,
    bool isPdf,
  ) async {
    if (!supportsExport) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Export is only supported on Flutter Web.'),
      ));
      return;
    }
    if (grouped.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('No readings to export for this session.'),
      ));
      return;
    }

    setState(() => _exporting = true);
    try {
      if (isPdf) {
        await exportPdf(session, grouped);
      } else {
        exportCsv(session, grouped);
      }
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
            '${isPdf ? "PDF" : "CSV"} downloaded: '
            'session_${session.sessionId}.${isPdf ? "pdf" : "csv"}'),
          backgroundColor: ClinicalColors.online,
        ));
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Export failed: $e'),
          backgroundColor: Theme.of(context).colorScheme.error,
        ));
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session      = ref.watch(selectedSessionProvider);
    final readingsAsync = ref.watch(historyReadingsProvider);

    if (session == null) return const _NoSelectionPlaceholder();

    return Column(children: [
      // ── Session header ────────────────────────────────────────────────────
      _SessionHeader(
        session:    session,
        exporting:  _exporting,
        onExportCsv: readingsAsync.valueOrNull == null ? null : () =>
            _doExport(context, session, readingsAsync.valueOrNull!, false),
        onExportPdf: readingsAsync.valueOrNull == null ? null : () =>
            _doExport(context, session, readingsAsync.valueOrNull!, true),
      ),
      const Divider(height: 1),

      // ── Channel toggles ───────────────────────────────────────────────────
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
        child: Row(
          children: _channelCfg.entries.map((e) {
            final active = _visibleChannels.contains(e.key);
            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: FilterChip(
                label:      Text(e.value.label),
                selected:   active,
                onSelected: (_) => setState(() {
                  final next = Set<String>.from(_visibleChannels);
                  if (active && next.length > 1) {
                    next.remove(e.key);
                  } else {
                    next.add(e.key);
                  }
                  _visibleChannels = next;
                }),
                selectedColor:  e.value.color.withValues(alpha: 0.15),
                checkmarkColor: e.value.color,
                labelStyle: TextStyle(
                  color:      active ? e.value.color : null,
                  fontWeight: active ? FontWeight.bold : null,
                ),
                side: BorderSide(
                  color: active ? e.value.color : Colors.grey.withValues(alpha: 0.4),
                ),
              ),
            );
          }).toList(),
        ),
      ),

      // ── Charts or loading ─────────────────────────────────────────────────
      Expanded(
        child: readingsAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error:   (e, _) => _ErrorState(
            message: e.toString(),
            onRetry: () => ref.invalidate(historyReadingsProvider),
          ),
          data: (grouped) {
            if (grouped.isEmpty) {
              return _emptyReadings(context);
            }
            final visibleEntries = _channelCfg.entries
                .where((e) => _visibleChannels.contains(e.key))
                .toList();
            return ListView.builder(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
              itemCount: visibleEntries.length,
              itemBuilder: (_, i) {
                final key    = visibleEntries[i].key;
                final cfg    = visibleEntries[i].value;
                final data   = grouped[key] ?? [];
                return _HistoryChannelPanel(
                  session:    session,
                  channelKey: key,
                  config:     cfg,
                  readings:   data,
                );
              },
            );
          },
        ),
      ),
    ]);
  }

  Widget _emptyReadings(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.bar_chart_outlined,
             size: 56, color: cs.onSurfaceVariant.withValues(alpha: 0.4)),
        const SizedBox(height: 12),
        Text('No readings recorded for this session.',
             style: TextStyle(color: cs.onSurfaceVariant)),
      ]),
    );
  }
}

// ── Session header ─────────────────────────────────────────────────────────────

class _SessionHeader extends StatelessWidget {
  final SessionModel  session;
  final bool          exporting;
  final VoidCallback? onExportCsv;
  final VoidCallback? onExportPdf;

  const _SessionHeader({
    required this.session,
    required this.exporting,
    this.onExportCsv,
    this.onExportPdf,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
      child: Row(children: [
        // Info column
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(Icons.monitor_heart_outlined, size: 16, color: cs.primary),
              const SizedBox(width: 6),
              Text(session.deviceSerial,
                   style: const TextStyle(
                       fontWeight: FontWeight.bold, fontSize: 15)),
              const SizedBox(width: 10),
              // Active / completed badge
              if (session.isActive)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: ClinicalColors.online.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: const Text(
                    'ACTIVE',
                    style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: ClinicalColors.online),
                  ),
                ),
            ]),
            const SizedBox(height: 4),
            Text(
              '${session.patientName}  ·  ${session.formattedStart}'
              '  ·  ${session.formattedDuration}',
              style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
            ),
          ]),
        ),

        // Export buttons
        if (exporting)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 8),
            child: SizedBox(
              width: 18, height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          )
        else ...[
          IconButton(
            tooltip:   'Export CSV',
            icon:      const Icon(Icons.table_chart_outlined, size: 20),
            onPressed: onExportCsv,
          ),
          IconButton(
            tooltip:   'Export PDF',
            icon:      const Icon(Icons.picture_as_pdf_outlined, size: 20),
            onPressed: onExportPdf,
          ),
        ],

        const SizedBox(width: 4),

        // Session ID badge
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: cs.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            'Session #${session.sessionId}',
            style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: cs.onSurfaceVariant),
          ),
        ),
      ]),
    );
  }
}

// ── History channel panel (chart + stats) ─────────────────────────────────────

class _HistoryChannelPanel extends StatelessWidget {
  final SessionModel      session;
  final String            channelKey;
  final _ChCfg            config;
  final List<ReadingDto>  readings;

  const _HistoryChannelPanel({
    required this.session,
    required this.channelKey,
    required this.config,
    required this.readings,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cs     = Theme.of(context).colorScheme;

    // Build FlSpots — X = elapsed seconds from session start
    final spots = <FlSpot>[];
    double? statMin, statMax, statSum;
    int count = 0;

    for (final r in readings) {
      final elapsed =
          r.timestamp.difference(session.startTime).inMilliseconds / 1000.0;
      spots.add(FlSpot(elapsed, r.value));
      statMin  = statMin  == null ? r.value : math.min(statMin,  r.value);
      statMax  = statMax  == null ? r.value : math.max(statMax,  r.value);
      statSum  = (statSum  ?? 0) + r.value;
      count++;
    }
    final statAvg = count > 0 ? ((statSum ?? 0) / count) : null;

    final bool hasData = spots.isNotEmpty;
    final double maxX  = hasData ? spots.last.x  : 30;
    final double minX  = 0;
    final int decimals = channelKey == 'ECG' ? 3 : 1;

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          // ── Label row ────────────────────────────────────────────────────
          Row(children: [
            Container(
              width: 12, height: 12,
              decoration:
                  BoxDecoration(color: config.color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
            Text('${config.label}  (${config.unit})',
                 style: const TextStyle(
                     fontWeight: FontWeight.bold, fontSize: 13)),
            const Spacer(),
            if (readings.isNotEmpty)
              Text(
                '${readings.length} pts',
                style: TextStyle(
                    fontSize: 12,
                    color: cs.onSurfaceVariant.withValues(alpha: 0.7)),
              ),
          ]),
          const SizedBox(height: 8),

          // ── Chart ────────────────────────────────────────────────────────
          SizedBox(
            height: 130,
            child: !hasData
                ? Center(
                    child: Text('No readings',
                                style: TextStyle(
                                    color: Colors.grey.shade500)))
                : LineChart(
                    duration: Duration.zero,
                    LineChartData(
                      minX: minX,
                      maxX: maxX,
                      minY: config.minY,
                      maxY: config.maxY,
                      clipData: const FlClipData.all(),
                      gridData: FlGridData(
                        show:             true,
                        drawVerticalLine: false,
                        horizontalInterval: _gridInterval(),
                        getDrawingHorizontalLine: (_) => FlLine(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.08)
                              : Colors.black.withValues(alpha: 0.08),
                          strokeWidth: 1,
                        ),
                      ),
                      borderData: FlBorderData(show: false),
                      titlesData: FlTitlesData(
                        leftTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles:   true,
                            reservedSize: 40,
                            interval:     _gridInterval(),
                            getTitlesWidget: (v, _) => Text(
                              v.toStringAsFixed(0),
                              style: TextStyle(
                                  fontSize: 10,
                                  color: Colors.grey.shade500),
                            ),
                          ),
                        ),
                        rightTitles:  const AxisTitles(
                            sideTitles: SideTitles(showTitles: false)),
                        topTitles:    const AxisTitles(
                            sideTitles: SideTitles(showTitles: false)),
                        bottomTitles: AxisTitles(
                          axisNameWidget: Text(
                            'seconds',
                            style: TextStyle(
                                fontSize: 10,
                                color: cs.onSurfaceVariant
                                    .withValues(alpha: 0.6)),
                          ),
                          sideTitles: SideTitles(
                            showTitles:   true,
                            reservedSize: 22,
                            interval:     math.max(10, (maxX / 5).roundToDouble()),
                            getTitlesWidget: (v, _) => Text(
                              v.toStringAsFixed(0),
                              style: TextStyle(
                                  fontSize: 9,
                                  color: Colors.grey.shade500),
                            ),
                          ),
                        ),
                      ),
                      lineBarsData: [
                        LineChartBarData(
                          spots:       spots,
                          color:       config.color,
                          barWidth:    channelKey == 'ECG' ? 1.2 : 2.0,
                          isCurved:    channelKey != 'ECG',
                          curveSmoothness: 0.1,
                          dotData:     const FlDotData(show: false),
                          belowBarData: BarAreaData(
                            show:  true,
                            color: config.color.withValues(alpha: 0.1),
                          ),
                        ),
                      ],
                    ),
                  ),
          ),

          // ── Stats ─────────────────────────────────────────────────────────
          if (statMin != null) ...[
            const SizedBox(height: 8),
            Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
              _StatCell(
                  label: 'MIN',
                  value: statMin,
                  decimals: decimals,
                  unit: config.unit,
                  color: Colors.blue),
              _StatCell(
                  label: 'AVG',
                  value: statAvg ?? 0,
                  decimals: decimals,
                  unit: config.unit,
                  color: config.color),
              _StatCell(
                  label: 'MAX',
                  value: statMax ?? 0,
                  decimals: decimals,
                  unit: config.unit,
                  color: ClinicalColors.alertAmber),
            ]),
          ],
        ]),
      ),
    );
  }

  double _gridInterval() {
    final range = config.maxY - config.minY;
    return (range / 4).roundToDouble();
  }
}

class _StatCell extends StatelessWidget {
  final String label;
  final double value;
  final int    decimals;
  final String unit;
  final Color  color;
  const _StatCell({
    required this.label,
    required this.value,
    required this.decimals,
    required this.unit,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Text(label,
           style: TextStyle(
               fontSize: 10,
               color: Colors.grey.shade500,
               fontWeight: FontWeight.w500)),
      const SizedBox(height: 2),
      Text('${value.toStringAsFixed(decimals)} $unit',
           style: TextStyle(
               fontSize: 13,
               color: color,
               fontWeight: FontWeight.bold)),
    ]);
  }
}

// ── Date range button ─────────────────────────────────────────────────────────

class _DateRangeButton extends StatelessWidget {
  final DateTimeRange?                   range;
  final void Function(DateTimeRange?)    onChanged;
  const _DateRangeButton({required this.range, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return IconButton.outlined(
      tooltip:   range == null ? 'Filter by date range' : 'Clear date filter',
      icon: Icon(
        range == null ? Icons.date_range_outlined : Icons.close,
        size: 20,
      ),
      style: IconButton.styleFrom(
        side: BorderSide(
          color: range != null
              ? Theme.of(context).colorScheme.primary
              : Theme.of(context).colorScheme.outline,
        ),
      ),
      onPressed: () async {
        if (range != null) {
          onChanged(null);
          return;
        }
        final picked = await showDateRangePicker(
          context:    context,
          firstDate:  DateTime(2020),
          lastDate:   DateTime.now().add(const Duration(days: 1)),
          initialDateRange: DateTimeRange(
            start: DateTime.now().subtract(const Duration(days: 7)),
            end:   DateTime.now(),
          ),
        );
        onChanged(picked);
      },
    );
  }
}

// ── Active filter chip ────────────────────────────────────────────────────────

class _FilterChip extends StatelessWidget {
  final String       label;
  final VoidCallback onRemove;
  const _FilterChip({required this.label, required this.onRemove});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color:        cs.primaryContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Text(label,
             style: TextStyle(
                 fontSize: 12,
                 color: cs.onPrimaryContainer,
                 fontWeight: FontWeight.w500)),
        const SizedBox(width: 4),
        GestureDetector(
          onTap: onRemove,
          child: Icon(Icons.close, size: 14, color: cs.onPrimaryContainer),
        ),
      ]),
    );
  }
}

// ── Error state ───────────────────────────────────────────────────────────────

class _ErrorState extends StatelessWidget {
  final String       message;
  final VoidCallback onRetry;
  const _ErrorState({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.cloud_off_outlined, size: 56, color: cs.error),
          const SizedBox(height: 16),
          Text('Failed to load data',
               style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Text(message,
               textAlign: TextAlign.center,
               style: TextStyle(color: cs.onSurfaceVariant)),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: onRetry,
            icon:  const Icon(Icons.refresh),
            label: const Text('Retry'),
          ),
        ]),
      ),
    );
  }
}
