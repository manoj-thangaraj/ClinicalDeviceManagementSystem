class PatientModel {
  final int patientId;
  final String name;
  final String dateOfBirth; // kept as String; format for display at the UI layer
  final String mrn;

  const PatientModel({
    required this.patientId,
    required this.name,
    required this.dateOfBirth,
    required this.mrn,
  });

  factory PatientModel.fromJson(Map<String, dynamic> j) => PatientModel(
        patientId:   j['patientId'] as int,
        name:        j['name'] as String,
        dateOfBirth: j['dateOfBirth'] as String,
        mrn:         j['mrn'] as String,
      );
}
