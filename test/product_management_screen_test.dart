import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:tienditamx_app/core/api/api_client.dart';
import 'package:tienditamx_app/features/auth/domain/auth_service.dart';
import 'package:tienditamx_app/features/pos/data/catalog_api_service.dart';
import 'package:tienditamx_app/features/pos/presentation/pos_home_screen.dart';
import 'package:tienditamx_app/features/products/data/products_api_service.dart';
import 'package:tienditamx_app/features/products/presentation/product_management_screen.dart';

class _FakeBackend {
  final List<Uri> calls = [];

  Future<({int statusCode, String body})> json(
    String method,
    Uri url,
    Map<String, String> headers,
    String? body,
  ) async {
    calls.add(url);
    if (url.path.endsWith('/categories')) {
      return (
        statusCode: 200,
        body: jsonEncode([
          {'id': 1, 'name': 'Bebidas'},
          {'id': 2, 'name': 'Abarrotes'},
        ]),
      );
    }
    if (url.path.endsWith('/products')) {
      return (
        statusCode: 200,
        body: jsonEncode([
          {
            'id': 1,
            'name': 'Coca-Cola 600ml',
            'price': 15,
            'category_id': 1,
            'stock': 24,
            'presentation': '600 ml',
            'barcode': '7501234',
            'photo': '/storage/products/1/coca.webp',
          },
          {
            'id': 2,
            'name': 'Queso panela',
            'price': 180,
            'category_id': 2,
            'is_by_piece': 0,
            'unit': 'kg',
          },
        ]),
      );
    }
    if (url.path.endsWith('/products/1')) {
      return (
        statusCode: 200,
        body: jsonEncode({'id': 1, 'name': 'Coca-Cola 600ml', 'price': 15}),
      );
    }
    return (statusCode: 404, body: '{}');
  }

}

({
  CatalogApiService catalog,
  ProductsApiService products,
}) _services(_FakeBackend backend) {
  final client = ApiClient(
    baseUrl: 'http://127.0.0.1:8000/api',
    tokenProvider: () => 'token-de-prueba',
    transport: backend.json,
  );
  return (
    catalog: CatalogApiService(client: client),
    products: ProductsApiService(client: client),
  );
}

Future<void> _pumpUntil(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 80; i++) {
    await tester.pump(const Duration(milliseconds: 50));
    if (finder.evaluate().isNotEmpty) return;
  }
}

void _largeView(WidgetTester tester) {
  tester.view.physicalSize = const Size(1600, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  group('ProductManagementScreen', () {
    testWidgets('lista productos con categoría, stock y precio', (
      tester,
    ) async {
      _largeView(tester);
      final backend = _FakeBackend();
      final services = _services(backend);

      await tester.pumpWidget(
        MaterialApp(
          home: ProductManagementScreen(
            catalogService: services.catalog,
            productsService: services.products,
          ),
        ),
      );
      await _pumpUntil(tester, find.text('Coca-Cola 600ml'));

      expect(find.text('Productos'), findsWidgets);
      expect(find.text('Catálogo del negocio'), findsOneWidget);
      expect(find.text('Nuevo producto'), findsOneWidget);
      expect(find.text('Bebidas'), findsOneWidget);
      // Grid: la tarjeta muestra el stock como distintivo y la foto
      // tomada del campo `photo` de la API.
      expect(find.text('Stock: 24'), findsOneWidget);
      expect(find.textContaining('Código: 7501234'), findsOneWidget);
      expect(find.textContaining('600 ml'), findsOneWidget);
      expect(find.byType(Image), findsOneWidget);
      expect(find.text(r'$15.00'), findsOneWidget);
      // Producto a granel: precio por kg y etiqueta de peso.
      expect(find.text('Por peso'), findsOneWidget);
      expect(find.text(r'$180.00 / kg'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('tocar un producto abre el formulario de modificación', (
      tester,
    ) async {
      _largeView(tester);
      final backend = _FakeBackend();
      final services = _services(backend);

      await tester.pumpWidget(
        MaterialApp(
          home: ProductManagementScreen(
            catalogService: services.catalog,
            productsService: services.products,
          ),
        ),
      );
      await _pumpUntil(tester, find.text('Coca-Cola 600ml'));

      await tester.tap(find.text('Coca-Cola 600ml'));
      await _pumpUntil(tester, find.text('Modificar producto'));
      expect(find.text('Modificar producto'), findsOneWidget);

      final nameField = tester.widget<TextFormField>(
        find.widgetWithText(TextFormField, 'Nombre del producto'),
      );
      expect(nameField.controller?.text, 'Coca-Cola 600ml');

      // Cancelar sin cambios regresa al listado.
      await tester.tap(find.text('Cancelar'));
      await _pumpUntil(tester, find.text('Catálogo del negocio'));
      expect(find.text('Catálogo del negocio'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  group('PosHomeScreen (acceso de administrador)', () {
    testWidgets('el administrador ve Productos y puede entrar', (
      tester,
    ) async {
      _largeView(tester);
      final backend = _FakeBackend();
      final services = _services(backend);

      await tester.pumpWidget(
        MaterialApp(
          home: PosHomeScreen(
            user: const AuthUser(
              name: 'Administración',
              email: 'admin@tienditamx.mx',
              role: 'Administrador',
            ),
            catalogService: services.catalog,
            productsService: services.products,
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Productos'), findsOneWidget);
      await tester.tap(find.text('Productos'));
      await _pumpUntil(tester, find.text('Catálogo del negocio'));
      expect(find.text('Catálogo del negocio'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('el cajero no ve el módulo de Productos', (tester) async {
      _largeView(tester);
      final backend = _FakeBackend();
      final services = _services(backend);

      await tester.pumpWidget(
        MaterialApp(
          home: PosHomeScreen(
            user: const AuthUser(
              name: 'Caja Principal',
              email: 'caja@tienditamx.mx',
              role: 'Cajero',
            ),
            catalogService: services.catalog,
            productsService: services.products,
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Productos'), findsNothing);
      expect(find.text('Punto de venta'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  group('AuthUser.isAdmin', () {
    test('reconoce las variantes de administrador', () {
      AuthUser withRole(String role) => AuthUser(
        name: 'X',
        email: 'x@tiendita.mx',
        role: role,
      );

      expect(withRole('Administrador').isAdmin, isTrue);
      expect(withRole('admin').isAdmin, isTrue);
      expect(withRole(' ADMIN ').isAdmin, isTrue);
      expect(withRole('Cajero').isAdmin, isFalse);
      expect(withRole('').isAdmin, isFalse);
    });
  });
}
