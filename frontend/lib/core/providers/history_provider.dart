import 'package:dio/dio.dart';
import 'package:flutter/material.dart' show DateTimeRange;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import '../config.dart';
import '../models/reading_models.dart';
import '../models/session_models.dart';

// ── Session list ──────────────────────────────────────────────────────────────

/// All sessions (active + completed), newest first.
final allSessionsProvider = FutureProvider<List<SessionModel>>((ref) async {
  final dio = ref.watch(apiClientProvider);
  try {
    final response = await dio.get(ApiConfig.sessionsEndpoint);
    final list = response.data as List<dynamic>;
    return list
        .map((j) => SessionModel.fromJson(j as Map<String, dynamic>))
        .toList();
  } on DioException catch (e) {
    throw ApiException.fromDio(e);
  }
});

// ── Filters (drive the displayed session list) ────────────────────────────────

/// Null → show all devices.
final sessionDeviceFilterProvider = StateProvider<String?>((ref) => null);

/// Null → no date range restriction.
final sessionDateRangeProvider = StateProvider<DateTimeRange?>((ref) => null);

/// Derived list — applies device + date-range filters client-side.
final filteredSessionsProvider = Provider<AsyncValue<List<SessionModel>>>((ref) {
  final all       = ref.watch(allSessionsProvider);
  final device    = ref.watch(sessionDeviceFilterProvider);
  final dateRange = ref.watch(sessionDateRangeProvider);

  return all.whenData((sessions) {
    var list = sessions;
    if (device != null) {
      list = list.where((s) => s.deviceSerial == device).toList();
    }
    if (dateRange != null) {
      list = list.where((s) =>
          s.startTime.isAfter(dateRange.start) &&
          s.startTime.isBefore(dateRange.end.add(const Duration(days: 1)))).toList();
    }
    return list;
  });
});

/// Unique device serials extracted from the session list — used to populate
/// the device filter dropdown.
final sessionDeviceOptionsProvider = Provider<List<String>>((ref) {
  final all = ref.watch(allSessionsProvider).valueOrNull ?? [];
  final seen = <String>{};
  return all
      .map((s) => s.deviceSerial)
      .where((s) => s.isNotEmpty && seen.add(s))
      .toList();
});

// ── Selected session ──────────────────────────────────────────────────────────

final selectedSessionIdProvider = StateProvider<int?>((ref) => null);

final selectedSessionProvider = Provider<SessionModel?>((ref) {
  final id       = ref.watch(selectedSessionIdProvider);
  final sessions = ref.watch(allSessionsProvider).valueOrNull;
  if (id == null || sessions == null) return null;
  return sessions.where((s) => s.sessionId == id).firstOrNull;
});

// ── Readings for the selected session ────────────────────────────────────────

/// Grouped by channel: { 'ECG': [...], 'SpO2': [...], 'Pressure': [...] }
final historyReadingsProvider =
    FutureProvider<Map<String, List<ReadingDto>>>((ref) async {
  final sessionId = ref.watch(selectedSessionIdProvider);
  if (sessionId == null) return {};

  final dio = ref.watch(apiClientProvider);
  try {
    // Load up to 3 000 readings (≈ 1 000 per channel for a ~100 s session at 10 Hz).
    // For longer sessions the backend returns the earliest 3 000, which is fine
    // for a representative history chart.
    final response = await dio.get(
      '${ApiConfig.readingsEndpoint}/$sessionId',
      queryParameters: {'pageSize': 3000},
    );
    final list = response.data as List<dynamic>;
    final readings = list
        .map((j) => ReadingDto.fromJson(j as Map<String, dynamic>))
        .toList();

    final grouped = <String, List<ReadingDto>>{};
    for (final r in readings) {
      grouped.putIfAbsent(r.channel, () => []).add(r);
    }
    // Each channel's list is already timestamp-sorted (backend ORDER BY Timestamp)
    return grouped;
  } on DioException catch (e) {
    throw ApiException.fromDio(e);
  }
});
