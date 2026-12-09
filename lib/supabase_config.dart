/// Alamat dan kunci Supabase, diisi saat build lewat:
///
///   flutter run --dart-define-from-file=.env
///
/// `.env` tidak masuk Git; salin dari `.env.example` lalu isi dengan
/// Project URL dan publishable key dari Supabase → Project Settings → API.
/// Jangan pernah memakai secret / service_role key di aplikasi.
class SupabaseConfig {
  SupabaseConfig._();

  static const _rawUrl = String.fromEnvironment('SUPABASE_URL');
  static const publishableKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

  /// Hanya bagian `https://xxxx.supabase.co`. Path yang ikut tersalin dari
  /// dashboard (mis. `/rest/v1/`) dibuang, karena library Supabase menambahkan
  /// `/auth/v1` dan `/rest/v1` sendiri.
  static String get url => _rawUrl.isEmpty ? '' : Uri.parse(_rawUrl.trim()).origin;

  static bool get isSet => _rawUrl.isNotEmpty && publishableKey.isNotEmpty;
}
