import 'dart:async';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import '../api/signalr_service.dart';
import '../config.dart';
import '../models/reading_models.dart';
import '../providers/auth_provider.dart';
import '../providers/devices_provider.dart';

// ── Constants ─────────────────────────────────────────────────────────────────

const _allChannels  = ['ECG', 'SpO2', 'Pressure'];
const _windowPoints = 300; // 30 s @ 10 Hz

// ── Supporting types ──────────────────────────────────────────────────────────

class ChannelStats {
  final double min;
  final double max;
  final double avg;
  final double latest;
  final String unit;

  const ChannelStats({
    required this.min,
    required this.max,
    required this.avg,
    required this.latest,
    required this.unit,
  });

  static const empty = ChannelStats(min: 0, max: 0, avg: 0, latest: 0, unit: '');

  ChannelStats copyWithLatest(double value, String u) => ChannelStats(
        min:    math.min(min, value),
        max:    math.max(max, value),
        avg:    avg == 0 ? value : (avg * 0.95 + value * 0.05), // EMA
        latest: value,
        unit:   u,
      );
}

class LiveAlert {
  final int      id;
  final String   severity;
  final String   message;
  final DateTime receivedAt;

  const LiveAlert({
    required this.id,
    required this.severity,
    required this.message,
    required this.receivedAt,
  });
}

// ── State ─────────────────────────────────────────────────────────────────────

class MonitorState {
  final bool              isConnecting;
  final bool              isConnected;
  final bool              isSimulating;
  final bool              isStartingOrStopping;
  final int?              sessionId;
  final String?           activePatientName;
  final Map<String, List<FlSpot>> spots;
  final Map<String, ChannelStats> stats;
  final List<LiveAlert>   alerts;
  final Set<String>       visibleChannels;
  final String?           error;

  const MonitorState({
    this.isConnecting          = false,
    this.isConnected           = false,
    this.isSimulating          = false,
    this.isStartingOrStopping  = false,
    this.sessionId,
    this.activePatientName,
    this.spots                 = const {},
    this.stats                 = const {},
    this.alerts                = const [],
    this.visibleChannels       = const {'ECG', 'SpO2', 'Pressure'},
    this.error,
  });

  MonitorState copyWith({
    bool?              isConnecting,
    bool?              isConnected,
    bool?              isSimulating,
    bool?              isStartingOrStopping,
    int?               sessionId,
    bool               clearSession = false,
    String?            activePatientName,
    bool               clearPatient = false,
    Map<String, List<FlSpot>>? spots,
    Map<String, ChannelStats>? stats,
    List<LiveAlert>?   alerts,
    Set<String>?       visibleChannels,
    String?            error,
    bool               clearError = false,
  }) =>
      MonitorState(
        isConnecting:         isConnecting         ?? this.isConnecting,
        isConnected:          isConnected          ?? this.isConnected,
        isSimulating:         isSimulating         ?? this.isSimulating,
        isStartingOrStopping: isStartingOrStopping ?? this.isStartingOrStopping,
        sessionId:         clearSession ? null : (sessionId ?? this.sessionId),
        activePatientName: clearPatient ? null : (activePatientName ?? this.activePatientName),
        spots:        spots        ?? this.spots,
        stats:        stats        ?? this.stats,
        alerts:       alerts       ?? this.alerts,
        visibleChannels: visibleChannels ?? this.visibleChannels,
        error:        clearError ? null : (error ?? this.error),
      );
}

// ── Notifier ──────────────────────────────────────────────────────────────────

class MonitorNotifier extends StateNotifier<MonitorState> {
  MonitorNotifier(this._ref, this._deviceId)
      : super(MonitorState(
          spots: {for (final c in _allChannels) c: []},
          stats: {for (final c in _allChannels) c: ChannelStats.empty},
        )) {
    _init();
  }

  final Ref _ref;
  final int _deviceId;

  late final SignalRService _signalR;
  StreamSubscription<ReadingDto>? _readingSub;
  StreamSubscription<AlertDto>?   _alertSub;
  Timer?                          _uiTimer;
  // Auto-dismiss timers keyed by alert id (alertId may be 0 for real-time-only alerts,
  // so we also key by receivedAt millis to keep them unique)
  final _dismissTimers = <String, Timer>{};

  // Mutable internal buffers — not in state; published by _uiTimer
  final _pendingSpots = <String, List<FlSpot>>{
    for (final c in _allChannels) c: [],
  };
  final _pendingStats = <String, ChannelStats>{
    for (final c in _allChannels) c: ChannelStats.empty,
  };
  var _dirty = false;

  // X-axis: elapsed seconds from first reading
  DateTime? _firstReadingAt;

  // ── Init ────────────────────────────────────────────────────────────────

  Future<void> _init() async {
    final token = _ref.read(authNotifierProvider).user?.token ?? '';
    _signalR = SignalRService(token: token);

    state = state.copyWith(isConnecting: true);
    try {
      await _signalR.connect();
      _readingSub = _signalR.readings.listen(_onReading);
      _alertSub   = _signalR.alerts.listen(_onAlert);
      await _signalR.subscribeDevice(_deviceId);
      state = state.copyWith(isConnecting: false, isConnected: true, clearError: true);
    } catch (e) {
      state = state.copyWith(
        isConnecting: false,
        error: 'SignalR connection failed: $e',
      );
    }

    // Flush buffered chart data to state ~12fps (independent of read rate)
    _uiTimer = Timer.periodic(const Duration(milliseconds: 80), (_) {
      if (!mounted || !_dirty) return;
      _dirty = false;
      state = state.copyWith(
        spots: {for (final c in _allChannels) c: List.unmodifiable(_pendingSpots[c]!)},
        stats: Map.unmodifiable(_pendingStats),
      );
    });
  }

  // ── SignalR handlers ─────────────────────────────────────────────────────

  void _onReading(ReadingDto r) {
    if (!mounted) return;

    _firstReadingAt ??= r.timestamp;
    final elapsed = r.timestamp.difference(_firstReadingAt!).inMilliseconds / 1000.0;

    final spots = _pendingSpots[r.channel];
    if (spots == null) return;

    spots.add(FlSpot(elapsed, r.value));
    if (spots.length > _windowPoints) spots.removeAt(0);

    final prev = _pendingStats[r.channel] ?? ChannelStats.empty;
    _pendingStats[r.channel] = prev == ChannelStats.empty
        ? ChannelStats(min: r.value, max: r.value, avg: r.value, latest: r.value, unit: r.unit)
        : prev.copyWithLatest(r.value, r.unit);

    _dirty = true;
  }

  void _onAlert(AlertDto a) {
    if (!mounted) return;
    final alert = LiveAlert(
      id:         a.alertId,
      severity:   a.severity,
      message:    a.message,
      receivedAt: DateTime.now(),
    );
    final updated = [alert, ...state.alerts].take(5).toList();
    state = state.copyWith(alerts: updated);

    // Auto-dismiss after 8 s (Critical) or 5 s (Warning/Info)
    final timerKey = '${a.alertId}_${alert.receivedAt.millisecondsSinceEpoch}';
    final duration = a.severity == 'Critical'
        ? const Duration(seconds: 8)
        : const Duration(seconds: 5);
    _dismissTimers[timerKey]?.cancel();
    _dismissTimers[timerKey] = Timer(duration, () {
      if (!mounted) return;
      _dismissTimers.remove(timerKey);
      final current = List<LiveAlert>.from(state.alerts);
      current.removeWhere((l) =>
          l.id == alert.id && l.receivedAt == alert.receivedAt);
      state = state.copyWith(alerts: current);
    });
  }

  // ── Simulation control ───────────────────────────────────────────────────

  Future<void> startSimulation(int patientId, String patientName) async {
    if (state.isStartingOrStopping) return;
    state = state.copyWith(isStartingOrStopping: true, clearError: true);

    try {
      final dio      = _ref.read(apiClientProvider);
      final response = await dio.post(
        '${ApiConfig.devicesEndpoint}/$_deviceId/simulate',
        data: {'action': 'start', 'patientId': patientId},
      );

      final sessionId = response.data['sessionId'] as int;

      // Subscribe to the new session group
      await _signalR.subscribeSession(sessionId);

      // Clear old chart data
      for (final c in _allChannels) {
        _pendingSpots[c]!.clear();
        _pendingStats[c] = ChannelStats.empty;
      }
      _firstReadingAt = null;
      _dirty = true;

      state = state.copyWith(
        isSimulating:         true,
        isStartingOrStopping: false,
        sessionId:            sessionId,
        activePatientName:    patientName,
        spots: {for (final c in _allChannels) c: []},
        stats: {for (final c in _allChannels) c: ChannelStats.empty},
      );

      // Refresh device list so dashboard status reflects Online
      _ref.invalidate(devicesProvider);
    } on DioException catch (e) {
      state = state.copyWith(
        isStartingOrStopping: false,
        error: ApiException.fromDio(e).message,
      );
    } catch (e) {
      state = state.copyWith(isStartingOrStopping: false, error: e.toString());
    }
  }

  Future<void> stopSimulation() async {
    if (state.isStartingOrStopping) return;
    state = state.copyWith(isStartingOrStopping: true, clearError: true);

    try {
      final sid = state.sessionId;
      if (sid != null) await _signalR.unsubscribeSession(sid);

      final dio = _ref.read(apiClientProvider);
      await dio.post(
        '${ApiConfig.devicesEndpoint}/$_deviceId/simulate',
        data: {'action': 'stop'},
      );

      // Clear chart buffers so the idle placeholder shows immediately
      for (final c in _allChannels) {
        _pendingSpots[c]!.clear();
        _pendingStats[c] = ChannelStats.empty;
      }
      _firstReadingAt = null;
      _dirty = false;

      state = state.copyWith(
        isSimulating:         false,
        isStartingOrStopping: false,
        clearSession:         true,
        clearPatient:         true,
        alerts:               const [],
        spots: {for (final c in _allChannels) c: []},
        stats: {for (final c in _allChannels) c: ChannelStats.empty},
      );

      // Refresh device list so dashboard status reflects Offline
      _ref.invalidate(devicesProvider);
    } on DioException catch (e) {
      state = state.copyWith(
        isStartingOrStopping: false,
        error: ApiException.fromDio(e).message,
      );
    } catch (e) {
      state = state.copyWith(isStartingOrStopping: false, error: e.toString());
    }
  }

  // ── UI helpers ───────────────────────────────────────────────────────────

  void toggleChannel(String channel) {
    final next = Set<String>.from(state.visibleChannels);
    if (next.contains(channel)) {
      if (next.length > 1) next.remove(channel); // keep at least one
    } else {
      next.add(channel);
    }
    state = state.copyWith(visibleChannels: next);
  }

  void dismissAlert(int index) {
    final updated = List<LiveAlert>.from(state.alerts)..removeAt(index);
    state = state.copyWith(alerts: updated);
  }

  // ── Dispose ───────────────────────────────────────────────────────────────

  @override
  void dispose() {
    _uiTimer?.cancel();
    _readingSub?.cancel();
    _alertSub?.cancel();
    for (final t in _dismissTimers.values) {
      t.cancel();
    }
    _dismissTimers.clear();
    _signalR.dispose();
    super.dispose();
  }
}

// ── Provider ──────────────────────────────────────────────────────────────────

final monitorProvider =
    StateNotifierProvider.family<MonitorNotifier, MonitorState, int>(
  (ref, deviceId) => MonitorNotifier(ref, deviceId),
);
