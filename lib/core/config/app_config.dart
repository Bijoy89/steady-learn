abstract final class AppConfig {
  static const appName = 'SteadyLearn';

  static const apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://jobs-task-api.bornocode.com/api/v1',
  );

  static const webSocketUrl = String.fromEnvironment(
    'WS_URL',
    defaultValue: 'wss://jobs-task-api.bornocode.com/ws',
  );

  static Uri resolve(String url) => Uri.parse(apiBaseUrl).resolve(url);
}
