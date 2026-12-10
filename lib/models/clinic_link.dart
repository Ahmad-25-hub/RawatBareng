import 'family_link.dart';

/// Tautan pasien dengan klinik atau rumah sakit (tabel `clinic_patients`).
///
/// Petugas klinik meminta tautan dengan kode undangan pasien dari dashboard
/// web. Pasien menyetujui atau menolak dari halaman "Klinik saya". Klinik
/// hanya bisa melihat data pasien setelah disetujui.
class ClinicLink {
  const ClinicLink({
    required this.clinicId,
    required this.clinicName,
    required this.status,
    required this.requestedAt,
    this.clinicAddress = '',
    this.approvedAt,
  });

  final String clinicId;
  final String clinicName;
  final String clinicAddress;
  final LinkStatus status;

  /// Waktu petugas memasukkan kode undangan.
  final DateTime requestedAt;

  /// Waktu pasien menyetujui. null selama masih menunggu.
  final DateTime? approvedAt;

  bool get isApproved => status == LinkStatus.disetujui;

  /// Dari satu baris `clinic_patients` yang diambil bersama `clinics(name, address)`.
  factory ClinicLink.fromRow(Map<String, dynamic> row) {
    final clinic = row['clinics'] as Map<String, dynamic>?;
    final approvedAt = row['approved_at'] as String?;
    return ClinicLink(
      clinicId: row['clinic_id'] as String,
      clinicName: clinic?['name'] as String? ?? 'Klinik',
      clinicAddress: clinic?['address'] as String? ?? '',
      status: LinkStatus.values.byName(row['status'] as String),
      requestedAt: DateTime.parse(row['created_at'] as String).toLocal(),
      approvedAt: approvedAt == null ? null : DateTime.parse(approvedAt).toLocal(),
    );
  }
}
