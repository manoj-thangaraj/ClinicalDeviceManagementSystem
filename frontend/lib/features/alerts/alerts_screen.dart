import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/models/reading_models.dart';
import '../../core/providers/alerts_provider.dart';
import '../../core/api/api_client.dart';
import '../../core/config.dart';

class AlertsScreen extends ConsumerStatefulWidget {
  const AlertsScreen({super.key});

  @override
  ConsumerState<AlertsScreen> createState() => _AlertsScreenState();
}

class _AlertsScreenState extends ConsumerState<AlertsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;

  static const _filters = ['active', 'acknowledged', 'all'];
  static const _labels  = ['Active', 'Acknowledged', 'All'];

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 3, vsync: this);
    _tabs.addListener(() {
      if (!_tabs.indexIsChanging) {
        ref.read(alertFilterProvider.notifier).state = _filters[_tabs.index];
      }
    });
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final alertsAsync = ref.watch(alertsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Alerts'),
        bottom: TabBar(
          controller: _tabs,
          tabs: _labels.map((l) => Tab(text: l)).toList(),
        ),
      ),
      body: alertsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => _ErrorState(
          message: e.toString(),
          onRetry: () => ref.invalidate(alertsProvider),
        ),
        data: (alerts) => RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(alertsProvider);
            ref.invalidate(unacknowledgedCountProvider);
            await ref.read(alertsProvider.future);
          },
          child: alerts.isEmpty
              ? const _EmptyState()
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                  itemCount: alerts.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (_, i) => _AlertCard(
                    alert: alerts[i],
                    onAcknowledge: alerts[i].acknowledged
                        ? null
                        : () => _acknowledge(alerts[i].alertId),
                  ),
                ),
        ),
      ),
    );
  }

  Future<void> _acknowledge(int alertId) async {
    final dio = ref.read(apiClientProvider);
    try {
      await dio.post('${ApiConfig.alertsEndpoint}/$alertId/acknowledge');
      ref.invalidate(alertsProvider);
      ref.invalidate(unacknowledgedCountProvider);
    } on Exception catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to acknowledge: $e')),
        );
      }
    }
  }
}

// ── Alert card ─────────────────────────────────────────────────────────────

class _AlertCard extends StatelessWidget {
  final AlertDto      alert;
  final VoidCallback? onAcknowledge;

  const _AlertCard({required this.alert, this.onAcknowledge});

  @override
  Widget build(BuildContext context) {
    final cs     = Theme.of(context).colorScheme;
    final colors = _severityColors(alert.severity, cs);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          children: [
            // Severity stripe
            Container(width: 6, color: colors.stripe),
            Expanded(
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Icon
                    Padding(
                      padding: const EdgeInsets.only(top: 2, right: 12),
                      child: Icon(_severityIcon(alert.severity),
                          color: colors.stripe, size: 22),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              _SeverityChip(
                                  severity: alert.severity, colors: colors),
                              const SizedBox(width: 8),
                              Text(
                                alert.deviceSerial,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(alert.message,
                              style: TextStyle(
                                  color: cs.onSurface.withValues(alpha: 0.85))),
                          const SizedBox(height: 6),
                          Text(
                            DateFormat('dd MMM yyyy  HH:mm:ss')
                                .format(alert.createdAt.toLocal()),
                            style: TextStyle(
                                fontSize: 12,
                                color: cs.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                    if (onAcknowledge != null) ...[
                      const SizedBox(width: 8),
                      IconButton.filledTonal(
                        icon: const Icon(Icons.check, size: 20),
                        tooltip: 'Acknowledge',
                        onPressed: onAcknowledge,
                        style: IconButton.styleFrom(
                            backgroundColor: colors.stripe.withValues(alpha: 0.15)),
                      ),
                    ] else
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Icon(Icons.check_circle_outline,
                            size: 20, color: cs.outline),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SeverityChip extends StatelessWidget {
  final String        severity;
  final _SeverityColors colors;
  const _SeverityChip({required this.severity, required this.colors});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color:        colors.stripe.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        severity.toUpperCase(),
        style: TextStyle(
          fontSize:   11,
          fontWeight: FontWeight.bold,
          color:      colors.stripe,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}

// ── Helpers ────────────────────────────────────────────────────────────────

class _SeverityColors {
  final Color stripe;
  const _SeverityColors({required this.stripe});
}

_SeverityColors _severityColors(String severity, ColorScheme cs) {
  return switch (severity.toLowerCase()) {
    'critical' => _SeverityColors(stripe: Colors.red.shade700),
    'warning'  => _SeverityColors(stripe: Colors.amber.shade700),
    _          => _SeverityColors(stripe: cs.primary),
  };
}

IconData _severityIcon(String severity) {
  return switch (severity.toLowerCase()) {
    'critical' => Icons.error_rounded,
    'warning'  => Icons.warning_amber_rounded,
    _          => Icons.info_rounded,
  };
}

// ── States ──────────────────────────────────────────────────────────────────

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.notifications_none_rounded,
            size: 64, color: cs.onSurfaceVariant.withValues(alpha: 0.4)),
        const SizedBox(height: 12),
        Text('No alerts', style: Theme.of(context).textTheme.titleMedium),
      ]),
    );
  }
}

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
          Text('Failed to load alerts',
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
