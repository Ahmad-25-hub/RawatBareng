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

  Map<String, dynamic> toJson() => {
        'patientId': patientId,
        'familyId': familyId,
        'status': status.name,
      };

  factory FamilyLink.fromJson(Map<String, dynamic> json) => FamilyLink(
        patientId: json['patientId'],
        familyId: json['familyId'],
        status: LinkStatus.values.byName(json['status']),
      );
}
