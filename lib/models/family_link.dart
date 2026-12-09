enum LinkStatus { menunggu, disetujui }

/// Hubungan antara satu pasien dan satu anggota keluarga.
class FamilyLink {
  FamilyLink({
    required this.patientId,
    required this.familyId,
    this.status = LinkStatus.menunggu,
  });

  final String patientId;
  final String familyId;
  LinkStatus status;

  /// Apakah pengguna ini bagian dari tautan.
  bool involves(String userId) => patientId == userId || familyId == userId;

  /// Orang di seberang tautan. Pasien → keluarga, keluarga → pasien.
  String otherSide(String userId) => userId == patientId ? familyId : patientId;

  /// Dari satu baris tabel `family_links` di Supabase. Juga dipakai untuk
  /// cadangan di HP.
  factory FamilyLink.fromRow(Map<String, dynamic> row) => FamilyLink(
        patientId: row['patient_id'] as String,
        familyId: row['family_id'] as String,
        status: LinkStatus.values.byName(row['status'] as String),
      );

  Map<String, dynamic> toJson() => {
        'patient_id': patientId,
        'family_id': familyId,
        'status': status.name,
      };
}
