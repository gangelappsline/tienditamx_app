import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:tienditamx_app/core/api/api_client.dart';
import 'package:tienditamx_app/features/pos/domain/catalog_models.dart';
import 'package:tienditamx_app/features/pos/domain/measure.dart';
import 'package:tienditamx_app/features/products/data/product_image_picker.dart';
import 'package:tienditamx_app/features/products/data/products_api_service.dart';
import 'package:tienditamx_app/features/products/data/webp_image_converter.dart';
import 'package:tienditamx_app/features/products/presentation/product_form_screen.dart';

/// PNG 1×1 válido para elegir como foto en las pruebas.
final Uint8List _png1x1 = Uint8List.fromList(
  base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8Xw8AAwMCAO+ip1sAAAAASUVORK5CYII=',
  ),
);

/// Conversor real pero síncrono: en pruebas no se puede esperar a
/// que termine un isolate de `compute` dentro de la zona fake-async
/// del tester, así que se salta directo a `convert`.
class _SyncConverter extends WebpImageConverter {
  const _SyncConverter();

  @override
  Future<ConvertedProductImage> convertAsync(
    Uint8List bytes, {
    String sourceName = '',
  }) async {
    return convert(bytes, sourceName: sourceName);
  }
}

class _FakeBackend {
  final List<({String method, Uri url, String? body})> jsonCalls = [];
  bool failPhoto = false;

  /// Llamadas a `POST /products/{id}/photo` (la foto en base64).
  List<({String method, Uri url, String? body})> get photoCalls =>
      jsonCalls.where((call) => call.url.path.endsWith('/photo')).toList();

  Future<({int statusCode, String body})> json(
    String method,
    Uri url,
    Map<String, String> headers,
    String? body,
  ) async {
    jsonCalls.add((method: method, url: url, body: body));
    if (method == 'POST' && url.path.endsWith('/photo')) {
      if (failPhoto) {
        return (
          statusCode: 500,
          body: jsonEncode({'detail': 'Disco lleno en el servidor'}),
        );
      }
      return (
        statusCode: 200,
        body: jsonEncode({'id': 42, 'image_url': '/uploads/foto.webp'}),
      );
    }
    if (method == 'POST') {
      return (
        statusCode: 201,
        body: jsonEncode({
          'id': 42,
          'name': 'Coca-Cola 600 ml',
          'price': 15.5,
        }),
      );
    }
    return (
      statusCode: 200,
      body: jsonEncode({
        'id': 7,
        'name': 'Queso panela',
        'price': 200,
        'is_by_piece': 0,
        'unit': 'kg',
      }),
    );
  }
}

/// Anfitrión mínimo: un botón abre el formulario y el resultado se
/// pinta como texto para poder afirmar sobre él.
class _FormHost extends StatefulWidget {
  const _FormHost({
    required this.backend,
    this.existingProduct,
    this.picker,
  });

  final _FakeBackend backend;
  final PosProduct? existingProduct;
  final ProductImagePicker? picker;

  @override
  State<_FormHost> createState() => _FormHostState();
}

class _FormHostState extends State<_FormHost> {
  String _result = 'sin-resultado';

  ProductsApiService get _service => ProductsApiService(
    client: ApiClient(
      baseUrl: 'http://127.0.0.1:8000/api',
      tokenProvider: () => 'token-de-prueba',
      transport: widget.backend.json,
    ),
  );

  Future<void> _open() async {
    final result = await Navigator.of(context).push<ProductFormResult>(
      MaterialPageRoute<ProductFormResult>(
        builder: (_) => ProductFormScreen(
          categories: const [
            ProductCategory(id: '1', name: 'Bebidas'),
            ProductCategory(id: '2', name: 'Quesos'),
          ],
          existingProduct: widget.existingProduct,
          productsService: _service,
          imagePicker: widget.picker,
          imageConverter: const _SyncConverter(),
        ),
      ),
    );
    if (result != null && mounted) {
      setState(() {
        _result =
            'resultado:${result.product.id}:'
            '${result.isNew ? 'nuevo' : 'editado'}:'
            '${result.photoError ?? '-'}';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_result),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: _open,
                child: const Text('Abrir formulario'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> _pumpUntil(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 80; i++) {
    await tester.pump(const Duration(milliseconds: 50));
    if (finder.evaluate().isNotEmpty) return;
  }
}

void main() {
  group('ProductFormScreen', () {
    testWidgets('alta: valida, convierte a WebP y sube la foto al crear',
        (tester) async {
      final backend = _FakeBackend();
      tester.view.physicalSize = const Size(1600, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        _FormHost(
          backend: backend,
          picker: () async =>
              PickedProductImage(name: 'foto.png', bytes: _png1x1),
        ),
      );
      await tester.tap(find.text('Abrir formulario'));
      await _pumpUntil(tester, find.text('Nuevo producto'));
      expect(find.text('Nuevo producto'), findsOneWidget);

      // Sin datos: validaciones visibles y ninguna llamada a la API.
      await tester.tap(find.text('Guardar producto'));
      await _pumpUntil(
        tester,
        find.text('Escribe el nombre del producto.'),
      );
      expect(find.text('Escribe el precio.'), findsOneWidget);
      expect(backend.jsonCalls, isEmpty);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Nombre del producto'),
        'Coca-Cola 600 ml',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Precio por pieza'),
        '15.50',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Stock'),
        '24',
      );

      // Al elegir la foto se convierte a WebP en el momento...
      await tester.tap(find.text('Elegir foto'));
      await _pumpUntil(tester, find.textContaining('Foto lista en WebP'));
      expect(find.textContaining('foto.webp'), findsNothing);
      // ...pero todavía no se sube: falta el id del producto.
      expect(backend.photoCalls, isEmpty);

      await tester.tap(find.text('Guardar producto'));
      await _pumpUntil(tester, find.textContaining('resultado:42:nuevo:-'));

      // Dos llamadas JSON: el alta y la subida de la foto.
      expect(backend.jsonCalls, hasLength(2));
      final createCall = backend.jsonCalls.first;
      expect(createCall.method, 'POST');
      expect(createCall.url.path, '/api/products');
      final sent = jsonDecode(createCall.body!);
      expect(sent['name'], 'Coca-Cola 600 ml');
      expect(sent['price'], 15.5);
      expect(sent['stock'], 24);
      expect(sent['is_by_piece'], 1);

      // La foto subió a /products/42/photo en base64, como único
      // parámetro photo, y decodificada vuelve a ser un WebP.
      expect(backend.photoCalls, hasLength(1));
      final upload = backend.photoCalls.single;
      expect(upload.method, 'POST');
      expect(upload.url.path, '/api/products/42/photo');
      final photoBody = jsonDecode(upload.body!) as Map<String, dynamic>;
      expect(photoBody.keys, ['photo']);
      final decodedPhoto = base64Decode(photoBody['photo'] as String);
      expect(WebpImageConverter.isWebp(decodedPhoto), isTrue);

      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('edición a granel: precarga y guarda con PUT', (
      tester,
    ) async {
      final backend = _FakeBackend();
      tester.view.physicalSize = const Size(1600, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        _FormHost(
          backend: backend,
          existingProduct: const PosProduct(
            id: '7',
            name: 'Queso panela',
            price: 180,
            categoryId: '2',
            stock: 5,
            barcode: '7501234',
            isByPiece: false,
            measureFamily: MeasureFamily.weight,
            measureUnit: MeasureUnit.kilogram,
          ),
        ),
      );
      await tester.tap(find.text('Abrir formulario'));
      await _pumpUntil(tester, find.text('Modificar producto'));

      final nameField = tester.widget<TextFormField>(
        find.widgetWithText(TextFormField, 'Nombre del producto'),
      );
      expect(nameField.controller?.text, 'Queso panela');
      expect(find.text('A granel'), findsOneWidget);
      expect(find.text('Peso'), findsOneWidget);
      expect(find.text('Precio por kilogramos'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Precio por kilogramos'),
        '200',
      );
      await tester.tap(find.text('Guardar cambios'));
      await _pumpUntil(tester, find.textContaining('resultado:7:editado:-'));

      expect(backend.jsonCalls.single.method, 'PUT');
      expect(backend.jsonCalls.single.url.path, '/api/products/7');
      final sent = jsonDecode(backend.jsonCalls.single.body!);
      expect(sent['price'], 200.0);
      expect(sent['category_id'], 2);
      expect(sent['barcode'], '7501234');
      expect(sent['is_by_piece'], 0);
      expect(sent['unit'], 'kg');
      // Sin foto nueva no hay subida.
      expect(backend.photoCalls, isEmpty);

      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('si la foto falla, el producto igual queda guardado', (
      tester,
    ) async {
      final backend = _FakeBackend()..failPhoto = true;
      tester.view.physicalSize = const Size(1600, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        _FormHost(
          backend: backend,
          picker: () async =>
              PickedProductImage(name: 'foto.png', bytes: _png1x1),
        ),
      );
      await tester.tap(find.text('Abrir formulario'));
      await _pumpUntil(tester, find.text('Nuevo producto'));

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Nombre del producto'),
        'Coca-Cola 600 ml',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Precio por pieza'),
        '15.50',
      );
      await tester.tap(find.text('Elegir foto'));
      await _pumpUntil(tester, find.textContaining('Foto lista en WebP'));

      await tester.tap(find.text('Guardar producto'));
      await _pumpUntil(
        tester,
        find.textContaining('Disco lleno en el servidor'),
      );

      // El alta se hizo y el resultado trae el error de la foto
      // para que la lista avise sin perder el producto.
      expect(backend.jsonCalls.first.method, 'POST');
      expect(backend.jsonCalls.first.url.path, '/api/products');
      expect(backend.photoCalls, hasLength(1));
      expect(find.textContaining('resultado:42:nuevo:'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
    });
  });
}
