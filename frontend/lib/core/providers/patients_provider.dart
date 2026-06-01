import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import '../config.dart';
import '../models/patient_models.dart';

// ---------------------------------------------------------------------------
// Search query — drives filtered patient list
// ---------------------------------------------------------------------------
final patientSearchProvider = StateProvider<String>((ref) => '');

// ---------------------------------------------------------------------------
// Fetch patients, filtered by the search query
// ---------------------------------------------------------------------------
final patientsProvider = FutureProvider<List<PatientModel>>((ref) async {
  final dio    = ref.watch(apiClientProvider);
  final search = ref.watch(patientSearchProvider);

  try {
    final response = await dio.get(
      ApiConfig.patientsEndpoint,
      queryParameters: search.trim().isEmpty ? null : {'search': search.trim()},
    );
    final list = response.data as List<dynamic>;
    return list.map((j) => PatientModel.fromJson(j as Map<String, dynamic>)).toList();
  } on DioException catch (e) {
    throw ApiException.fromDio(e);
  }
});
