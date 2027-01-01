import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:tienditamx_app/core/api/api_client.dart';
import 'package:tienditamx_app/features/orders/data/orders_api_service.dart';
import 'package:tienditamx_app/features/orders/domain/order_models.dart';
import 'package:tienditamx_app/features/orders/presentation/orders_screen.dart';

Future<void> _pump(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 250));
  await tester.pump();
}

class _OrdersFake {
  final List<Uri> calls = [];
  bool deleted = false;

  Map<String, dynamic> get _order => {
        'id': 5,
        'created_at': '2027-01-01T14:30:00',
        'payment_method': 'tarjeta',
        'total': 232,
        'subtotal': 200,
        'tax': 32,
        'customer': {'id': 7, 'name': 'María López', 'phone': '5512345678'},
        'order_items': [
          {
            'product_id': 1,
            'name': 'Coca-Cola 600ml',
            'quantity': 2,
            'unit_price': 100,
            'line_total': 200,
          },
        ],
      };

  Future<({int statusCode, String body})> call(
    String method,
    Uri url,
    Map<String, String> headers,
    String? body,
  ) async {
    calls.add(url);
    if (method == 'DELETE' && url.path.endsWith('/orders/5')) {
      deleted = true;
      return (statusCode: 204, body: '');
    }
    if (url.path.endsWith('/orders/5')) {
      return (statusCode: 200, body: jsonEncode(_order));
    }
    if (url.path.endsWith('/orders')) {
      return (statusCode: 200, body: jsonEncode([_order]));
    }
    return (statusCode: 404, body: '{}');
  }
}

void main() {
  group('OrdersScreen (administrador)', () {
    testWidgets('lista órdenes, filtra por fecha y exporta a PDF',
        (tester) async {
      tester.view.physicalSize = const Size(1600, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final fake = _OrdersFake();
      final service = OrdersApiService(
        client: ApiClient(
          baseUrl: 'http://127.0.0.1:8000/api',
          transport: fake.call,
        ),
      );
      final tempDir = await Directory.systemTemp.createTemp('tienditamx_pdf_');
      addTearDown(() => tempDir.delete(recursive: true));

      await tester.pumpWidget(
        MaterialApp(
          home: OrdersScreen(
            ordersService: service,
            pdfDirectory: tempDir,
          ),
        ),
      );
      await _pump(tester);

      expect(find.text('Órdenes y reportes'), findsOneWidget);
      expect(find.text('#5'), findsOneWidget);
      expect(find.text('María López · 5512345678'), findsOneWidget);
      expect(find.text('Tarjeta'), findsOneWidget);

      // Preset "Hoy" envía from y to en la consulta.
      await tester.tap(find.text('Hoy'));
      await _pump(tester);
      final today = OrderQuery.formatDateKey(DateTime.now());
      expect(fake.calls.last.queryParameters['from'], today);
      expect(fake.calls.last.queryParameters['to'], today);

      // Exportar PDF: se genera el archivo en disco.
      await tester.tap(find.text('Exportar PDF'));
      await _pump(tester);
      expect(find.text('PDF exportado'), findsOneWidget);

      final pdfs = tempDir
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.pdf'))
          .toList();
      expect(pdfs.length, 1);
      expect(await pdfs.single.readAsString(), startsWith('%PDF-1.4'));

      await tester.tap(find.text('Cerrar').last);
      await _pump(tester);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('muestra detalle de la orden y permite eliminarla',
        (tester) async {
      tester.view.physicalSize = const Size(1600, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final fake = _OrdersFake();
      final service = OrdersApiService(
        client: ApiClient(
          baseUrl: 'http://127.0.0.1:8000/api',
          transport: fake.call,
        ),
      );

      await tester.pumpWidget(
        MaterialApp(home: OrdersScreen(ordersService: service)),
      );
      await _pump(tester);

      await tester.tap(find.byIcon(Icons.visibility_outlined));
      await _pump(tester);

      expect(find.text('Detalle de la orden'), findsOneWidget);
      expect(find.text('Coca-Cola 600ml'), findsOneWidget);
      expect(find.text('Cashback generado'), findsNothing);

      await tester.tap(find.text('Eliminar orden'));
      await _pump(tester);
      expect(find.text('¿Eliminar esta orden?'), findsOneWidget);
      await tester.tap(find.text('Eliminar').last);
      await _pump(tester);

      expect(fake.deleted, isTrue);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });
}
