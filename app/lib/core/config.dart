/// Build-time configuration via --dart-define. NOTHING secret belongs here:
/// the Supabase anon key is public by design (read-only RLS); the Gemini key
/// lives only in the Supabase edge function environment, never in the APK.
class AppConfig {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  /// Optional static data host: `$bundleBaseUrl/<district>.json` in the
  /// pipeline's app_bundle.json format (e.g. GitHub Pages or a Kaggle dataset mirror).
  static const bundleBaseUrl = String.fromEnvironment('BUNDLE_BASE_URL');

  static const contactEmail = String.fromEnvironment('CONTACT_EMAIL');

  static bool get hasSupabase => supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;
  static bool get hasBundle => bundleBaseUrl.isNotEmpty;
  static bool get hasAnySource => hasSupabase || hasBundle;
  static bool get aiAvailable => hasSupabase; // AI goes through the edge functions only
}
