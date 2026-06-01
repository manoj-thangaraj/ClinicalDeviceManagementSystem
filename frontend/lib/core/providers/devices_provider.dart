import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import '../config.dart';
import '../models/device_models.dart';

// ---------------------------------------------------------------------------
// Fetch all devices — re-fetches automatically when the auth token changes
// because apiClientProvider is watched (not read) inside.
// ---------------------------------------------------------------------------
final devicesProvider = FutureProvider<List<DeviceModel>>((ref) async {
  final dio = ref.watch(apiClientProvider);
  try {
    final response = await dio.get(ApiConfig.devicesEndpoint);
    final list = response.data as List<dynamic>;
    return list.map((j) => DeviceModel.fromJson(j as Map<String, dynamic>)).toList();
  } on DioException catch (e) {
    throw ApiException.fromDio(e);
  }
});

// ---------------------------------------------------------------------------
// Refresh helper — call ref.invalidate(devicesProvider) to force a reload
// ---------------------------------------------------------------------------
extension DevicesRefresh on WidgetRef {
  void refreshDevices() => invalidate(devicesProvider);
}
