import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/models/device_models.dart';
import '../../core/providers/devices_provider.dart';
import '../../core/router.dart';
import '../../core/theme/app_theme.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final devicesAsync = ref.watch(devicesProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Dashboard'),
        actions: [
          IconButton(
            icon:     const Icon(Icons.refresh),
            tooltip:  'Refresh',
            onPressed: () => ref.invalidate(devicesProvider),
          ),
        ],
      ),
      body: devicesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error:   (e, _) => _ErrorState(message: e.toString(), onRetry: () => ref.invalidate(devicesProvider)),
        data:    (devices) => devices.isEmpty
            ? const _EmptyState()
            : _DeviceGrid(devices: devices),
      ),
    );
  }
}

// ── Device grid ──────────────────────────────────────────────────────────────

class _DeviceGrid extends StatelessWidget {
  final List<DeviceModel> devices;
  const _DeviceGrid({required this.devices});

  @override
  Widget build(BuildContext context) {
    // Summary KPI row
    final online   = devices.where((d) => d.isOnline).length;
    final alerting = devices.where((d) => d.hasAlert).length;
    final offline  = devices.where((d) => d.isOffline).length;

    return CustomScrollView(
      slivers: [
        // ── Alert banner (shown when any device is in Alert state) ────────
        if (alerting > 0)
          SliverToBoxAdapter(
            child: Container(
              color: ClinicalColors.alertRed.withAlpha(26),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                children: [
                  const Icon(Icons.warning_amber_rounded,
                             color: ClinicalColors.alertRed),
                  const SizedBox(width: 8),
                  Text(
                    '$alerting device${alerting > 1 ? 's' : ''} in alert state',
                    style: const TextStyle(
                      color:      ClinicalColors.alertRed,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),

        // ── KPI summary row ───────────────────────────────────────────────
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Row(children: [
              _KpiChip(label: 'Online',  value: online,   color: ClinicalColors.online),
              const SizedBox(width: 8),
              _KpiChip(label: 'Offline', value: offline,  color: ClinicalColors.offline),
              const SizedBox(width: 8),
              _KpiChip(label: 'Alert',   value: alerting, color: ClinicalColors.alertRed),
            ]),
          ),
        ),

        // ── Device cards ──────────────────────────────────────────────────
        SliverPadding(
          padding: const EdgeInsets.all(16),
          sliver: SliverGrid(
            delegate: SliverChildBuilderDelegate(
              (context, i) => _DeviceCard(device: devices[i]),
              childCount: devices.length,
            ),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent:  300,
              mainAxisExtent:      160,
              crossAxisSpacing:    12,
              mainAxisSpacing:     12,
            ),
          ),
        ),
      ],
    );
  }
}

class _DeviceCard extends StatelessWidget {
  final DeviceModel device;
  const _DeviceCard({required this.device});

  Color _statusColor() {
    if (device.hasAlert)      return ClinicalColors.alertRed;
    if (device.isOnline)      return ClinicalColors.online;
    if (device.inMaintenance) return ClinicalColors.alertAmber;
    return ClinicalColors.offline;
  }

  @override
  Widget build(BuildContext context) {
    final cs    = Theme.of(context).colorScheme;
    final color = _statusColor();

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => context.go('/devices/${device.deviceId}'),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 10, height: 10,
                    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      device.status,
                      style: TextStyle(
                        color:      color,
                        fontSize:   12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                device.model,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 4),
              Text(
                device.serialNumber,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: cs.onSurfaceVariant,
                ),
              ),
              const Spacer(),
              if (device.lastSeen != null)
                Text(
                  'Last seen: ${_formatTime(device.lastSeen!)}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatTime(DateTime t) {
    final diff = DateTime.now().difference(t);
    if (diff.inMinutes < 1)  return 'just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours   < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }
}

class _KpiChip extends StatelessWidget {
  final String label;
  final int    value;
  final Color  color;
  const _KpiChip({required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color:        color.withAlpha(26),
        borderRadius: BorderRadius.circular(20),
        border:       Border.all(color: color.withAlpha(77)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Text(
          '$value',
          style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 16),
        ),
        const SizedBox(width: 4),
        Text(label, style: TextStyle(color: color, fontSize: 13)),
      ]),
    );
  }
}

// ── Loading / error / empty states ───────────────────────────────────────────

class _ErrorState extends StatelessWidget {
  final String   message;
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
          Text('Failed to load devices',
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

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.devices_other,
             size: 56,
             color: Theme.of(context).colorScheme.primaryContainer),
        const SizedBox(height: 16),
        const Text('No devices found'),
      ]),
    );
  }
}
