/// ID akun demo di Supabase. Harus sama dengan `supabase/seed_demo.sql`.
///
/// Data contoh yang masih disimpan di HP (jadwal obat, stok, catatan, dll.)
/// memakai ID ini supaya muncul saat masuk dengan akun demo.
class DemoIds {
  DemoIds._();

  static const siti = '00000000-0000-4000-8000-000000000001'; // pasien@demo.com
  static const budi = '00000000-0000-4000-8000-000000000002'; // budi@demo.com
  static const rina = '00000000-0000-4000-8000-000000000003'; // keluarga@demo.com
  static const dimas = '00000000-0000-4000-8000-000000000004'; // dimas@demo.com
  static const klinik = '00000000-0000-4000-8000-000000000005'; // klinik@demo.com
  /// Pasien yang belum tertaut ke klinik, untuk mencoba "Tambah pasien".
  static const dewi = '00000000-0000-4000-8000-000000000006'; // dewi@demo.com

  static const password = 'demo123';
}
