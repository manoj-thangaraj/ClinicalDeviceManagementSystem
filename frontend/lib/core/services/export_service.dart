import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../models/reading_models.dart';
import '../models/session_models.dart';
import 'download_helper_web.dart'
    if (dart.library.io) 'download_helper_stub.dart';

// ── Public API ────────────────────────────────────────────────────────────────

bool get supportsExport => kIsWeb;

/// Builds and downloads a CSV file for the given session.
void exportCsv(
  SessionModel session,
  Map<String, List<ReadingDto>> grouped,
) {
  final csv = _buildCsv(session, grouped);
  final bytes = Uint8List.fromList(csv.codeUnits);
  final filename =
      'session_${session.sessionId}_${_fileTs(session.startTime)}.csv';
  downloadFile(filename, bytes, 'text/csv;charset=utf-8;');
}

/// Builds and downloads a PDF file for the given session.
Future<void> exportPdf(
  SessionModel session,
  Map<String, List<ReadingDto>> grouped,
) async {
  final bytes = await _buildPdf(session, grouped);
  final filename =
      'session_${session.sessionId}_${_fileTs(session.startTime)}.pdf';
  downloadFile(filename, bytes, 'application/pdf');
}

// ── CSV builder ───────────────────────────────────────────────────────────────

String _buildCsv(
  SessionModel session,
  Map<String, List<ReadingDto>> grouped,
) {
  final buf = StringBuffer();
  final ts  = DateFormat('dd MMM yyyy HH:mm:ss').format(DateTime.now().toLocal());

  buf.writeln('Clinical Device Management System - Session Export');
  buf.writeln('Generated: $ts');
  buf.writeln();

  buf.writeln('SESSION INFORMATION');
  buf.writeln('Session ID,${session.sessionId}');
  buf.writeln('Device,"${session.deviceSerial}"');
  buf.writeln('Patient,"${session.patientName}"');
  buf.writeln('Start Time,"${session.formattedStart}"');
  buf.writeln('Duration,"${session.formattedDuration}"');
  buf.writeln('Status,${session.isActive ? "Active" : "Completed"}');
  buf.writeln();

  final channels = ['ECG', 'SpO2', 'Pressure'];
  buf.writeln('CHANNEL STATISTICS');
  buf.writeln('Channel,Min,Avg,Max,Unit');
  for (final ch in channels) {
    final readings = grouped[ch] ?? [];
    if (readings.isEmpty) {
      buf.writeln('$ch,—,—,—,—');
      continue;
    }
    double mn = readings.first.value, mx = readings.first.value, sum = 0;
    for (final r in readings) {
      mn  = math.min(mn, r.value);
      mx  = math.max(mx, r.value);
      sum += r.value;
    }
    final avg = sum / readings.length;
    final dec = ch == 'ECG' ? 3 : 1;
    final unit = readings.first.unit;
    buf.writeln('$ch,${mn.toStringAsFixed(dec)},${avg.toStringAsFixed(dec)},${mx.toStringAsFixed(dec)},$unit');
  }
  buf.writeln();

  buf.writeln('READINGS');
  buf.writeln('Timestamp,Channel,Value,Unit');
  final allReadings = <ReadingDto>[];
  for (final ch in channels) {
    allReadings.addAll(grouped[ch] ?? []);
  }
  allReadings.sort((a, b) => a.timestamp.compareTo(b.timestamp));
  for (final r in allReadings) {
    final iso = r.timestamp.toUtc().toIso8601String();
    final dec = r.channel == 'ECG' ? 6 : 2;
    buf.writeln('$iso,${r.channel},${r.value.toStringAsFixed(dec)},${r.unit}');
  }

  return buf.toString();
}

// ── PDF builder ───────────────────────────────────────────────────────────────

Future<Uint8List> _buildPdf(
  SessionModel session,
  Map<String, List<ReadingDto>> grouped,
) async {
  final doc  = pw.Document();
  final font = pw.Font.helvetica();
  final bold = pw.Font.helveticaBold();
  final ts   = DateFormat('dd MMM yyyy HH:mm:ss').format(DateTime.now().toLocal());

  final channels = ['ECG', 'SpO2', 'Pressure'];
  final units    = {'ECG': 'mV', 'SpO2': '%', 'Pressure': 'mmHg'};
  final colors   = {
    'ECG':      PdfColors.blue700,
    'SpO2':     PdfColors.teal600,
    'Pressure': PdfColors.purple600,
  };

  // Precompute stats
  final stats = <String, _Stats>{};
  for (final ch in channels) {
    final readings = grouped[ch] ?? [];
    stats[ch] = _Stats.fromReadings(readings);
  }

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      theme: pw.ThemeData.withFont(
        base: font,
        bold: bold,
      ),
      margin: const pw.EdgeInsets.all(36),
      build: (ctx) => [
        // ── Title header ────────────────────────────────────────────────
        pw.Container(
          decoration: const pw.BoxDecoration(
            color: PdfColors.blue800,
            borderRadius: pw.BorderRadius.all(pw.Radius.circular(6)),
          ),
          padding: const pw.EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'Clinical Device Management System',
                style: pw.TextStyle(
                  font:      bold,
                  fontSize:  14,
                  color:     PdfColors.white,
                ),
              ),
              pw.Text(
                'Session Report',
                style: pw.TextStyle(
                  font:      font,
                  fontSize:  11,
                  color:     PdfColors.blue100,
                ),
              ),
            ],
          ),
        ),
        pw.SizedBox(height: 16),

        // ── Session info table ───────────────────────────────────────────
        pw.Text(
          'Session Information',
          style: pw.TextStyle(font: bold, fontSize: 13),
        ),
        pw.SizedBox(height: 6),
        pw.Table(
          border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
          columnWidths: {
            0: const pw.FlexColumnWidth(1.4),
            1: const pw.FlexColumnWidth(2.6),
          },
          children: [
            _infoRow('Session ID',   '#${session.sessionId}',           bold, font),
            _infoRow('Device',       session.deviceSerial,               bold, font),
            _infoRow('Patient',      session.patientName,                bold, font),
            _infoRow('Start Time',   session.formattedStart,             bold, font),
            _infoRow('Duration',     session.formattedDuration,          bold, font),
            _infoRow('Status',       session.isActive ? 'Active' : 'Completed', bold, font),
            _infoRow('Generated',    ts,                                 bold, font),
          ],
        ),
        pw.SizedBox(height: 18),

        // ── Statistics table ────────────────────────────────────────────
        pw.Text(
          'Channel Statistics',
          style: pw.TextStyle(font: bold, fontSize: 13),
        ),
        pw.SizedBox(height: 6),
        pw.Table(
          border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
          columnWidths: {
            0: const pw.FlexColumnWidth(1.5),
            1: const pw.FlexColumnWidth(1),
            2: const pw.FlexColumnWidth(1),
            3: const pw.FlexColumnWidth(1),
            4: const pw.FlexColumnWidth(0.8),
            5: const pw.FlexColumnWidth(0.8),
          },
          children: [
            // Header row
            pw.TableRow(
              decoration: const pw.BoxDecoration(color: PdfColors.grey200),
              children: ['Channel', 'Min', 'Avg', 'Max', 'Unit', 'Points']
                  .map((h) => _cell(h, bold, isHeader: true))
                  .toList(),
            ),
            ...channels.map((ch) {
              final s   = stats[ch]!;
              final dec = ch == 'ECG' ? 3 : 1;
              final color = colors[ch]!;
              return pw.TableRow(children: [
                _coloredCell(ch, bold, color),
                _cell(s.isEmpty ? '—' : s.min.toStringAsFixed(dec), font),
                _cell(s.isEmpty ? '—' : s.avg.toStringAsFixed(dec), font),
                _cell(s.isEmpty ? '—' : s.max.toStringAsFixed(dec), font),
                _cell(units[ch] ?? '', font),
                _cell(s.isEmpty ? '0' : '${s.count}', font),
              ]);
            }),
          ],
        ),
        pw.SizedBox(height: 18),

        // ── Channel charts ───────────────────────────────────────────────
        pw.Text(
          'Waveform Charts',
          style: pw.TextStyle(font: bold, fontSize: 13),
        ),
        pw.SizedBox(height: 8),

        ...channels.map((ch) {
          final readings = grouped[ch] ?? [];
          final s        = stats[ch]!;
          final color    = colors[ch]!;
          final dec      = ch == 'ECG' ? 3 : 1;
          final unit     = units[ch] ?? '';
          final label    = ch == 'SpO2' ? 'SpO₂' : ch;

          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              // Channel label bar
              pw.Container(
                padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: pw.BoxDecoration(
                  color:        color,
                  borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
                ),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text(
                      '$label  ($unit)',
                      style: pw.TextStyle(
                        font: bold, fontSize: 11, color: PdfColors.white),
                    ),
                    if (!s.isEmpty)
                      pw.Text(
                        'Min ${s.min.toStringAsFixed(dec)}  '
                        'Avg ${s.avg.toStringAsFixed(dec)}  '
                        'Max ${s.max.toStringAsFixed(dec)}  $unit',
                        style: pw.TextStyle(
                          font: font, fontSize: 9, color: PdfColors.white),
                      ),
                  ],
                ),
              ),
              pw.SizedBox(height: 4),

              // Chart or no-data label
              readings.isEmpty
                  ? pw.Container(
                      height: 80,
                      alignment: pw.Alignment.center,
                      decoration: pw.BoxDecoration(
                        border: pw.Border.all(color: PdfColors.grey300, width: 0.5),
                        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
                      ),
                      child: pw.Text(
                        'No readings recorded',
                        style: pw.TextStyle(font: font, color: PdfColors.grey500),
                      ),
                    )
                  : pw.Container(
                      height: 90,
                      decoration: pw.BoxDecoration(
                        border: pw.Border.all(color: PdfColors.grey300, width: 0.5),
                        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
                        color: PdfColors.white,
                      ),
                      child: pw.CustomPaint(
                        size: const PdfPoint(double.infinity, 90),
                        painter: (canvas, size) => _drawChart(
                          canvas, size, readings, session.startTime, s, color),
                      ),
                    ),
              pw.SizedBox(height: 12),
            ],
          );
        }),
      ],
    ),
  );

  return doc.save();
}

// ── PDF chart painter ─────────────────────────────────────────────────────────

void _drawChart(
  PdfGraphics  canvas,
  PdfPoint     size,
  List<ReadingDto> readings,
  DateTime     sessionStart,
  _Stats       s,
  PdfColor     color,
) {
  if (readings.length < 2) return;

  const pad = 8.0;
  final w   = size.x - pad * 2;
  final h   = size.y - pad * 2;

  // Determine X range (elapsed seconds)
  final firstTs  = readings.first.timestamp;
  final lastTs   = readings.last.timestamp;
  final xRange   = lastTs.difference(firstTs).inMilliseconds / 1000.0;
  if (xRange <= 0) return;

  // Determine Y range with 10% padding
  final yPad  = (s.max - s.min) * 0.1 + 0.001;
  final yMin  = s.min - yPad;
  final yMax  = s.max + yPad;
  final yRange = yMax - yMin;

  // Decimate — draw at most 800 points for PDF performance
  final step  = math.max(1, readings.length ~/ 800);
  final pts   = <PdfPoint>[];
  for (int i = 0; i < readings.length; i += step) {
    final r  = readings[i];
    final xElapsed = r.timestamp.difference(firstTs).inMilliseconds / 1000.0;
    final nx = pad + (xElapsed / xRange) * w;
    // PDF Y-axis is bottom-up; invert so high values are at top
    final ny = pad + ((r.value - yMin) / yRange) * h;
    pts.add(PdfPoint(nx, ny));
  }

  if (pts.isEmpty) return;

  canvas
    ..setStrokeColor(color)
    ..setLineWidth(0.8)
    ..moveTo(pts.first.x, pts.first.y);
  for (final pt in pts.skip(1)) {
    canvas.lineTo(pt.x, pt.y);
  }
  canvas.strokePath();

  // Y-axis grid lines (3 lines)
  canvas.setStrokeColor(PdfColors.grey300);
  canvas.setLineWidth(0.3);
  for (int i = 1; i <= 3; i++) {
    final y = pad + (i / 4.0) * h;
    canvas
      ..moveTo(pad, y)
      ..lineTo(pad + w, y);
    canvas.strokePath();
  }
}

// ── PDF cell helpers ──────────────────────────────────────────────────────────

pw.TableRow _infoRow(String label, String value, pw.Font bold, pw.Font font) =>
    pw.TableRow(children: [
      _cell(label, bold, isHeader: true),
      _cell(value, font),
    ]);

pw.Widget _cell(String text, pw.Font font, {bool isHeader = false}) =>
    pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      child: pw.Text(
        text,
        style: pw.TextStyle(
          font:     font,
          fontSize: 10,
          color:    isHeader ? PdfColors.grey800 : PdfColors.grey900,
        ),
      ),
    );

pw.Widget _coloredCell(String text, pw.Font font, PdfColor color) =>
    pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      child: pw.Text(
        text,
        style: pw.TextStyle(font: font, fontSize: 10, color: color),
      ),
    );

// ── Stats helper ──────────────────────────────────────────────────────────────

class _Stats {
  final double min;
  final double max;
  final double avg;
  final int    count;

  const _Stats(this.min, this.max, this.avg, this.count);

  bool get isEmpty => count == 0;

  static _Stats fromReadings(List<ReadingDto> readings) {
    if (readings.isEmpty) return const _Stats(0, 0, 0, 0);
    double mn = readings.first.value;
    double mx = readings.first.value;
    double sum = 0;
    for (final r in readings) {
      if (r.value < mn) mn = r.value;
      if (r.value > mx) mx = r.value;
      sum += r.value;
    }
    return _Stats(mn, mx, sum / readings.length, readings.length);
  }
}

// ── Filename timestamp ────────────────────────────────────────────────────────

String _fileTs(DateTime dt) =>
    DateFormat('yyyyMMdd_HHmm').format(dt.toLocal());
