import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:tienditamx_app/core/api/api_client.dart';
import 'package:tienditamx_app/features/orders/data/customers_api_service.dart';
import 'package:tienditamx_app/features/orders/domain/customer_models.dart';

CustomersApiService _serviceWith(
  Future<({int statusCode, String body})> Function(
    String method,
    Uri url,
    Map<String, String> headers,
    String? body,
  ) transport,
) {
  return CustomersApiService(
    client: ApiClient(
      baseUrl: 'http://127.0.0.1:8000/api',
      transport: transport,
    ),
  );
}

void main() {
  group('Normalización de teléfonos', () {
    test('ignora espacios, guiones y paréntesis; conserva + opcional', () {
      expect(normalizePhone('55 1234 5678'), '5512345678');
      expect(normalizePhone('55-1234-5678'), '5512345678');
      expect(normalizePhone('(55) 1234 5678'), '5512345678');
      expect(normalizePhone('+52 55 1234 5678'), '+525512345678');
      expect(isValidPhone('55 1234 5678'), isTrue);
      expect(isValidPhone('12345'), isFalse);
    });
  });

  group('CustomersApiService', () {
    test('GET /customers/search normaliza el teléfono y devuelve el perfil',
        () async {
      late Uri called;
      final service = _serviceWith((method, url, headers, body) async {
        called = url;
        return (
          statusCode: 200,
          body: jsonEncode({
            'customer': {
              'id': 11,
              'name': 'María López',
              'phone': '5512345678',
            },
          }),
        );
      });

      final customer = await service.searchByPhone('55-1234-5678');
      expect(called.path, '/api/customers/search');
      expect(called.queryParameters['phone'], '5512345678');
      expect(customer?.id, '11');
      expect(customer?.name, 'María López');
      expect(customer?.initials, 'ML');
    });

    test('GET /customers/search con 404 o lista vacía regresa null', () async {
      final notFound = _serviceWith((m, u, h, b) async => (
            statusCode: 404,
            body: jsonEncode({'detail': 'No encontrado'}),
          ));
      expect(await notFound.searchByPhone('5512345678'), isNull);

      final empty = _serviceWith((m, u, h, b) async => (
            statusCode: 200,
            body: jsonEncode({'customers': []}),
          ));
      expect(await empty.searchByPhone('5512345678'), isNull);
    });

    test('POST /customers envía nombre y teléfono normalizado', () async {
      late Uri called;
      late Map<String, dynamic> sent;
      final service = _serviceWith((method, url, headers, body) async {
        called = url;
        sent = jsonDecode(body!) as Map<String, dynamic>;
        return (
          statusCode: 201,
          body: jsonEncode({
            'id': 12,
            'name': 'María López',
            'phone': '5512345678',
          }),
        );
      });

      final created = await service.create(
        name: '  María López  ',
        phone: '55 1234 5678',
      );

      expect(called.path, '/api/customers');
      expect(sent, {'name': 'María López', 'phone': '5512345678'});
      expect(created.id, '12');
    });

    test('POST /customers con teléfono duplicado expone el código 409', () async {
      final service = _serviceWith((m, u, h, b) async => (
            statusCode: 409,
            body: jsonEncode({'detail': 'El teléfono ya está registrado'}),
          ));

      await expectLater(
        service.create(name: 'Otro', phone: '5512345678'),
        throwsA(
          isA<ApiException>()
              .having((e) => e.statusCode, 'statusCode', 409)
              .having(
                (e) => e.message,
                'message',
                contains('ya está registrado'),
              ),
        ),
      );
    });

    test('GET /customers/{id}/benefits parsea el saldo', () async {
      late Uri called;
      final service = _serviceWith((method, url, headers, body) async {
        called = url;
        return (
          statusCode: 200,
          body: jsonEncode({
            'balance': 45.5,
            'total_earned': 120,
            'history': [{'type': 'earn', 'amount': 45.5}],
          }),
        );
      });

      final benefits = await service.fetchBenefits('11');
      expect(called.path, '/api/customers/11/benefits');
      expect(benefits.balance, 45.5);
      expect(benefits.totalEarned, 120);
      expect(benefits.history.length, 1);
    });
  });
}
