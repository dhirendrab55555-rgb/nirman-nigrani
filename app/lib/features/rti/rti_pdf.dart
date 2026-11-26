import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// Builds the RTI application PDF (A4).
///
/// The `pdf` package cannot shape Devanagari conjuncts, so any text that is not plain
/// Latin-1 (Hindi drafts, Hindi work titles) is laid out by Flutter's own text engine
/// (which shapes Hindi correctly with the system Noto font) and embedded as page images.
/// Plain English drafts are written as real, selectable PDF text.
Future<Uint8List> buildRtiPdf(String text, {String title = 'RTI Application'}) async {
  final doc = pw.Document(title: title, creator: 'Rajasthan Nirman Nigrani');
  if (_isLatin1(text)) {
    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(48),
      build: (_) => [
        for (final line in text.split('\n'))
          line.trim().isEmpty
              ? pw.SizedBox(height: 8)
              : pw.Padding(
                  padding: const pw.EdgeInsets.only(bottom: 2),
                  child: pw.Text(line, style: const pw.TextStyle(fontSize: 11, lineSpacing: 2)),
                ),
      ],
    ));
  } else {
    for (final png in await rasterizePages(text)) {
      doc.addPage(pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: pw.EdgeInsets.zero,
        build: (_) => pw.Image(pw.MemoryImage(png), fit: pw.BoxFit.fill),
      ));
    }
  }
  return doc.save();
}

bool _isLatin1(String s) => s.codeUnits.every((c) => c < 256);

/// Lays [text] out on A4-proportioned pages (595 x 842 pt, 48 pt margins) and returns PNGs.
Future<List<Uint8List>> rasterizePages(String text, {double scale = 2.5, double fontSize = 11.5}) async {
  const pageW = 595.0, pageH = 842.0, margin = 48.0;
  const contentW = pageW - 2 * margin, contentH = pageH - 2 * margin;
  final style = TextStyle(color: const Color(0xFF000000), fontSize: fontSize, height: 1.45);

  // Lay out every paragraph once, then paginate.
  final paras = <TextPainter>[];
  for (final line in text.split('\n')) {
    final tp = TextPainter(
      text: TextSpan(text: line.isEmpty ? ' ' : line, style: style),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: contentW);
    paras.add(tp);
  }
  final pages = <List<TextPainter>>[[]];
  var used = 0.0;
  for (final p in paras) {
    if (used + p.height > contentH && pages.last.isNotEmpty) {
      pages.add([]);
      used = 0;
    }
    pages.last.add(p);
    used += p.height;
  }

  final out = <Uint8List>[];
  for (final page in pages) {
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec)..scale(scale);
    canvas.drawRect(const Rect.fromLTWH(0, 0, pageW, pageH), Paint()..color = const Color(0xFFFFFFFF));
    var y = margin;
    for (final p in page) {
      p.paint(canvas, Offset(margin, y));
      y += p.height;
    }
    final img = await rec.endRecording().toImage((pageW * scale).round(), (pageH * scale).round());
    final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
    out.add(bytes!.buffer.asUint8List());
  }
  return out;
}
