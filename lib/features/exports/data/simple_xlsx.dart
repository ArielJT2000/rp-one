import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// Genera un .xlsx mínimo (OOXML) con una o más hojas. Sin dependencias de Google.
class SimpleXlsx {
  SimpleXlsx();

  final List<_Sheet> _sheets = [];

  void addSheet(String name, List<List<Object?>> rows) {
    final safe = name
        .replaceAll(RegExp(r'[\\/*?:\[\]]'), '-')
        .trim();
    _sheets.add(_Sheet(
      name: safe.isEmpty ? 'Hoja${_sheets.length + 1}' : safe.substring(0, safe.length.clamp(0, 31)),
      rows: rows,
    ));
  }

  Uint8List encode() {
    if (_sheets.isEmpty) {
      addSheet('Hoja1', [
        ['Sin datos'],
      ]);
    }

    final archive = Archive();
    void addXml(String path, String xml) {
      final data = utf8.encode(xml);
      archive.addFile(ArchiveFile(path, data.length, data));
    }

    addXml(
      '[Content_Types].xml',
      '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
  <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
  <Default Extension="xml" ContentType="application/xml"/>
  <Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>
  ${_sheets.asMap().entries.map((e) => '<Override PartName="/xl/worksheets/sheet${e.key + 1}.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>').join()}
</Types>''',
    );

    addXml(
      '_rels/.rels',
      '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>
</Relationships>''',
    );

    addXml(
      'xl/workbook.xml',
      '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"
 xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
  <sheets>
    ${_sheets.asMap().entries.map((e) => '<sheet name="${_esc(e.value.name)}" sheetId="${e.key + 1}" r:id="rId${e.key + 1}"/>').join()}
  </sheets>
</workbook>''',
    );

    addXml(
      'xl/_rels/workbook.xml.rels',
      '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  ${_sheets.asMap().entries.map((e) => '<Relationship Id="rId${e.key + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet${e.key + 1}.xml"/>').join()}
</Relationships>''',
    );

    for (var i = 0; i < _sheets.length; i++) {
      addXml('xl/worksheets/sheet${i + 1}.xml', _sheetXml(_sheets[i]));
    }

    final encoded = ZipEncoder().encode(archive);
    return Uint8List.fromList(encoded);
  }

  static String _sheetXml(_Sheet sheet) {
    final buf = StringBuffer();
    buf.write(
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
      '<sheetData>',
    );
    for (var r = 0; r < sheet.rows.length; r++) {
      final row = sheet.rows[r];
      buf.write('<row r="${r + 1}">');
      for (var c = 0; c < row.length; c++) {
        final ref = '${_col(c)}${r + 1}';
        final cell = row[c];
        if (cell == null) continue;
        if (cell is num) {
          buf.write('<c r="$ref"><v>${cell.toDouble()}</v></c>');
        } else {
          buf.write(
            '<c r="$ref" t="inlineStr"><is><t>${_esc(cell.toString())}</t></is></c>',
          );
        }
      }
      buf.write('</row>');
    }
    buf.write('</sheetData></worksheet>');
    return buf.toString();
  }

  static String _col(int index) {
    var n = index;
    final chars = <String>[];
    do {
      chars.insert(0, String.fromCharCode(65 + (n % 26)));
      n = (n ~/ 26) - 1;
    } while (n >= 0);
    return chars.join();
  }

  static String _esc(String s) => s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;');
}

class _Sheet {
  _Sheet({required this.name, required this.rows});
  final String name;
  final List<List<Object?>> rows;
}
