import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../../core/config.dart';
import '../../core/models/device_models.dart';
import '../../core/models/patient_models.dart';
import '../../core/providers/devices_provider.dart';
import '../../core/providers/monitor_provider.dart';
import '../../core/theme/app_theme.dart';

// ── Channel visual config ─────────────────────────────────────────────────────

class _ChannelConfig {
  final String label;
  final String unit;
  final Color  color;
  final double minY;
  final double maxY;

  const _ChannelConfig({
    required this.label,
    required this.unit,
    required this.color,
    required this.minY,
    required this.maxY,
  });
}

const _channelConfigs = {
  'ECG':      _ChannelConfig(label: 'ECG',      unit: 'mV',   color: ClinicalColors.ecgBlue,       minY: -2.0,  maxY: 3.0),
  'SpO2':     _ChannelConfig(label: 'SpO₂',     unit: '%',    color: ClinicalColors.spo2Teal,       minY:  70.0, maxY: 101.0),
  'Pressure': _ChannelConfig(label: 'Pressure', unit: 'mmHg', color: ClinicalColors.pressurePurple, minY:  40.0, maxY: 200.0),
};

// ── Root screen ───────────────────────────────────────────────────────────────

class DeviceMonitorScreen extends ConsumerWidget {
  final int deviceId;
  const DeviceMonitorScreen({super.key, required this.deviceId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final monitorState = ref.watch(monitorProvider(deviceId));
    final devicesAsync  = ref.watch(devicesProvider);

    // Resolve device name from already-loaded device list
    final device = devicesAsync.valueOrNull
        ?.where((d) => d.deviceId == deviceId)
        .firstOrNull;

    return Scaffold(
      appBar: _buildAppBar(context, ref, device, monitorState),
      body: Column(
        children: [
          // ── Alert banners ─────────────────────────────────────────────
          _AlertBanners(deviceId: deviceId),

          // ── Connection status bar ─────────────────────────────────────
          _ConnectionBar(deviceId: deviceId),

          // ── Main content ──────────────────────────────────────────────
          Expanded(
            child: monitorState.isConnecting
                ? const Center(child: CircularProgressIndicator())
                : _MonitorBody(deviceId: deviceId),
          ),

          // ── Action bar ────────────────────────────────────────────────
          _ActionBar(deviceId: deviceId),
        ],
      ),
    );
  }

  PreferredSizeWidget _buildAppBar(
    BuildContext context,
    WidgetRef ref,
    DeviceModel? device,
    MonitorState state,
  ) {
    return AppBar(
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(device?.model ?? 'Device #$deviceId',
               style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          if (device != null)
            Text(device.serialNumber,
                 style: TextStyle(
                   fontSize:   12,
                   color:      Theme.of(context).colorScheme.onSurfaceVariant,
                   fontWeight: FontWeight.normal,
                 )),
        ],
      ),
      actions: [
        if (state.isSimulating)
          Container(
            margin:  const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color:        ClinicalColors.online.withAlpha(30),
              borderRadius: BorderRadius.circular(20),
              border:       Border.all(color: ClinicalColors.online),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Container(
                width: 7, height: 7,
                decoration: const BoxDecoration(
                  color: ClinicalColors.online, shape: BoxShape.circle),
              ),
              const SizedBox(width: 5),
              const Text('LIVE',
                         style: TextStyle(color: ClinicalColors.online,
                                          fontSize: 12, fontWeight: FontWeight.bold)),
            ]),
          ),
      ],
    );
  }
}

// ── Alert banners ─────────────────────────────────────────────────────────────

class _AlertBanners extends ConsumerWidget {
  final int deviceId;
  const _AlertBanners({required this.deviceId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final alerts = ref.watch(monitorProvider(deviceId)).alerts;
    if (alerts.isEmpty) return const SizedBox.shrink();

    return Column(
      children: List.generate(alerts.length, (i) {
        final alert = alerts[i];
        final isCritical = alert.severity == 'Critical';
        final color = isCritical ? ClinicalColors.alertRed : ClinicalColors.alertAmber;

        return Container(
          margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color:        color.withAlpha(26),
            border:       Border.all(color: color.withAlpha(128)),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              Icon(
                isCritical ? Icons.emergency_rounded : Icons.warning_amber_rounded,
                color: color, size: 18,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(alert.severity.toUpperCase(),
                         style: TextStyle(color: color, fontSize: 11,
                                          fontWeight: FontWeight.bold)),
                    Text(alert.message,
                         style: TextStyle(color: color, fontSize: 13)),
                  ],
                ),
              ),
              IconButton(
                icon:      Icon(Icons.close, color: color, size: 16),
                padding:   EdgeInsets.zero,
                constraints: const BoxConstraints(),
                onPressed: () =>
                    ref.read(monitorProvider(deviceId).notifier).dismissAlert(i),
              ),
            ],
          ),
        );
      }),
    );
  }
}

// ── Connection status bar ─────────────────────────────────────────────────────

class _ConnectionBar extends ConsumerWidget {
  final int deviceId;
  const _ConnectionBar({required this.deviceId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(monitorProvider(deviceId));

    if (state.error != null) {
      return Container(
        width: double.infinity,
        color: Theme.of(context).colorScheme.errorContainer,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Text(state.error!,
                    style: TextStyle(
                      color:    Theme.of(context).colorScheme.onErrorContainer,
                      fontSize: 13,
                    )),
      );
    }

    if (state.isConnecting) {
      return Container(
        width: double.infinity, color: Colors.blue.shade900.withAlpha(40),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: const Row(children: [
          SizedBox(width: 12, height: 12,
                   child: CircularProgressIndicator(strokeWidth: 1.5)),
          SizedBox(width: 8),
          Text('Connecting to telemetry hub…',
               style: TextStyle(fontSize: 13)),
        ]),
      );
    }

    if (!state.isConnected) return const SizedBox.shrink();

    return const SizedBox.shrink();
  }
}

// ── Monitor body (toggles + charts + stats) ───────────────────────────────────

class _MonitorBody extends ConsumerWidget {
  final int deviceId;
  const _MonitorBody({required this.deviceId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state   = ref.watch(monitorProvider(deviceId));
    final notifier = ref.read(monitorProvider(deviceId).notifier);

    return Column(
      children: [
        // ── Channel toggle chips ──────────────────────────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Row(
            children: _channelConfigs.entries.map((e) {
              final active = state.visibleChannels.contains(e.key);
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: FilterChip(
                  label:     Text(e.value.label),
                  selected:  active,
                  onSelected: (_) => notifier.toggleChannel(e.key),
                  selectedColor:    e.value.color.withAlpha(50),
                  checkmarkColor:   e.value.color,
                  labelStyle: TextStyle(
                    color:      active ? e.value.color : null,
                    fontWeight: active ? FontWeight.bold : null,
                  ),
                  side: BorderSide(
                    color: active ? e.value.color : Colors.grey.withAlpha(80),
                  ),
                ),
              );
            }).toList(),
          ),
        ),

        // ── Charts ────────────────────────────────────────────────────
        Expanded(
          child: !state.isSimulating && state.spots.values.every((s) => s.isEmpty)
              ? _IdlePlaceholder(deviceId: deviceId)
              : _ChartStack(deviceId: deviceId),
        ),
      ],
    );
  }
}

// ── Idle placeholder shown before simulation starts ───────────────────────────

class _IdlePlaceholder extends ConsumerWidget {
  final int deviceId;
  const _IdlePlaceholder({required this.deviceId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.monitor_heart_outlined, size: 72, color: cs.primaryContainer),
        const SizedBox(height: 16),
        Text('No active session',
             style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        Text('Press Start Simulation to begin live monitoring.',
             textAlign: TextAlign.center,
             style: TextStyle(color: cs.onSurfaceVariant)),
      ]),
    );
  }
}

// ── Stacked charts (one per visible channel) ──────────────────────────────────

class _ChartStack extends ConsumerWidget {
  final int deviceId;
  const _ChartStack({required this.deviceId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state    = ref.watch(monitorProvider(deviceId));
    final visible  = state.visibleChannels;
    final channels = _channelConfigs.entries
        .where((e) => visible.contains(e.key))
        .toList();

    return ListView.builder(
      padding:     const EdgeInsets.fromLTRB(12, 4, 12, 4),
      itemCount:   channels.length,
      itemBuilder: (_, i) => _ChannelPanel(
        deviceId: deviceId,
        channelKey: channels[i].key,
        config:     channels[i].value,
      ),
    );
  }
}

// ── Single channel panel (chart + stats) ─────────────────────────────────────

class _ChannelPanel extends ConsumerWidget {
  final int            deviceId;
  final String         channelKey;
  final _ChannelConfig config;
  const _ChannelPanel({
    required this.deviceId,
    required this.channelKey,
    required this.config,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state  = ref.watch(monitorProvider(deviceId));
    final spots  = state.spots[channelKey] ?? [];
    final stats  = state.stats[channelKey] ?? ChannelStats.empty;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Compute rolling X window
    double minX = 0, maxX = 30;
    if (spots.isNotEmpty) {
      maxX = spots.last.x;
      minX = (maxX - 30).clamp(0.0, double.infinity);
    }

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Channel label row ──────────────────────────────────────
            Row(children: [
              Container(
                width: 12, height: 12,
                decoration: BoxDecoration(
                  color: config.color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
              Text('${config.label}  (${config.unit})',
                   style: const TextStyle(
                     fontWeight: FontWeight.bold, fontSize: 13)),
              const Spacer(),
              // Latest value badge
              if (stats.latest != 0)
                Text(
                  '${stats.latest.toStringAsFixed(channelKey == 'ECG' ? 3 : 1)} ${config.unit}',
                  style: TextStyle(
                    color:      config.color,
                    fontWeight: FontWeight.bold,
                    fontSize:   15,
                  ),
                ),
            ]),
            const SizedBox(height: 8),

            // ── Chart ─────────────────────────────────────────────────
            SizedBox(
              height: 120,
              child: spots.isEmpty
                  ? Center(
                      child: Text('Waiting for data…',
                                  style: TextStyle(color: Colors.grey.shade500)))
                  : LineChart(
                      duration: Duration.zero, // no animation — prioritise accuracy
                      LineChartData(
                        minX: minX,
                        maxX: maxX,
                        minY: config.minY,
                        maxY: config.maxY,
                        clipData: const FlClipData.all(),
                        gridData: FlGridData(
                          show:               true,
                          drawVerticalLine:   false,
                          horizontalInterval: _gridInterval(config),
                          getDrawingHorizontalLine: (_) => FlLine(
                            color:       isDark
                                ? Colors.white.withAlpha(15)
                                : Colors.black.withAlpha(15),
                            strokeWidth: 1,
                          ),
                        ),
                        borderData: FlBorderData(show: false),
                        titlesData: FlTitlesData(
                          leftTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles:    true,
                              reservedSize:  40,
                              interval:      _gridInterval(config),
                              getTitlesWidget: (value, _) => Text(
                                value.toStringAsFixed(0),
                                style: TextStyle(
                                  fontSize: 10,
                                  color:    Colors.grey.shade500,
                                ),
                              ),
                            ),
                          ),
                          rightTitles: const AxisTitles(
                              sideTitles: SideTitles(showTitles: false)),
                          topTitles: const AxisTitles(
                              sideTitles: SideTitles(showTitles: false)),
                          bottomTitles: const AxisTitles(
                              sideTitles: SideTitles(showTitles: false)),
                        ),
                        lineBarsData: [
                          LineChartBarData(
                            spots:    spots,
                            color:    config.color,
                            barWidth: channelKey == 'ECG' ? 1.2 : 2.0,
                            isCurved: channelKey != 'ECG',
                            curveSmoothness: 0.1,
                            dotData:  const FlDotData(show: false),
                            belowBarData: BarAreaData(
                              show:  true,
                              color: config.color.withAlpha(18),
                            ),
                          ),
                        ],
                      ),
                    ),
            ),

            const SizedBox(height: 8),

            // ── Min / Max / Avg row ────────────────────────────────────
            if (stats.latest != 0)
              Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                _StatCell(label: 'MIN',  value: stats.min, unit: config.unit, color: Colors.blue),
                _StatCell(label: 'AVG',  value: stats.avg, unit: config.unit, color: config.color),
                _StatCell(label: 'MAX',  value: stats.max, unit: config.unit, color: ClinicalColors.alertAmber),
              ]),
          ],
        ),
      ),
    );
  }

  double _gridInterval(_ChannelConfig cfg) {
    final range = cfg.maxY - cfg.minY;
    return (range / 4).roundToDouble();
  }
}

class _StatCell extends StatelessWidget {
  final String label;
  final double value;
  final String unit;
  final Color  color;
  const _StatCell({
    required this.label,
    required this.value,
    required this.unit,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final decimals = unit == 'mV' ? 3 : 1;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Text(label,
           style: TextStyle(
             fontSize:   10,
             color:      Colors.grey.shade500,
             fontWeight: FontWeight.w500,
           )),
      const SizedBox(height: 2),
      Text('${value.toStringAsFixed(decimals)} $unit',
           style: TextStyle(
             fontSize:   13,
             color:      color,
             fontWeight: FontWeight.bold,
           )),
    ]);
  }
}

// ── Action bar ────────────────────────────────────────────────────────────────

class _ActionBar extends ConsumerWidget {
  final int deviceId;
  const _ActionBar({required this.deviceId});

  Future<void> _pickPatientAndStart(BuildContext context, WidgetRef ref) async {
    final selected = await showModalBottomSheet<PatientModel>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => _PatientPickerSheet(ref: ref),
    );
    if (selected == null) return;
    if (!context.mounted) return;
    ref
        .read(monitorProvider(deviceId).notifier)
        .startSimulation(selected.patientId, selected.name);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state    = ref.watch(monitorProvider(deviceId));
    final notifier = ref.read(monitorProvider(deviceId).notifier);
    final cs       = Theme.of(context).colorScheme;

    return Container(
      padding:    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: cs.outlineVariant.withAlpha(100)),
        ),
      ),
      child: Row(children: [
        // Session info
        if (state.sessionId != null)
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Session #${state.sessionId}',
                  style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13),
                ),
                if (state.activePatientName != null)
                  Text(
                    state.activePatientName!,
                    style: TextStyle(
                      color:      cs.primary,
                      fontSize:   12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
          )
        else
          const Expanded(child: SizedBox.shrink()),

        // Start / Stop button
        state.isSimulating
            ? FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: ClinicalColors.alertRed,
                ),
                onPressed: state.isStartingOrStopping ? null : notifier.stopSimulation,
                icon:  state.isStartingOrStopping
                    ? const SizedBox(width: 16, height: 16,
                                     child: CircularProgressIndicator(
                                       strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.stop_circle_outlined),
                label: const Text('Stop Simulation'),
              )
            : FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: ClinicalColors.online,
                ),
                onPressed: state.isStartingOrStopping || !state.isConnected
                    ? null
                    : () => _pickPatientAndStart(context, ref),
                icon:  state.isStartingOrStopping
                    ? const SizedBox(width: 16, height: 16,
                                     child: CircularProgressIndicator(
                                       strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.play_circle_outlined),
                label: const Text('Start Simulation'),
              ),
      ]),
    );
  }
}

// ── Patient picker bottom sheet ───────────────────────────────────────────────

class _PatientPickerSheet extends StatefulWidget {
  final WidgetRef ref;
  const _PatientPickerSheet({required this.ref});

  @override
  State<_PatientPickerSheet> createState() => _PatientPickerSheetState();
}

class _PatientPickerSheetState extends State<_PatientPickerSheet> {
  late final Future<List<PatientModel>> _patientsFuture;

  @override
  void initState() {
    super.initState();
    _patientsFuture = _loadPatients();
  }

  Future<List<PatientModel>> _loadPatients() async {
    final dio = widget.ref.read(apiClientProvider);
    final response = await dio.get(ApiConfig.patientsEndpoint);
    final list = response.data as List<dynamic>;
    return list.map((j) => PatientModel.fromJson(j as Map<String, dynamic>)).toList();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return DraggableScrollableSheet(
      initialChildSize: 0.55,
      minChildSize:     0.35,
      maxChildSize:     0.85,
      expand: false,
      builder: (_, scrollController) => Column(
        children: [
          // Handle
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Container(
              width: 36, height: 4,
              decoration: BoxDecoration(
                color:        cs.outlineVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Row(children: [
              const Icon(Icons.person_search_outlined, size: 20),
              const SizedBox(width: 8),
              Text('Select Patient',
                   style: Theme.of(context).textTheme.titleMedium?.copyWith(
                     fontWeight: FontWeight.bold,
                   )),
            ]),
          ),
          const Divider(height: 1),
          Expanded(
            child: FutureBuilder<List<PatientModel>>(
              future: _patientsFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return Center(
                    child: Text('Failed to load patients',
                                style: TextStyle(color: cs.error)),
                  );
                }
                final patients = snapshot.data!;
                if (patients.isEmpty) {
                  return const Center(child: Text('No patients found'));
                }
                return ListView.builder(
                  controller:  scrollController,
                  itemCount:   patients.length,
                  itemBuilder: (_, i) {
                    final p = patients[i];
                    return ListTile(
                      leading: CircleAvatar(
                        backgroundColor: cs.primaryContainer,
                        child: Text(
                          p.name.isNotEmpty ? p.name[0].toUpperCase() : '?',
                          style: TextStyle(
                            color:      cs.onPrimaryContainer,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      title:    Text(p.name),
                      subtitle: Text('MRN: ${p.mrn}',
                                    style: TextStyle(color: cs.onSurfaceVariant)),
                      onTap: () => Navigator.of(context).pop(p),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
