import 'dart:async';

import 'package:signalr_netcore/signalr_client.dart';

import '../config.dart';
import '../models/reading_models.dart';

/// Wraps a single HubConnection for the TelemetryHub.
/// Owned (and disposed) by MonitorNotifier — not a singleton.
class SignalRService {
  SignalRService({required this.token});

  final String token;

  HubConnection? _connection;

  final _readingController = StreamController<ReadingDto>.broadcast();
  final _alertController   = StreamController<AlertDto>.broadcast();

  Stream<ReadingDto> get readings => _readingController.stream;
  Stream<AlertDto>   get alerts   => _alertController.stream;

  HubConnectionState get connectionState =>
      _connection?.state ?? HubConnectionState.Disconnected;

  // ── Connect ───────────────────────────────────────────────────────────────

  Future<void> connect() async {
    final url = '${ApiConfig.baseUrl}${ApiConfig.telemetryHubEndpoint}';

    _connection = HubConnectionBuilder()
        .withUrl(
          url,
          options: HttpConnectionOptions(
            accessTokenFactory: () async => token,
            // Force WebSockets — avoids the /negotiate round-trip on Chrome
            transport: HttpTransportType.WebSockets,
            skipNegotiation: true,
          ),
        )
        .withAutomaticReconnect(retryDelays: [0, 2000, 5000, 10000])
        .build();

    // ── Server → Client handlers ──────────────────────────────────────────
    _connection!.on('ReceiveReading', (args) {
      if (args == null || args.isEmpty) return;
      try {
        final raw = args[0];
        final map = raw is Map<String, dynamic>
            ? raw
            : Map<String, dynamic>.from(raw as Map);
        _readingController.add(ReadingDto.fromJson(map));
      } catch (_) {}
    });

    _connection!.on('ReceiveAlert', (args) {
      if (args == null || args.isEmpty) return;
      try {
        final raw = args[0];
        final map = raw is Map<String, dynamic>
            ? raw
            : Map<String, dynamic>.from(raw as Map);
        _alertController.add(AlertDto.fromJson(map));
      } catch (_) {}
    });

    await _connection!.start();
  }

  // ── Subscribe / unsubscribe ───────────────────────────────────────────────

  Future<void> subscribeDevice(int deviceId) async {
    await _invoke('SubscribeDevice', [deviceId]);
  }

  Future<void> unsubscribeDevice(int deviceId) async {
    await _invoke('UnsubscribeDevice', [deviceId]);
  }

  Future<void> subscribeSession(int sessionId) async {
    await _invoke('SubscribeSession', [sessionId]);
  }

  Future<void> unsubscribeSession(int sessionId) async {
    await _invoke('UnsubscribeSession', [sessionId]);
  }

  // ── Disconnect ────────────────────────────────────────────────────────────

  Future<void> disconnect() async {
    await _connection?.stop();
    _connection = null;
  }

  Future<void> dispose() async {
    await disconnect();
    await _readingController.close();
    await _alertController.close();
  }

  // ── Helper ────────────────────────────────────────────────────────────────

  Future<void> _invoke(String method, List<Object> args) async {
    if (_connection?.state == HubConnectionState.Connected) {
      try {
        await _connection!.invoke(method, args: args);
      } catch (_) {}
    }
  }
}
