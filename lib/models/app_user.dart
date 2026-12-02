enum Role { pasien, keluarga }

class AppUser {
  AppUser({
    required this.id,
    required this.name,
    required this.email,
    required this.password,
    required this.role,
    this.inviteCode,
  });

  final String id;
  final String name;
  final String email;
  final String password; // hanya untuk penyimpanan lokal sementara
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

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'email': email,
        'password': password,
        'role': role.name,
        'inviteCode': inviteCode,
      };

  factory AppUser.fromJson(Map<String, dynamic> json) => AppUser(
        id: json['id'],
        name: json['name'],
        email: json['email'],
        password: json['password'],
        role: Role.values.byName(json['role']),
        inviteCode: json['inviteCode'],
      );
}
