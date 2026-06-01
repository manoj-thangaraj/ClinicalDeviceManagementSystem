class ReadingDto {
  final int      readingId;
  final int      sessionId;
  final DateTime timestamp;
  final String   channel;
  final double   value;
  final String   unit;

  const ReadingDto({
    required this.readingId,
    required this.sessionId,
    required this.timestamp,
    required this.channel,
    required this.value,
    required this.unit,
  });

  factory ReadingDto.fromJson(Map<String, dynamic> j) => ReadingDto(
        readingId: (j['readingId'] as num?)?.toInt() ?? 0,
        sessionId: (j['sessionId'] as num).toInt(),
        timestamp: DateTime.parse(j['timestamp'] as String),
        channel:   j['channel'] as String,
        value:     (j['value'] as num).toDouble(),
        unit:      j['unit'] as String,
      );
}

class AlertDto {
  final int      alertId;
  final int      deviceId;
  final String   deviceSerial;
  final String   severity;   // Info | Warning | Critical
  final String   message;
  final DateTime createdAt;
  final bool     acknowledged;

  const AlertDto({
    required this.alertId,
    required this.deviceId,
    required this.deviceSerial,
    required this.severity,
    required this.message,
    required this.createdAt,
    required this.acknowledged,
  });

  factory AlertDto.fromJson(Map<String, dynamic> j) => AlertDto(
        alertId:      (j['alertId'] as num).toInt(),
        deviceId:     (j['deviceId'] as num).toInt(),
        deviceSerial: j['deviceSerial'] as String? ?? '',
        severity:     j['severity'] as String,
        message:      j['message'] as String,
        createdAt:    DateTime.parse(j['createdAt'] as String),
        acknowledged: j['acknowledged'] as bool? ?? false,
      );
}
