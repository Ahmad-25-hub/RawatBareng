/// Peran akun. Nilainya sama dengan enum `user_role` di Supabase.
/// Akun klinik hanya dipakai di dashboard web, tidak di aplikasi HP.
enum Role { pasien, keluarga, klinik }

class AppUser {
  AppUser({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    this.inviteCode,
  });

  final String id; // UUID dari Supabase Auth
  final String name;
  final String email;
  final Role role;
  String? inviteCode; // khusus pasien, dipakai keluarga untuk menautkan akun

  /// Nama panggilan: "Ibu Siti Aminah" → "Ibu Siti", "Rina Wulandari" → "Rina".
  String get shortName {
    final words = name.split(' ');
    const titles = ['ibu', 'bu', 'bapak', 'pak'];
    if (words.length > 1 && titles.contains(words.first.toLowerCase())) {
      return '${words[0]} ${words[1]}';
    }
    return words.first;
  }

  /// Dari satu baris tabel `profiles` di Supabase.
  factory AppUser.fromRow(Map<String, dynamic> row) => AppUser(
        id: row['id'] as String,
        name: row['name'] as String,
        email: row['email'] as String? ?? '',
        role: Role.values.byName(row['role'] as String),
        inviteCode: row['invite_code'] as String?,
      );

  /// Untuk cadangan di HP (dipakai saat tidak ada internet).
  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'email': email,
        'role': role.name,
        'invite_code': inviteCode,
      };

  factory AppUser.fromJson(Map<String, dynamic> json) => AppUser.fromRow(json);
}
