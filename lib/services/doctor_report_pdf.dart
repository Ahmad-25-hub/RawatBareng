import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../models/control_visit.dart';
import '../models/doctor_report.dart';
import '../utils.dart';

/// Membagikan file PDF lewat menu bagikan HP (atau mengunduhnya di web).
typedef PdfSharer = Future<void> Function(Uint8List bytes, String filename);

Future<void> sharePdfFile(Uint8List bytes, String filename) async {
  await Printing.sharePdf(bytes: bytes, filename: filename);
}

/// Contoh: "laporan-dokter-2026-12-24.pdf".
String doctorReportFilename(ControlVisit visit) => 'laporan-dokter-${isoDate(visit.date)}.pdf';

/// Laporan untuk dokter (AI-4) sebagai PDF A4, biasanya satu halaman.
///
/// Nama pasien hanya ada di PDF ini (dibuat di HP), tidak pernah dikirim ke AI.
Future<Uint8List> buildDoctorReportPdf({
  required DoctorReport report,
  required String patientName,
  required ControlVisit visit,
  List<DoctorQuestion> extraQuestions = const [],
}) async {
  final doc = pw.Document(title: 'Laporan untuk dokter', author: 'RawatBareng', creator: 'RawatBareng');
  const accent = PdfColor.fromInt(0xFF7C5CFC);
  const soft = PdfColor.fromInt(0xFF8A85A0);
  const line = PdfColor.fromInt(0xFFEAE6F5);

  pw.Widget text(String value, {double size = 10, bool bold = false, PdfColor? color}) => pw.Text(
    pdfSafe(value),
    style: pw.TextStyle(fontSize: size, fontWeight: bold ? pw.FontWeight.bold : null, color: color),
  );

  pw.Widget section(String title, List<pw.Widget> children) => pw.Padding(
    padding: const pw.EdgeInsets.only(top: 12),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        text(title, size: 12, bold: true, color: accent),
        pw.SizedBox(height: 4),
        ...children,
      ],
    ),
  );

  pw.Widget bullets(List<String> items, {bool numbered = false}) => pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      for (var i = 0; i < items.length; i++)
        pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 2),
          child: pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.SizedBox(width: 16, child: text(numbered ? '${i + 1}.' : '-')),
              pw.Expanded(child: text(items[i])),
            ],
          ),
        ),
    ],
  );

  List<String> statsRow(String name, String unit, ReadingStats? stats) => stats == null
      ? [name, 'Belum ada catatan', '', '', '', '']
      : [
          '$name ($unit)',
          '${stats.count}',
          stats.average,
          '${stats.highest.value} (${formatShortDate(stats.highest.date)})',
          '${stats.lowest.value} (${formatShortDate(stats.lowest.date)})',
          '${stats.first.value} -> ${stats.last.value}',
        ];

  final allQuestions = [...report.questions, for (final q in extraQuestions) q.text];

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(40, 36, 40, 36),
      footer: (context) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Divider(color: line),
          text(
            'Disusun aplikasi RawatBareng dari catatan pasien${report.fromAi ? ' dengan bantuan AI' : ''}. '
            'Angka dihitung aplikasi dari catatan minum obat dan catatan kesehatan. '
            'Bukan diagnosis.',
            size: 8,
            color: soft,
          ),
        ],
      ),
      build: (context) => [
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            pw.Expanded(child: text('Laporan untuk Dokter', size: 20, bold: true)),
            text('RawatBareng', size: 10, bold: true, color: accent),
          ],
        ),
        pw.SizedBox(height: 8),
        pw.Table(
          columnWidths: const {0: pw.FixedColumnWidth(110), 1: pw.FlexColumnWidth()},
          children: [
            for (final (label, value) in [
              ('Pasien', patientName),
              ('Kontrol', [formatDate(visit.date), visit.place, visit.doctor].where((s) => s.trim().isNotEmpty).join(' - ')),
              ('Periode catatan', '${report.period.label} (${report.period.days.length} hari)'),
              ('Dibuat', formatShortDate(report.createdAt)),
            ])
              pw.TableRow(
                children: [
                  pw.Padding(padding: const pw.EdgeInsets.only(bottom: 2), child: text(label, color: soft)),
                  text(value, bold: label == 'Pasien'),
                ],
              ),
          ],
        ),
        section('Obat yang diminum', [
          if (report.medicines.isEmpty)
            text('Tidak ada jadwal obat di periode ini.')
          else
            pw.TableHelper.fromTextArray(
              headers: const ['Obat', 'Aturan minum'],
              data: [for (final m in report.medicines) [pdfSafe(m.name), pdfSafe(m.rule)]],
              headerStyle: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
              cellStyle: const pw.TextStyle(fontSize: 9),
              headerDecoration: const pw.BoxDecoration(color: line),
              columnWidths: const {0: pw.FlexColumnWidth(2), 1: pw.FlexColumnWidth(5)},
              cellAlignment: pw.Alignment.centerLeft,
            ),
        ]),
        section('Kepatuhan minum obat', [
          text(
            report.total == 0
                ? 'Belum ada dosis yang tercatat.'
                : '${report.taken} dari ${report.total} dosis diminum (${report.percent}%)',
            size: 11,
            bold: true,
          ),
          pw.SizedBox(height: 2),
          text(report.adherenceText),
        ]),
        section('Tensi dan gula darah', [
          pw.TableHelper.fromTextArray(
            headers: const ['', 'Catatan', 'Rata-rata', 'Tertinggi', 'Terendah', 'Awal -> akhir'],
            data: [
              statsRow('Tensi', 'mmHg', report.bloodPressure),
              statsRow('Gula darah', 'mg/dL', report.sugar),
            ],
            headerStyle: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
            cellStyle: const pw.TextStyle(fontSize: 9),
            headerDecoration: const pw.BoxDecoration(color: line),
            cellAlignment: pw.Alignment.centerLeft,
          ),
          pw.SizedBox(height: 4),
          text(report.trendText),
        ]),
        section('Keluhan', [
          if (report.complaints.isEmpty) text('Tidak ada keluhan yang dicatat.') else bullets(report.complaints),
        ]),
        section('Pertanyaan untuk dokter', [
          if (allQuestions.isEmpty) text('Tidak ada pertanyaan.') else bullets(allQuestions, numbered: true),
        ]),
      ],
    ),
  );
  return doc.save();
}

/// Font bawaan PDF hanya memuat huruf Latin-1, jadi tanda baca lain dari AI
/// (kutip miring, tanda pisah, elipsis) diganti padanan sederhana.
String pdfSafe(String text) {
  const replacements = {
    '\u2018': "'", '\u2019': "'", '\u201A': "'", '\u2032': "'",
    '\u201C': '"', '\u201D': '"', '\u201E': '"', '\u2033': '"',
    '\u2013': '-', '\u2014': '-', '\u2212': '-', '\u2011': '-',
    '\u2026': '...', '\u2022': '-', '\u2192': '->', '\u2190': '<-',
    '\u2265': '>=', '\u2264': '<=',
    '\u2009': ' ', '\u202F': ' ', '\u200B': '',
  };
  final buffer = StringBuffer();
  for (final rune in text.runes) {
    final char = String.fromCharCode(rune);
    final replacement = replacements[char];
    if (replacement != null) {
      buffer.write(replacement);
    } else if (rune <= 0xFF) {
      buffer.write(char);
    } else if (rune >= 0x1F000 || (rune >= 0x2600 && rune <= 0x27BF) || rune == 0xFE0F) {
      // Emoji dan simbol hias dilewati.
    } else {
      buffer.write('?');
    }
  }
  return buffer.toString();
}
