import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:tienditamx_app/core/api/api_client.dart';
import 'package:tienditamx_app/features/orders/data/customers_api_service.dart';
import 'package:tienditamx_app/features/orders/data/orders_api_service.dart';
import 'package:tienditamx_app/features/orders/presentation/widgets/customer_selector.dart';
import 'package:tienditamx_app/features/pos/data/catalog_api_service.dart';
import 'package:tienditamx_app/features/pos/presentation/pos_screen.dart';

const _products = [
  {
    'id': 10,
    'name': 'Coca-Cola 600ml',
    'price': 18.5,
    'category_id': 1,
    'stock': 24,
  },
];

class _FakeApi {
  final List<Map<String, Object>> orders = [];
  final List<Map<String, Object>> createdCustomers = [];
  String? existingPhone = '5512345678';

  Future<({int statusCode, String body})> call(
    String method,
    Uri url,
    Map<String, String> headers,
    String? body,
  ) async {
    if (url.path.endsWith('/categories')) {
      return (
        statusCode: 200,
        body: jsonEncode([
          {'id': 1, 'name': 'Bebidas'},
        ]),
      );
    }
    if (url.path.endsWith('/products')) {
      return (statusCode: 200, body: jsonEncode(_products));
    }
    if (url.path.endsWith('/customers/search')) {
      final phone = url.queryParameters['phone'];
      if (phone == existingPhone) {
        return (
          statusCode: 200,
          body: jsonEncode({
            'id': 7,
            'name': 'María López',
            'phone': phone,
          }),
        );
      }
      return (statusCode: 404, body: jsonEncode({'detail': 'No encontrado'}));
    }
    if (url.path.endsWith('/benefits')) {
      return (
        statusCode: 200,
        body: jsonEncode({'balance': 25.5}),
      );
    }
    if (url.path.endsWith('/customers') && method == 'POST') {
      final sent = jsonDecode(body!) as Map<String, dynamic>;
      createdCustomers.add(sent);
      existingPhone = sent['phone'] as String;
      return (
        statusCode: 201,
        body: jsonEncode({'id': 8, ...sent}),
      );
    }
    if (url.path.endsWith('/orders') && method == 'POST') {
      final sent = jsonDecode(body!) as Map<String, dynamic>;
      orders.add(sent);
      return (
        statusCode: 201,
        body: jsonEncode({'id': 55, ...sent, 'total': 21.46}),
      );
    }
    return (statusCode: 404, body: '{}');
  }
}

Future<void> _pump(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 250));
  await tester.pump();
}

Widget _buildApp(_FakeApi api) {
  final client = ApiClient(
    baseUrl: 'http://127.0.0.1:8000/api',
    transport: api.call,
  );
  return MaterialApp(
    home: PosScreen(
      catalogService: CatalogApiService(client: client),
      ordersService: OrdersApiService(client: client),
      customersService: CustomersApiService(client: client),
    ),
  );
}

void main() {
  group('Registro de órdenes desde el punto de venta', () {
    testWidgets('busca cliente por teléfono, muestra su info y vincula la orden',
        (tester) async {
      tester.view.physicalSize = const Size(1600, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final api = _FakeApi();
      await tester.pumpWidget(_buildApp(api));
      await _pump(tester);

      await tester.tap(find.text('Coca-Cola 600ml'));
      await _pump(tester);
      await tester.tap(find.text('Cobrar'));
      await _pump(tester);

      expect(find.text('Registrar orden'), findsOneWidget);
      expect(find.byType(CustomerSelector), findsOneWidget);

      final phoneField = find.descendant(
        of: find.byType(CustomerSelector),
        matching: find.byType(TextField),
      );
      await tester.enterText(phoneField, '55 1234 5678');
      await tester.tap(find.text('Buscar'));
      await _pump(tester);
      await _pump(tester);

      expect(find.text('María López'), findsOneWidget);
      expect(find.textContaining('5512345678'), findsOneWidget);
      expect(find.textContaining('Beneficios:'), findsOneWidget);

      await tester.tap(find.textContaining('Confirmar venta'));
      await _pump(tester);

      expect(api.orders.length, 1);
      expect(api.orders.single['customer_phone'], '5512345678');
      expect(api.orders.single['customer_name'], 'María López');
      expect(api.orders.single['payment_method'], 'efectivo');
      expect(api.orders.single['products'], [
        {'product_id': 10, 'quantity': 1},
      ]);
      expect(find.text('¡Orden registrada!'), findsOneWidget);

      await tester.tap(find.text('Listo, siguiente venta'));
      await _pump(tester);
      expect(find.text('Tu canasta está vacía'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('omite el teléfono y registra la orden sin cliente',
        (tester) async {
      tester.view.physicalSize = const Size(1600, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final api = _FakeApi();
      await tester.pumpWidget(_buildApp(api));
      await _pump(tester);

      await tester.tap(find.text('Coca-Cola 600ml'));
      await _pump(tester);
      await tester.tap(find.text('Cobrar'));
      await _pump(tester);

      await tester.tap(find.text('Omitir teléfono / Sin cliente'));
      await _pump(tester);

      // Cambiar método de pago a transferencia.
      await tester.tap(find.text('Transferencia'));
      await _pump(tester);

      await tester.tap(find.textContaining('Confirmar venta'));
      await _pump(tester);

      expect(api.orders.length, 1);
      expect(api.orders.single.containsKey('customer_phone'), isFalse);
      expect(api.orders.single.containsKey('customer_name'), isFalse);
      expect(api.orders.single['payment_method'], 'transferencia');
      expect(find.text('¡Orden registrada!'), findsOneWidget);
      expect(find.text('Sin cliente'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('registra un cliente nuevo si el teléfono no existe',
        (tester) async {
      tester.view.physicalSize = const Size(1600, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final api = _FakeApi();
      await tester.pumpWidget(_buildApp(api));
      await _pump(tester);

      await tester.tap(find.text('Coca-Cola 600ml'));
      await _pump(tester);
      await tester.tap(find.text('Cobrar'));
      await _pump(tester);

      final phoneField = find.descendant(
        of: find.byType(CustomerSelector),
        matching: find.byType(TextField),
      );
      await tester.enterText(phoneField, '55 9999 8888');
      await tester.tap(find.text('Buscar'));
      await _pump(tester);

      expect(find.text('Registrar nuevo cliente'), findsOneWidget);
      final nameField = find.descendant(
        of: find.byType(CustomerSelector),
        matching: find.byType(TextField),
      ).last;
      await tester.enterText(nameField, 'Ana Torres');
      await tester.tap(find.text('Registrar y vincular'));
      await _pump(tester);
      await _pump(tester);

      expect(api.createdCustomers.length, 1);
      expect(api.createdCustomers.single, {
        'name': 'Ana Torres',
        'phone': '5599998888',
      });
      expect(find.text('Ana Torres'), findsOneWidget);

      await tester.tap(find.textContaining('Confirmar venta'));
      await _pump(tester);

      expect(api.orders.single['customer_phone'], '5599998888');
      expect(api.orders.single['customer_name'], 'Ana Torres');
      expect(find.text('¡Orden registrada!'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
    });
  });
}
