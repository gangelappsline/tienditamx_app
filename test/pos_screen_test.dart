import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:tienditamx_app/core/api/api_client.dart';
import 'package:tienditamx_app/features/pos/data/catalog_api_service.dart';
import 'package:tienditamx_app/features/pos/presentation/pos_screen.dart';
import 'package:tienditamx_app/features/pos/presentation/widgets/cart_panel.dart';

const List<Map<String, Object>> _allProducts = [
  {
    'id': 10,
    'name': 'Coca-Cola 600ml',
    'price': 18.5,
    'category_id': 1,
    'stock': 24,
  },
  {
    'id': 11,
    'name': 'Papas Sabritas',
    'price': 22,
    'category_id': 2,
    'stock': 10,
  },
  {
    'id': 12,
    'name': 'Agua Ciel 1L',
    'price': 12,
    'category_id': 1,
    'stock': 0,
  },
];

Future<({int statusCode, String body})> _fakeTransport(
  String method,
  Uri url,
  Map<String, String> headers,
  String? body,
) async {
  final query = url.queryParameters;

  if (url.path.endsWith('/categories')) {
    return (
      statusCode: 200,
      body: jsonEncode([
        {'id': 1, 'name': 'Bebidas'},
        {'id': 2, 'name': 'Snacks'},
      ]),
    );
  }

  if (url.path.endsWith('/products')) {
    var products = _allProducts;

    if (query.containsKey('query')) {
      final term = query['query']!.toLowerCase();
      products = products
          .where((p) => (p['name'] as String).toLowerCase().contains(term))
          .toList();
    } else if (query.containsKey('category')) {
      final category = query['category'];
      products = products
          .where((p) => p['category_id'].toString() == category)
          .toList();
    }

    return (statusCode: 200, body: jsonEncode(products));
  }

  return (statusCode: 404, body: '{}');
}

void main() {
  group('PosScreen', () {
    testWidgets(
        'carga categorías y productos, filtra, busca con debounce '
        'y agrega a la canasta', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1600, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final service = CatalogApiService(
        client: ApiClient(
          baseUrl: 'http://127.0.0.1:8000/api',
          transport: _fakeTransport,
        ),
      );

      await tester.pumpWidget(
        MaterialApp(home: PosScreen(catalogService: service)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Categorías desde /categories y productos desde /products.
      expect(find.text('Todos'), findsOneWidget);
      expect(find.text('Coca-Cola 600ml'), findsOneWidget);
      expect(find.text('Papas Sabritas'), findsOneWidget);

      // Filtro por categoría: GET /products?category=2
      await tester.tap(find.text('Snacks').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Papas Sabritas'), findsOneWidget);
      expect(find.text('Coca-Cola 600ml'), findsNothing);

      // Volver a Todos.
      await tester.tap(find.text('Todos'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Coca-Cola 600ml'), findsOneWidget);

      // Búsqueda con debounce de 2 segundos: antes de que venza
      // el tiempo, todavía se ven todos los productos.
      await tester.enterText(find.byType(TextField), 'coca');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1900));
      expect(find.text('Papas Sabritas'), findsOneWidget);

      // Al cumplirse los 2 s sin teclear: GET /products?query=coca
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump();
      expect(find.textContaining('Resultados para "coca"'), findsOneWidget);
      expect(find.text('Coca-Cola 600ml'), findsOneWidget);
      expect(find.text('Papas Sabritas'), findsNothing);

      // Limpiar la búsqueda volviendo a Todos.
      await tester.tap(find.text('Todos'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Papas Sabritas'), findsOneWidget);

      // Agregar al carrito tocando la tarjeta del producto.
      await tester.tap(find.text('Coca-Cola 600ml'));
      await tester.pump();

      expect(find.text('Tu canasta está vacía'), findsNothing);
      // Aparece en el grid y en la canasta.
      expect(find.text('Coca-Cola 600ml'), findsNWidgets(2));
      // 18.50 + IVA 16% = 21.46
      expect(find.text('\$21.46'), findsOneWidget);

      // Incrementar cantidad desde la canasta: ×2 = 42.92
      await tester.tap(
        find.descendant(
          of: find.byType(CartPanel),
          matching: find.byIcon(Icons.add),
        ),
      );
      await tester.pump();
      expect(find.text('\$42.92'), findsOneWidget);

      // Desmonta para cancelar cualquier temporizador pendiente.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  });
}
