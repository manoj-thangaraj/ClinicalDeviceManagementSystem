class DeviceModel {
  final int deviceId;
  final String serialNumber;
  final String model;
  final String status;
  final DateTime? lastSeen;
  final DateTime? calibrationDate;

  const DeviceModel({
    required this.deviceId,
    required this.serialNumber,
    required this.model,
    required this.status,
    this.lastSeen,
    this.calibrationDate,
  });

  factory DeviceModel.fromJson(Map<String, dynamic> j) => DeviceModel(
        deviceId:        j['deviceId'] as int,
        serialNumber:    j['serialNumber'] as String,
        model:           j['model'] as String,
        status:          j['status'] as String,
        lastSeen:        j['lastSeen'] != null
            ? DateTime.parse(j['lastSeen'] as String)
            : null,
        calibrationDate: j['calibrationDate'] != null
            ? DateTime.parse(j['calibrationDate'] as String)
            : null,
      );

  // Convenience helpers used by the UI
  bool get isOnline      => status == 'Online';
  bool get isOffline     => status == 'Offline';
  bool get hasAlert      => status == 'Alert';
  bool get inMaintenance => status == 'Maintenance';
}
