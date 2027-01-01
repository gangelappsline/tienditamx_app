import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:tienditamx_app/features/orders/data/orders_pdf_exporter.dart';
import 'package:tienditamx_app/features/orders/domain/order_models.dart';

List<Order> _sampleOrders() => [
      Order(
        id: '101',
        createdAt: DateTime(2027, 1, 1, 15, 30),
        paymentMethod: PaymentMethod.efectivo,
        total: 232,
        customer: const Customer(
          id: '7',
          name: 'María López',
          phone: '5512345678',
        ),
        items: const [
          OrderItem(productId: '1', name: 'Coca-Cola', quantity: 2),
        ],
      ),
      Order(
        id: '102',
        createdAt: DateTime(2027, 1, 2, 10, 15),
        paymentMethod: PaymentMethod.tarjeta,
        total: 90,
      ),
    ];

void main() {
  group('OrdersPdfExporter', () {
    test('genera un PDF 1.4 válido con tabla de referencias cruzadas', () {
      final bytes = OrdersPdfExporter.buildPdf(
        orders: _sampleOrders(),
        from: DateTime(2027, 1, 1),
        to: DateTime(2027, 1, 31),
        paymentMethod: PaymentMethod.efectivo,
        generatedAt: DateTime(2027, 1, 1, 16),
      );
      final text = latin1.decode(bytes);

      expect(text.startsWith('%PDF-1.4\n'), isTrue);
      expect(text, contains('/WinAnsiEncoding'));
      expect(text, contains('/Type /Catalog'));
      expect(text, contains('/Type /Pages'));
      expect(text, contains('/Count 1'));
      expect(text, contains('Reporte de órdenes'));
      expect(text, contains('#101'));
      expect(text, contains('María L')); // acento codificado en WinAnsi
      expect(text, contains('\$232.00'));
      expect(text, contains('%%EOF'));

      // La tabla xref y las posiciones de los objetos deben coincidir
      // exactamente con los bytes del archivo.
      final startxref = int.parse(
        RegExp(r'startxref\n(\d+)\n%%EOF').firstMatch(text)!.group(1)!,
      );
      expect(
        String.fromCharCodes(bytes.sublist(startxref, startxref + 4)),
        'xref',
      );

      final xrefSection = text.substring(startxref);
      final entries = RegExp(r'^(\d{10}) 00000 n $', multiLine: true)
          .allMatches(xrefSection)
          .toList();
      expect(entries.length, greaterThanOrEqualTo(5));
      for (var i = 0; i < entries.length; i++) {
        final offset = int.parse(entries[i].group(1)!);
        final header = String.fromCharCodes(
          bytes.sublist(offset, offset + '${i + 1} 0 obj'.length),
        );
        expect(header, '${i + 1} 0 obj');
      }
    });

    test('genera todas las páginas necesarias cuando hay muchas órdenes', () {
      final orders = List<Order>.generate(
        40,
        (i) => Order(
          id: '${i + 1}',
          createdAt: DateTime(2027, 1, 1),
          paymentMethod: PaymentMethod.efectivo,
          total: 10 + i,
        ),
      );

      final bytes = OrdersPdfExporter.buildPdf(orders: orders);
      final text = latin1.decode(bytes);
      expect(text, contains('/Count 2'));
      expect(text, contains('Página 1 de 2'));
      expect(text, contains('Página 2 de 2'));
    });

    test('soporta un listado vacío', () {
      final Uint8List bytes = OrdersPdfExporter.buildPdf(orders: const []);
      expect(latin1.decode(bytes), contains('No hay órdenes'));
    });
  });
}
