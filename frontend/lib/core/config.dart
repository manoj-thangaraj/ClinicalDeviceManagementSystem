class ApiConfig {
  // Change this to your local machine's IP when running on a physical device.
  // For Chrome / desktop: localhost works fine.
  static const baseUrl = 'http://localhost:5216';

  static const loginEndpoint          = '/api/auth/login';
  static const devicesEndpoint        = '/api/devices';
  static const patientsEndpoint       = '/api/patients';
  static const sessionsEndpoint       = '/api/sessions';
  static const readingsEndpoint       = '/api/readings';
  static const alertsEndpoint         = '/api/alerts';
  static const telemetryHubEndpoint   = '/hubs/telemetry';
}
