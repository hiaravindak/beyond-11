/// Build-time Supabase configuration loaded via `--dart-define` or
/// `--dart-define-from-file`.
///
/// Never hardcode credentials or pass the secret/service-role key to Flutter.
abstract final class SupabaseEnvConfig {
  static const String url = String.fromEnvironment('SUPABASE_URL');
  static const String oauthRedirectUrl = 'beyond11://login-callback';

  static const String _publishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
  );
  static const String _anonKeyFallback = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
  );

  /// Public client key (Publishable key `sb_publishable_...` or anon key).
  static String get publishableKey =>
      _publishableKey.isNotEmpty ? _publishableKey : _anonKeyFallback;

  /// Optional public URL to `release/version.json` (e.g. GitHub Raw URL)
  /// for direct Android APK update checks.
  static const String updateMetadataUrl = String.fromEnvironment(
    'UPDATE_METADATA_URL',
  );

  static bool get isConfigured => url.isNotEmpty && publishableKey.isNotEmpty;
}
