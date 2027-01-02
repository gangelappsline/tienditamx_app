import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:tienditamx_app/core/api/api_client.dart';
import 'package:tienditamx_app/features/products/data/products_api_service.dart';
import 'package:tienditamx_app/features/products/data/webp_image_converter.dart';
import 'package:tienditamx_app/features/products/domain/product_input.dart';

typedef _JsonCall = ({
  String method,
  Uri url,
  Map<String, String> headers,
  String? body,
});

class _FakeBackend {
  final List<_JsonCall> jsonCalls = [];

  int createStatus = 201;
  String createBody = '';
  int updateStatus = 200;
  bool failFirstUpdateWith405 = false;
  int photoStatus = 200;
  String photoBody = '';

  Future<({int statusCode, String body})> json(
    String method,
    Uri url,
    Map<String, String> headers,
    String? body,
  ) async {
    jsonCalls.add(
      (method: method, url: url, headers: headers, body: body),
    );

    if (method == 'POST' && url.path.endsWith('/products')) {
      return (statusCode: createStatus, body: createBody);
    }
    if (method == 'POST' && url.path.endsWith('/photo')) {
      return (statusCode: photoStatus, body: photoBody);
    }
    if (url.path.contains('/products/')) {
      if (failFirstUpdateWith405 && jsonCalls.length == 1) {
        return (statusCode: 405, body: '{"detail":"Método no permitido"}');
      }
      return (statusCode: updateStatus, body: _productJson(url));
    }
    return (statusCode: 404, body: '{}');
  }

  String _productJson(Uri url) {
    final id = url.pathSegments.last;
    return jsonEncode({
      'id': int.tryParse(id) ?? id,
      'name': 'Coca-Cola 600 ml',
      'price': 16,
      'category_id': 3,
      'stock': 24,
      'image_url': '/uploads/coca.webp',
    });
  }
}

ProductsApiService _service(_FakeBackend backend) {
  return ProductsApiService(
    client: ApiClient(
      baseUrl: 'http://127.0.0.1:8000/api',
      tokenProvider: () => 'token-de-prueba',
      transport: backend.json,
    ),
  );
}

const _input = ProductInput(
  name: 'Coca-Cola 600 ml',
  price: 16,
  categoryId: '3',
  stock: 24,
);

void main() {
  group('ProductsApiService', () {
    test('createProduct hace POST /products con el JSON y el Bearer', () async {
      final backend = _FakeBackend()
        ..createBody = jsonEncode({
          'product': {'id': 42, 'name': 'Coca-Cola 600 ml', 'price': 16},
        });
      final service = _service(backend);

      final product = await service.createProduct(_input);

      expect(product.id, '42');
      expect(product.name, 'Coca-Cola 600 ml');
      final call = backend.jsonCalls.single;
      expect(call.method, 'POST');
      expect(call.url.path, '/api/products');
      expect(call.headers['Authorization'], 'Bearer token-de-prueba');
      expect(jsonDecode(call.body!), {
        'name': 'Coca-Cola 600 ml',
        'price': 16.0,
        'category_id': 3,
        'stock': 24,
        'is_by_piece': 1,
      });
    });

    test('createProduct sin id en la respuesta lanza ApiException', () async {
      final backend = _FakeBackend()
        ..createBody = jsonEncode({'mensaje': 'ok'});
      final service = _service(backend);

      await expectLater(
        service.createProduct(_input),
        throwsA(
          isA<ApiException>().having(
            (e) => e.message,
            'message',
            contains('no devolvió su id'),
          ),
        ),
      );
    });

    test('createProduct traduce el 403 de la API', () async {
      final backend = _FakeBackend()
        ..createStatus = 403
        ..createBody = jsonEncode({'detail': 'Solo administradores'});
      final service = _service(backend);

      await expectLater(
        service.createProduct(_input),
        throwsA(
          isA<ApiException>().having(
            (e) => e.message,
            'message',
            contains('Solo administradores'),
          ),
        ),
      );
    });

    test('updateProduct hace PUT /products/{id}', () async {
      final backend = _FakeBackend();
      final service = _service(backend);

      final product = await service.updateProduct('7', _input);

      expect(product.id, '7');
      expect(product.imageUrl, '/uploads/coca.webp');
      expect(backend.jsonCalls.single.method, 'PUT');
      expect(backend.jsonCalls.single.url.path, '/api/products/7');
    });

    test('updateProduct reintenta con PATCH si la API responde 405',
        () async {
      final backend = _FakeBackend()..failFirstUpdateWith405 = true;
      final service = _service(backend);

      final product = await service.updateProduct('7', _input);

      expect(product.id, '7');
      expect(
        backend.jsonCalls.map((call) => call.method),
        ['PUT', 'PATCH'],
      );
    });

    test('uploadProductPhoto manda el WebP en base64 como único '
        'parámetro photo a /photo', () async {
      final backend = _FakeBackend()
        ..photoBody = jsonEncode({
          'id': 7,
          'name': 'Coca-Cola 600 ml',
          'image_url': '/uploads/coca.webp',
        });
      final service = _service(backend);
      final image = ConvertedProductImage(
        bytes: Uint8List.fromList([82, 73, 70, 70, 1, 2, 3, 255]),
        fileName: 'coca-cola.webp',
        width: 10,
        height: 10,
        sourceSizeBytes: 1234,
      );

      final product = await service.uploadProductPhoto(
        productId: '7',
        image: image,
      );

      expect(product?.imageUrl, '/uploads/coca.webp');
      final call = backend.jsonCalls.single;
      expect(call.method, 'POST');
      expect(call.url.path, '/api/products/7/photo');
      expect(call.headers['Authorization'], 'Bearer token-de-prueba');
      expect(call.headers['Content-Type'], 'application/json');

      // Solo el parámetro photo, con el WebP en base64 (sin
      // prefijo data:, sin nombre de archivo ni otros datos).
      final sent = jsonDecode(call.body!) as Map<String, dynamic>;
      expect(sent.keys, ['photo']);
      expect(sent['photo'], base64Encode(image.bytes));
      expect(
        base64Decode(sent['photo'] as String),
        image.bytes,
      );
    });

    test('uploadProductPhoto acepta respuesta vacía (regresa null)',
        () async {
      final backend = _FakeBackend()..photoBody = '';
      final service = _service(backend);
      final image = ConvertedProductImage(
        bytes: Uint8List.fromList([9, 9]),
        fileName: 'foto.webp',
        width: 1,
        height: 1,
        sourceSizeBytes: 2,
      );

      final product = await service.uploadProductPhoto(
        productId: '7',
        image: image,
      );

      expect(product, isNull);
      expect(backend.jsonCalls.single.url.path, '/api/products/7/photo');
    });

    test('uploadProductPhoto traduce errores de la API', () async {
      final backend = _FakeBackend()
        ..photoStatus = 413
        ..photoBody = jsonEncode({'detail': 'La foto es demasiado grande'});
      final service = _service(backend);
      final image = ConvertedProductImage(
        bytes: Uint8List.fromList([9]),
        fileName: 'foto.webp',
        width: 1,
        height: 1,
        sourceSizeBytes: 1,
      );

      await expectLater(
        service.uploadProductPhoto(productId: '7', image: image),
        throwsA(
          isA<ApiException>().having(
            (e) => e.message,
            'message',
            contains('demasiado grande'),
          ),
        ),
      );
    });
  });
}
