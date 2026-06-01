import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import '../config.dart';
import '../models/reading_models.dart';

// 'active' | 'acknowledged' | 'all'
final alertFilterProvider = StateProvider<String>((ref) => 'active');

final alertsProvider = FutureProvider<List<AlertDto>>((ref) async {
  final dio    = ref.watch(apiClientProvider);
  final filter = ref.watch(alertFilterProvider);

  final bool? ack = switch (filter) {
    'active'       => false,
    'acknowledged' => true,
    _              => null,
  };

  try {
    final response = await dio.get(
      ApiConfig.alertsEndpoint,
      queryParameters: ack != null ? {'acknowledged': ack} : null,
    );
    final list = response.data as List<dynamic>;
    return list
        .map((j) => AlertDto.fromJson(j as Map<String, dynamic>))
        .toList();
  } on DioException catch (e) {
    throw ApiException.fromDio(e);
  }
});

// Used by AppShell badge — always fetches active (unacknowledged) count.
final unacknowledgedCountProvider = FutureProvider<int>((ref) async {
  final dio = ref.watch(apiClientProvider);
  try {
    final response = await dio.get(
      ApiConfig.alertsEndpoint,
      queryParameters: {'acknowledged': false},
    );
    final list = response.data as List<dynamic>;
    return list.length;
  } on DioException catch (_) {
    return 0;
  }
});
