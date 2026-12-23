import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/doctor_report.dart';
import '../models/label_scan.dart';
import '../models/medicine_answer.dart';
import '../models/voice_answer.dart';
import '../models/voice_report.dart';
import '../models/weekly_summary.dart';
import '../supabase_config.dart';
import '../utils.dart';

/// Galat dari fitur AI. [message] aman ditampilkan ke pengguna.
class AiException implements Exception {
  const AiException(this.message, {this.code});

  final String message;

  /// Kode dari Edge Function, misalnya `AI_SIBUK` atau `KUOTA_HABIS`.
  final String? code;

  @override
  String toString() => message;
}

/// Mengirim satu permintaan fitur AI dan mengembalikan isi `hasil`.
typedef AiCall = Future<Map<String, dynamic>> Function(
  String feature,
  Map<String, dynamic> input,
);

/// Pintu ke Edge Function `ai` (AI-1 sampai AI-5).
///
/// Kunci Gemini hanya ada di server. Aplikasi mengirim permintaan dengan
/// token login pengguna, jadi pengguna wajib sudah masuk.
class AiService {
  AiService({AiCall? call}) : _call = call ?? _callEdgeFunction;

  final AiCall _call;

  /// Batas foto dari Edge Function: sekitar 3 MB.
  static const maxPhotoBytes = 3000000;

  /// AI-1: membaca foto etiket obat dari apotek.
  Future<LabelScanResult> scanLabel(Uint8List photo) async {
    final result = await _call('pindai_etiket', _photoInput(photo));
    return LabelScanResult.fromJson(result);
  }

  /// Foto untuk Edge Function: `gambar` (base64) dan `tipe_gambar`.
  static Map<String, dynamic> _photoInput(Uint8List photo) {
    final mimeType = imageTypeOf(photo);
    if (mimeType == null) {
      throw const AiException(
        'Format foto tidak didukung. Pakai foto JPG atau PNG.',
      );
    }
    if (photo.length > maxPhotoBytes) {
      throw const AiException('Foto terlalu besar. Coba ambil foto lagi.');
    }
    return {'gambar': base64Encode(photo), 'tipe_gambar': mimeType};
  }

  /// AI-2: memahami jawaban pasien yang tidak cocok dengan kata kunci di HP.
  /// [medicine] berisi nama dan kekuatan obat saja, tanpa nama pasien.
  Future<VoiceAnswer> understandVoice(String transcript, {String? medicine}) async {
    final text = transcript.trim();
    if (text.isEmpty) throw const AiException('Jawaban belum terdengar. Coba ulangi.');
    final result = await _call('lapor_suara', {
      // Batas Edge Function: 300 dan 80 karakter.
      'teks': text.length > 300 ? text.substring(0, 300) : text,
      if (medicine != null && medicine.trim().isNotEmpty)
        'obat': medicine.trim().length > 80 ? medicine.trim().substring(0, 80) : medicine.trim(),
    });
    return VoiceAnswer.fromAi(result, text);
  }

  /// AI-2 lapor bebas: mengambil obat yang diminum, tensi, gula darah, dan
  /// keluhan dari satu kalimat. [scheduledMedicines] berisi nama obat di
  /// jadwal pasien (tanpa nama pasien) supaya ejaan yang salah dengar tetap
  /// dikenali.
  Future<VoiceReport> understandReport(
    String transcript, {
    required List<String> scheduledMedicines,
    required DateTime now,
  }) async {
    final text = transcript.trim();
    if (text.isEmpty) throw const AiException('Laporan belum terdengar. Coba ulangi.');
    // Batas Edge Function: 500 karakter, 30 obat, dan 80 karakter per nama.
    final names = {
      for (final name in scheduledMedicines)
        if (name.trim().isNotEmpty) name.trim().length > 80 ? name.trim().substring(0, 80) : name.trim(),
    };
    final result = await _call('lapor_bebas', {
      'teks': text.length > 500 ? text.substring(0, 500) : text,
      'sekarang': formatTime(now),
      'obat_jadwal': names.take(30).toList(),
    });
    return VoiceReport.fromAi(result, text);
  }

  /// AI-3: menuliskan angka seminggu yang sudah dihitung aplikasi menjadi
  /// 3–5 kalimat dan saran untuk keluarga.
  Future<Map<String, dynamic>> weeklySummary(WeeklyDigest digest, {required String greeting}) async {
    final result = await _call('ringkasan_mingguan', digest.toAiInput(greeting));
    final text = result['ringkasan'];
    if (text is! String || text.trim().isEmpty) throw const AiException(_general);
    return result;
  }

  /// AI-4: menuliskan catatan sejak kontrol terakhir menjadi laporan satu
  /// halaman untuk dokter. Angkanya sudah dihitung aplikasi ([data]).
  Future<Map<String, dynamic>> doctorReport(DoctorReportData data) async {
    final result = await _call('laporan_dokter', data.toAiInput());
    final adherence = result['kepatuhan'];
    final trend = result['tren'];
    if (adherence is! String || adherence.trim().isEmpty || trend is! String || trend.trim().isEmpty) {
      throw const AiException(_general);
    }
    return result;
  }

  /// AI-5: menjawab pertanyaan tentang [medicine]. Foto etiket atau brosur
  /// ([photo]) tidak wajib, tetapi jawabannya lebih akurat.
  Future<MedicineAnswer> explainMedicine(String question, {String? medicine, Uint8List? photo}) async {
    final text = question.trim();
    if (text.isEmpty) throw const AiException('Tulis atau ucapkan pertanyaannya dulu.');
    final result = await _call('penjelasan_obat', {
      // Batas Edge Function: 300 karakter.
      'pertanyaan': text.length > 300 ? text.substring(0, 300) : text,
      ..._medicineInput(medicine, photo),
    });
    return MedicineAnswer.fromAi(result);
  }

  /// Ringkasan umum (tanpa etiket) selalu sama untuk obat yang sama, jadi
  /// disimpan selama aplikasi terbuka supaya cepat dan hemat kuota.
  final _summaries = <String, MedicineSummary>{};

  /// AI-5: ringkasan kegunaan, cara minum, dan efek samping satu obat.
  Future<MedicineSummary> summarizeMedicine({String? medicine, Uint8List? photo}) async {
    final input = _medicineInput(medicine, photo);
    final key = photo == null ? (input['obat'] as String).toLowerCase() : null;
    final saved = _summaries[key];
    if (saved != null) return saved;
    final summary = MedicineSummary.fromAi(await _call('ringkasan_obat', input));
    if (key != null && summary.known) _summaries[key] = summary;
    return summary;
  }

  static Map<String, dynamic> _medicineInput(String? medicine, Uint8List? photo) {
    final name = medicine?.trim() ?? '';
    if (name.isEmpty && photo == null) {
      throw const AiException('Pilih atau ketik nama obatnya dulu, atau foto etiketnya.');
    }
    return {
      // Batas Edge Function: 100 karakter.
      if (name.isNotEmpty) 'obat': name.length > 100 ? name.substring(0, 100) : name,
      if (photo != null) ..._photoInput(photo),
    };
  }

  /// Jenis gambar dari beberapa byte pertamanya. Null kalau bukan JPEG, PNG,
  /// atau WebP (misalnya HEIC dari iPhone yang belum diubah).
  static String? imageTypeOf(Uint8List bytes) {
    bool startsWith(List<int> prefix, [int offset = 0]) {
      if (bytes.length < offset + prefix.length) return false;
      for (var i = 0; i < prefix.length; i++) {
        if (bytes[offset + i] != prefix[i]) return false;
      }
      return true;
    }

    if (startsWith([0xFF, 0xD8, 0xFF])) return 'image/jpeg';
    if (startsWith([0x89, 0x50, 0x4E, 0x47])) return 'image/png';
    if (startsWith([0x52, 0x49, 0x46, 0x46]) &&
        startsWith([0x57, 0x45, 0x42, 0x50], 8)) {
      return 'image/webp';
    }
    return null;
  }

  /// Gemma 4 kadang butuh 2 menit saat ramai; Edge Function berhenti di 150
  /// detik, jadi aplikasi menunggu sedikit lebih lama dari itu.
  static const _timeout = Duration(seconds: 160);

  static const _offline =
      'Tidak bisa menghubungi server. Periksa koneksi internet lalu coba lagi.';
  static const _general =
      'AI belum bisa membaca permintaan ini. Silakan isi secara manual.';

  static Future<Map<String, dynamic>> _callEdgeFunction(
    String feature,
    Map<String, dynamic> input,
  ) async {
    if (!SupabaseConfig.isSet) {
      throw const AiException(
        'Fitur AI butuh koneksi ke server. Silakan isi secara manual.',
      );
    }
    try {
      final response = await Supabase.instance.client.functions
          .invoke('ai', body: {'fitur': feature, 'masukan': input})
          .timeout(_timeout);
      final data = response.data;
      if (data is Map && data['ok'] == true && data['hasil'] is Map) {
        return Map<String, dynamic>.from(data['hasil'] as Map);
      }
      throw const AiException(_general);
    } on FunctionsFetchException {
      throw const AiException(_offline);
    } on FunctionException catch (e) {
      throw errorFrom(e.status, e.details);
    } on TimeoutException {
      throw const AiException(
        'AI terlalu lama menjawab. Coba lagi nanti atau isi secara manual.',
        code: 'WAKTU_HABIS',
      );
    } on AiException {
      rethrow;
    } catch (_) {
      throw const AiException(_offline);
    }
  }

  /// Pesan untuk pengguna dari jawaban gagal Edge Function.
  ///
  /// Edge Function `ai` mengirim `{"ok": false, "galat": {"kode", "pesan"}}`.
  /// Jawaban lain (misalnya batas waktu Supabase) diberi pesan dari status.
  static AiException errorFrom(int status, Object? details) {
    if (details is Map && details['galat'] is Map) {
      final error = details['galat'] as Map;
      final message = error['pesan'];
      if (message is String && message.isNotEmpty) {
        return AiException(message, code: error['kode'] as String?);
      }
    }
    return AiException(switch (status) {
      401 => 'Sesi login berakhir. Silakan keluar lalu masuk lagi.',
      429 => 'Kuota AI hari ini sudah habis. Silakan isi secara manual.',
      503 || 546 => 'AI sedang sibuk. Coba lagi beberapa saat lagi.',
      504 => 'AI terlalu lama menjawab. Coba lagi nanti.',
      _ => _general,
    });
  }
}

/// Layanan AI yang dipakai aplikasi.
final aiService = AiService();
