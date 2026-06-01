import 'package:intl/intl.dart';

class SessionModel {
  final int       sessionId;
  final int       deviceId;
  final String    deviceSerial;
  final int       patientId;
  final String    patientName;
  final DateTime  startTime;
  final DateTime? endTime;
  final bool      isActive;

  const SessionModel({
    required this.sessionId,
    required this.deviceId,
    required this.deviceSerial,
    required this.patientId,
    required this.patientName,
    required this.startTime,
    this.endTime,
    required this.isActive,
  });

  Duration? get duration => endTime?.difference(startTime);

  String get formattedStart =>
      DateFormat('dd MMM yyyy  HH:mm').format(startTime.toLocal());

  String get formattedDuration {
    final d = duration;
    if (d == null) return 'Active';
    final m = d.inMinutes;
    final s = d.inSeconds % 60;
    if (m >= 60) {
      return '${d.inHours}h ${m % 60}m';
    }
    return m > 0 ? '${m}m ${s}s' : '${s}s';
  }

  factory SessionModel.fromJson(Map<String, dynamic> j) => SessionModel(
        sessionId:    (j['sessionId']  as num).toInt(),
        deviceId:     (j['deviceId']   as num).toInt(),
        deviceSerial: j['deviceSerial'] as String? ?? '',
        patientId:    (j['patientId']  as num).toInt(),
        patientName:  j['patientName'] as String? ?? '',
        startTime:    DateTime.parse(j['startTime'] as String),
        endTime:      j['endTime'] != null
            ? DateTime.parse(j['endTime'] as String)
            : null,
        isActive:     j['isActive'] as bool? ?? false,
      );
}
