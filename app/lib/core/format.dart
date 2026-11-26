import 'package:intl/intl.dart';

String formatRs(double? v) {
  if (v == null) return '—';
  return '₹ ${NumberFormat.decimalPattern('en_IN').format(v.round())}';
}

String formatDate(DateTime? d, [String lang = 'hi']) {
  if (d == null) return '—';
  return DateFormat('dd-MM-yyyy').format(d);
}

String isoDate(DateTime d) => DateFormat('yyyy-MM-dd').format(d);

/// RFC 5545 calendar file for an RTI deadline reminder (no plugin needed).
String icsEvent({required String uid, required String title, required DateTime day, String description = ''}) {
  final d = DateFormat('yyyyMMdd').format(day);
  final stamp = DateFormat("yyyyMMdd'T'HHmmss'Z'").format(DateTime.now().toUtc());
  String esc(String s) => s.replaceAll('\\', '\\\\').replaceAll(',', '\\,').replaceAll(';', '\\;').replaceAll('\n', '\\n');
  return [
    'BEGIN:VCALENDAR',
    'VERSION:2.0',
    'PRODID:-//Rajasthan Nirman Nigrani//RTI//EN',
    'BEGIN:VEVENT',
    'UID:$uid@nirman-nigrani',
    'DTSTAMP:$stamp',
    'DTSTART;VALUE=DATE:$d',
    'SUMMARY:${esc(title)}',
    'DESCRIPTION:${esc(description)}',
    'BEGIN:VALARM',
    'TRIGGER:-PT9H',
    'ACTION:DISPLAY',
    'DESCRIPTION:${esc(title)}',
    'END:VALARM',
    'END:VEVENT',
    'END:VCALENDAR',
  ].join('\r\n');
}

/// CSV export (F8). RFC 4180 quoting.
String toCsv(List<List<Object?>> rows) {
  String cell(Object? v) {
    final s = v?.toString() ?? '';
    return (s.contains(',') || s.contains('"') || s.contains('\n')) ? '"${s.replaceAll('"', '""')}"' : s;
  }

  return rows.map((r) => r.map(cell).join(',')).join('\r\n');
}
