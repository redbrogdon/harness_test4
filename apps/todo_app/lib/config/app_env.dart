/// Typed compile-time application environment configuration supplied via
/// `--dart-define-from-file=config/<env>.json`.
abstract final class AppEnv {
  /// Active environment identifier (e.g., `dev`, `staging`, `prod`).
  static const String environment = String.fromEnvironment(
    'APP_ENV',
    defaultValue: 'dev',
  );

  /// Human-readable application display name shown in app bars and titles.
  static const String displayName = String.fromEnvironment(
    'APP_DISPLAY_NAME',
    defaultValue: 'Todo',
  );

  /// Returns `true` when running in the local development environment.
  static bool get isDev => environment == 'dev';
}
