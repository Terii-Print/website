import 'dart:convert';
import 'dart:typed_data';

/// Decodes a CSV file's bytes. Files saved by Excel as "CSV UTF-8" decode as
/// UTF-8; files saved as plain "CSV" on Windows are Windows-1252, so we fall
/// back to that when the bytes are not valid UTF-8.
String decodeCsvBytes(Uint8List bytes) {
  try {
    return utf8.decode(bytes);
  } on FormatException {
    const cp1252 = <int, int>{
      0x80: 0x20AC, 0x82: 0x201A, 0x83: 0x0192, 0x84: 0x201E, 0x85: 0x2026,
      0x86: 0x2020, 0x87: 0x2021, 0x88: 0x02C6, 0x89: 0x2030, 0x8A: 0x0160,
      0x8B: 0x2039, 0x8C: 0x0152, 0x8E: 0x017D, 0x91: 0x2018, 0x92: 0x2019,
      0x93: 0x201C, 0x94: 0x201D, 0x95: 0x2022, 0x96: 0x2013, 0x97: 0x2014,
      0x98: 0x02DC, 0x99: 0x2122, 0x9A: 0x0161, 0x9B: 0x203A, 0x9C: 0x0153,
      0x9E: 0x017E, 0x9F: 0x0178,
    };
    return String.fromCharCodes(bytes.map((b) => cp1252[b] ?? b));
  }
}

/// Reads CSV text into rows of fields (RFC 4180): quoted fields, doubled
/// quotes, line breaks inside quotes, a leading BOM, CRLF or LF line ends.
/// The delimiter is detected from the header line: a comma, or a semicolon
/// as French Excel writes it. Blank lines are skipped.
List<List<String>> parseCsv(String text) {
  if (text.startsWith('﻿')) text = text.substring(1);
  final delim = _detectDelimiter(text);
  final rows = <List<String>>[];
  var row = <String>[];
  final field = StringBuffer();
  var inQuotes = false;
  final n = text.length;
  for (var i = 0; i < n; i++) {
    final c = text.codeUnitAt(i);
    if (inQuotes) {
      if (c == 0x22) {
        if (i + 1 < n && text.codeUnitAt(i + 1) == 0x22) {
          field.writeCharCode(0x22);
          i++;
        } else {
          inQuotes = false;
        }
      } else {
        field.writeCharCode(c);
      }
    } else if (c == 0x22) {
      inQuotes = true;
    } else if (c == delim) {
      row.add(field.toString());
      field.clear();
    } else if (c == 0x0D || c == 0x0A) {
      row.add(field.toString());
      field.clear();
      rows.add(row);
      row = <String>[];
      if (c == 0x0D && i + 1 < n && text.codeUnitAt(i + 1) == 0x0A) i++;
    } else {
      field.writeCharCode(c);
    }
  }
  if (field.isNotEmpty || row.isNotEmpty) {
    row.add(field.toString());
    rows.add(row);
  }
  return rows.where((r) => r.any((f) => f.trim().isNotEmpty)).toList();
}

int _detectDelimiter(String text) {
  var commas = 0, semis = 0;
  var q = false;
  for (var i = 0; i < text.length; i++) {
    final c = text.codeUnitAt(i);
    if (c == 0x22) {
      q = !q;
    } else if (!q && (c == 0x0A || c == 0x0D)) {
      break;
    } else if (!q && c == 0x2C) {
      commas++;
    } else if (!q && c == 0x3B) {
      semis++;
    }
  }
  return semis > commas ? 0x3B : 0x2C;
}

/// One CSV row, read by column name (case and spaces ignored).
class CsvRecord {
  CsvRecord(this.line, this._values);

  /// Line number in the file (the header is line 1).
  final int line;
  final Map<String, String> _values;

  String operator [](String column) => (_values[column] ?? '').trim();
}

class CsvTable {
  CsvTable(this.columns, this.records);
  final List<String> columns;
  final List<CsvRecord> records;

  bool has(String column) => columns.contains(column);
}

String _key(String s) => s.trim().toLowerCase().replaceAll(RegExp(r'\s+'), '_');

CsvTable readTable(String text) {
  final rows = parseCsv(text);
  if (rows.isEmpty) return CsvTable(const [], const []);
  final header = rows.first.map(_key).toList();
  final records = <CsvRecord>[];
  for (var r = 1; r < rows.length; r++) {
    final m = <String, String>{};
    for (var c = 0; c < header.length && c < rows[r].length; c++) {
      if (header[c].isNotEmpty) m[header[c]] = rows[r][c];
    }
    records.add(CsvRecord(r + 1, m));
  }
  return CsvTable(header, records);
}
