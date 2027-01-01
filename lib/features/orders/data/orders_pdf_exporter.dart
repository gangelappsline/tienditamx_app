import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../../../core/utils/format.dart';
import '../domain/order_models.dart';

/// Genera reportes de órdenes en PDF sin dependencias externas:
/// PDF 1.4 con fuentes base Helvetica/Helvetica-Bold y codificación
/// WinAnsiEncoding (cubre todos los acentos y caracteres españoles).
/// Así el reporte se puede exportar aunque la tienda no tenga internet.
abstract final class OrdersPdfExporter {
  /// Construye el PDF en memoria.
  static Uint8List buildPdf({
    required List<Order> orders,
    DateTime? from,
    DateTime? to,
    PaymentMethod? paymentMethod,
    bool withoutCustomer = false,
    DateTime? generatedAt,
  }) {
    final generated = generatedAt ?? DateTime.now();
    final builder = _PdfBuilder();
    const pageWidth = 612.0; // Carta (puntos)
    const pageHeight = 792.0;
    const margin = 40.0;
    const tableWidth = pageWidth - 2 * margin;

    // Columnas: Folio, Fecha, Cliente, Pago, Artículos, Total.
    const columns = <_Column>[
      _Column('Folio', 0, 55),
      _Column('Fecha', 55, 92),
      _Column('Cliente', 147, 158),
      _Column('Pago', 305, 82),
      _Column('Art.', 387, 45),
      _Column('Total', 432, 100, right: true),
    ];

    double y = 38;
    builder.rect(margin, y, tableWidth, 6, color: _PdfColors.pink);
    y += 22;
    builder.text(
      'tienditaMX',
      margin,
      y,
      size: 18,
      bold: true,
      color: _PdfColors.navy,
    );
    y += 20;
    builder.text(
      'Reporte de órdenes',
      margin,
      y,
      size: 12,
      bold: true,
      color: _PdfColors.ink,
    );
    y += 20;

    final filters = <String>[];
    if (from != null) filters.add('Desde ${formatDateKey(from)}');
    if (to != null) filters.add('Hasta ${formatDateKey(to)}');
    if (paymentMethod != null) filters.add('Pago: ${paymentMethod.label}');
    if (withoutCustomer) filters.add('Solo sin cliente');

    builder.text(
      'Generado: ${_formatDateTime(generated)}',
      margin,
      y,
      size: 9,
      color: _PdfColors.muted,
    );
    y += 14;
    builder.text(
      filters.isEmpty ? 'Filtros: ninguno' : 'Filtros: ${filters.join(' · ')}',
      margin,
      y,
      size: 9,
      color: _PdfColors.muted,
      maxWidth: tableWidth,
    );
    y += 16;

    final totalSales = orders.fold<double>(0, (sum, o) => sum + o.total);
    builder.text(
      '${orders.length} ${orders.length == 1 ? 'orden' : 'órdenes'}  ·  '
      'Ventas: ${_money(totalSales)}',
      margin,
      y,
      size: 10,
      bold: true,
      color: _PdfColors.navy,
    );
    y += 22;

    // Encabezado de la tabla.
    const headerHeight = 24.0;
    builder.rect(margin, y, tableWidth, headerHeight, color: _PdfColors.navy);
    for (final column in columns) {
      final x = margin + column.offset;
      builder.text(
        column.label,
        column.right ? x + column.width - 6 : x + 6,
        y + 8,
        size: 9,
        bold: true,
        color: _PdfColors.white,
        maxWidth: column.width - 12,
        right: column.right,
      );
    }
    y += headerHeight;

    const rowHeight = 24.0;
    final bottomLimit = pageHeight - 52;

    for (var index = 0; index < orders.length; index++) {
      if (y + rowHeight > bottomLimit) {
        builder.newPage();
        y = 40;
        builder.rect(margin, y, tableWidth, headerHeight, color: _PdfColors.navy);
        for (final column in columns) {
          final x = margin + column.offset;
          builder.text(
            column.label,
            column.right ? x + column.width - 6 : x + 6,
            y + 8,
            size: 9,
            bold: true,
            color: _PdfColors.white,
            maxWidth: column.width - 12,
            right: column.right,
          );
        }
        y += headerHeight;
      }

      final order = orders[index];
      if (index.isOdd) {
        builder.rect(margin, y, tableWidth, rowHeight, color: _PdfColors.rowAlt);
      }
      builder.line(
        margin,
        y + rowHeight,
        margin + tableWidth,
        y + rowHeight,
        color: _PdfColors.border,
      );

      final values = <String>[
        '#${order.id}',
        order.createdAt == null ? '—' : _formatDateTime(order.createdAt!),
        order.customerDisplay,
        order.paymentMethod.label,
        '${order.itemCount}',
        _money(order.total),
      ];

      for (var c = 0; c < columns.length; c++) {
        final column = columns[c];
        final x = margin + column.offset;
        builder.text(
          values[c],
          column.right ? x + column.width - 6 : x + 6,
          y + 8,
          size: 9,
          color: _PdfColors.ink,
          maxWidth: column.width - 12,
          right: column.right,
        );
      }
      y += rowHeight;
    }

    if (orders.isEmpty) {
      builder.text(
        'No hay órdenes que coincidan con los filtros seleccionados.',
        margin,
        y + 14,
        size: 10,
        color: _PdfColors.muted,
      );
    }

    builder.addFooters(generated: generated);
    return builder.build();
  }

  /// Genera y guarda el PDF en `<Documentos>/tienditaMX/`, o en
  /// [directory] si se indica. Regresa la ruta absoluta del archivo.
  static Future<String> savePdf({
    required List<Order> orders,
    DateTime? from,
    DateTime? to,
    PaymentMethod? paymentMethod,
    bool withoutCustomer = false,
    Directory? directory,
  }) async {
    final bytes = buildPdf(
      orders: orders,
      from: from,
      to: to,
      paymentMethod: paymentMethod,
      withoutCustomer: withoutCustomer,
    );

    final folder = directory ?? _defaultDirectory();
    if (!folder.existsSync()) {
      folder.createSync(recursive: true);
    }
    final now = DateTime.now();
    final time = '${now.hour.toString().padLeft(2, '0')}'
        '${now.minute.toString().padLeft(2, '0')}'
        '${now.second.toString().padLeft(2, '0')}';
    final file = File(
      '${folder.path}${Platform.pathSeparator}'
      'ordenes_${formatDateKey(now)}_$time.pdf',
    );
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

  static Directory _defaultDirectory() {
    final home = Platform.environment['USERPROFILE'] ??
        Platform.environment['HOME'] ??
        Directory.current.path;
    return Directory(
      '$home${Platform.pathSeparator}Documents${Platform.pathSeparator}tienditaMX',
    );
  }

  static String _formatDateTime(DateTime d) {
    final date = '${d.day.toString().padLeft(2, '0')}/'
        '${d.month.toString().padLeft(2, '0')}/'
        '${d.year}';
    final time = '${d.hour.toString().padLeft(2, '0')}:'
        '${d.minute.toString().padLeft(2, '0')}';
    return '$date $time';
  }

  /// `formatMoney` de la app incluye una barra invertida antes del
  /// signo `$`; en el documento PDF se muestra solo `$1,234.50`.
  static String _money(double value) =>
      formatMoney(value).replaceAll(String.fromCharCode(92), '');
}

class _Column {
  const _Column(this.label, this.offset, this.width, {this.right = false});

  final String label;
  final double offset;
  final double width;
  final bool right;
}

abstract final class _PdfColors {
  static const pink = '0.933 0.059 0.361 rg';
  static const navy = '0.043 0.204 0.639 rg';
  static const ink = '0.067 0.102 0.200 rg';
  static const muted = '0.357 0.396 0.478 rg';
  static const rowAlt = '0.961 0.973 1.000 rg';
  static const border = '0.780 0.808 0.867 RG';
  static const footer = '0.780 0.808 0.867 RG';
  static const white = '1 1 1 rg';
}

/// Constructor mínimo de páginas PDF 1.4 (coordenadas con origen
/// arriba-izquierda, convertidas a PDF al emitir cada operador).
class _PdfBuilder {
  static const double pageWidth = 612;
  static const double pageHeight = 792;

  final List<StringBuffer> _pages = [StringBuffer()];

  double _y(double top) => pageHeight - top;

  void newPage() => _pages.add(StringBuffer());

  void text(
    String text,
    double x,
    double top, {
    double size = 10,
    bool bold = false,
    String color = _PdfColors.ink,
    double? maxWidth,
    bool right = false,
  }) {
    final label = maxWidth == null
        ? text
        : _fitText(text, maxWidth, size, bold: bold);
    final width = _approxWidth(label, size, bold: bold);
    final drawX = right ? x - width : x;
    final escaped = _toWinAnsi(label);
    _pages.last.write(
      'BT /${bold ? 'F2' : 'F1'} ${size.toStringAsFixed(1)} Tf '
      '$color '
      '1 0 0 1 ${drawX.toStringAsFixed(2)} ${_y(top + size).toStringAsFixed(2)} Tm '
      '($escaped) Tj ET\n',
    );
  }

  void rect(
    double x,
    double top,
    double width,
    double height, {
    required String color,
  }) {
    _pages.last.write(
      '$color '
      '${x.toStringAsFixed(2)} ${_y(top + height).toStringAsFixed(2)} '
      '${width.toStringAsFixed(2)} ${height.toStringAsFixed(2)} re f\n',
    );
  }

  void line(
    double x1,
    double top1,
    double x2,
    double top2, {
    String color = _PdfColors.border,
  }) {
    _pages.last.write(
      '0.5 w $color '
      '${x1.toStringAsFixed(2)} ${_y(top1).toStringAsFixed(2)} m '
      '${x2.toStringAsFixed(2)} ${_y(top2).toStringAsFixed(2)} l S\n',
    );
  }

  void addFooters({required DateTime generated}) {
    final count = _pages.length;
    for (var i = 0; i < count; i++) {
      final buffer = _pages[i];
      buffer.write(
        '0.5 w ${_PdfColors.footer} '
        '40 42 m 572 42 l S\n',
      );
      final left = _toWinAnsi('tienditaMX · ${_formatFootDate(generated)}');
      final right = _toWinAnsi('Página ${i + 1} de $count');
      buffer.write(
        'BT /F1 8.0 Tf ${_PdfColors.muted} '
        '1 0 0 1 40 28 Tm ($left) Tj ET\n'
        'BT /F1 8.0 Tf ${_PdfColors.muted} '
        '1 0 0 1 520 28 Tm ($right) Tj ET\n',
      );
    }
  }

  static String _formatFootDate(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/'
      '${d.month.toString().padLeft(2, '0')}/${d.year} '
      '${d.hour.toString().padLeft(2, '0')}:'
      '${d.minute.toString().padLeft(2, '0')}';

  /// Recorta con «…» si el texto no cabe en el ancho disponible.
  static String _fitText(String text, double maxWidth, double size,
      {required bool bold}) {
    if (_approxWidth(text, size, bold: bold) <= maxWidth) return text;
    var result = text;
    while (result.length > 1 &&
        _approxWidth('$result…', size, bold: bold) > maxWidth) {
      result = result.substring(0, result.length - 1);
    }
    return '$result…';
  }

  /// Aproximación del ancho en Helvetica (suficiente para tabular).
  static double _approxWidth(String text, double size, {required bool bold}) {
    var units = 0.0;
    for (final rune in text.runes) {
      if (rune == 0x20) {
        units += 0.28;
      } else if ('ilI|.,:;!\' '.contains(String.fromCharCode(rune))) {
        units += 0.28;
      } else if ('mwMW@'.contains(String.fromCharCode(rune))) {
        units += 0.85;
      } else {
        units += 0.54;
      }
    }
    return units * size * (bold ? 1.06 : 1.0);
  }

  /// Convierte a bytes WinAnsi (CP1252) escapando `(`, `)` y `\`
  /// para literales de cadena PDF. Cada carácter resultante ocupa un
  /// byte y se codifica Latin-1 al emitir el archivo.
  static String _toWinAnsi(String text) {
    const cp1252High = <int, int>{
      0x20AC: 0x80, 0x201A: 0x82, 0x0192: 0x83, 0x201E: 0x84,
      0x2026: 0x85, 0x2020: 0x86, 0x2021: 0x87, 0x02C6: 0x88,
      0x2030: 0x89, 0x0160: 0x8A, 0x2039: 0x8B, 0x0152: 0x8C,
      0x017D: 0x8E, 0x2018: 0x91, 0x2019: 0x92, 0x201C: 0x93,
      0x201D: 0x94, 0x2022: 0x95, 0x2013: 0x96, 0x2014: 0x97,
      0x02DC: 0x98, 0x2122: 0x99, 0x0161: 0x9A, 0x203A: 0x9B,
      0x0153: 0x9C, 0x017E: 0x9E, 0x0178: 0x9F,
    };

    final buffer = StringBuffer();
    for (final rune in text.runes) {
      int? byte;
      if (rune >= 0x20 && rune <= 0x7E) {
        byte = rune;
      } else if (rune >= 0xA0 && rune <= 0xFF) {
        byte = rune;
      } else {
        byte = cp1252High[rune];
      }
      final value = byte ?? 0x3F; // '?' para caracteres fuera de WinAnsi
      if (value == 0x28 || value == 0x29 || value == 0x5C) {
        buffer.write('\\');
      }
      buffer.writeCharCode(value);
    }
    return buffer.toString();
  }

  Uint8List build() {
    final objects = <String>[
      '<< /Type /Catalog /Pages 2 0 R >>',
      // Se completa al conocer el número de páginas.
      '',
      '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica '
          '/Encoding /WinAnsiEncoding >>',
      '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold '
          '/Encoding /WinAnsiEncoding >>',
    ];

    final pageIds = <int>[];
    final contents = <String>[];
    var nextId = 5;
    for (final page in _pages) {
      final pageId = nextId++;
      final contentId = nextId++;
      pageIds.add(pageId);
      objects.add(
        '<< /Type /Page /Parent 2 0 R '
        '/MediaBox [0 0 ${pageWidth.toStringAsFixed(0)} ${pageHeight.toStringAsFixed(0)}] '
        '/Resources << /Font << /F1 3 0 R /F2 4 0 R >> >> '
        '/Contents $contentId 0 R >>',
      );
      objects.add(''); // Se rellena con el stream de contenido.
      contents.add(page.toString());
    }
    objects[1] =
        '<< /Type /Pages /Kids [${pageIds.map((id) => '$id 0 R').join(' ')}] '
        '/Count ${pageIds.length} >>';

    final contentIndex = <int, String>{};
    var contentPos = 0;
    for (var i = 4; i < objects.length; i += 2) {
      // En i está el objeto /Page (id i+1); su /Contents es el id i+2.
      contentIndex[i + 2] = contents[contentPos++];
    }

    final out = BytesBuilder(copy: false);
    // Cabecera + comentario binario (marca el PDF como archivo binario).
    out.add(latin1.encode('%PDF-1.4\n'));
    out.add([0x25, 0xE2, 0xE3, 0xCF, 0xD3, 0x0A]);

    final offsets = <int>[];
    for (var i = 0; i < objects.length; i++) {
      offsets.add(out.length);
      final id = i + 1;
      final body = contentIndex[id];
      if (body != null) {
        final bytes = latin1.encode(body);
        out.add(
          latin1.encode('$id 0 obj\n<< /Length ${bytes.length} >>\nstream\n'),
        );
        out.add(bytes);
        out.add(latin1.encode('\nendstream\nendobj\n'));
      } else {
        out.add(latin1.encode('$id 0 obj\n${objects[i]}\nendobj\n'));
      }
    }

    final xrefOffset = out.length;
    final xref = StringBuffer()
      ..writeln('xref')
      ..writeln('0 ${objects.length + 1}')
      ..writeln('0000000000 65535 f ');
    for (final offset in offsets) {
      xref.writeln('${offset.toString().padLeft(10, '0')} 00000 n ');
    }
    xref.writeln(
      'trailer\n<< /Size ${objects.length + 1} /Root 1 0 R >>\n'
      'startxref\n$xrefOffset\n%%EOF\n',
    );
    out.add(latin1.encode(xref.toString()));
    return out.takeBytes();
  }
}
