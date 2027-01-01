import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:tienditamx_app/core/api/api_client.dart';
import 'package:tienditamx_app/features/orders/data/orders_api_service.dart';
import 'package:tienditamx_app/features/orders/domain/order_models.dart';

OrdersApiService _serviceWith(
  Future<({int statusCode, String body})> Function(
    String method,
    Uri url,
    Map<String, String> headers,
    String? body,
  ) transport,
) {
  return OrdersApiService(
    client: ApiClient(
      baseUrl: 'http://127.0.0.1:8000/api',
      transport: transport,
    ),
  );
}

void main() {
  group('OrdersApiService', () {
    test('GET /orders envía filtros de fecha, pago y sin cliente', () async {
      late Uri calledUrl;
      final service = _serviceWith((method, url, headers, body) async {
        calledUrl = url;
        return (
          statusCode: 200,
          body: jsonEncode({
            'orders': [
              {
                'id': 5,
                'created_at': '2027-01-01T14:30:00',
                'payment_method': 'tarjeta',
                'total': 232,
                'subtotal': 200,
                'tax': 32,
                'customer': {
                  'id': 3,
                  'name': 'María López',
                  'phone': '5512345678',
                },
                'order_items': [
                  {
                    'product_id': 1,
                    'name': 'Coca-Cola 600ml',
                    'quantity': 2,
                    'unit_price': 100,
                  },
                ],
              },
            ],
            'meta': {'total': 1, 'current_page': 1, 'last_page': 1},
          }),
        );
      });

      final page = await service.fetchOrders(
        const OrderQuery(
          from: DateTime(2027, 1, 1),
          to: DateTime(2027, 1, 31),
          paymentMethod: PaymentMethod.tarjeta,
          withoutCustomer: true,
          perPage: 25,
        ),
      );

      expect(calledUrl.path, '/api/orders');
      expect(calledUrl.queryParameters['from'], '2027-01-01');
      expect(calledUrl.queryParameters['to'], '2027-01-31');
      expect(calledUrl.queryParameters['payment_method'], 'tarjeta');
      expect(calledUrl.queryParameters['without_customer'], '1');
      expect(calledUrl.queryParameters['per_page'], '25');

      expect(page.orders.length, 1);
      expect(page.hasMore, isFalse);
      final order = page.orders.single;
      expect(order.id, '5');
      expect(order.paymentMethod, PaymentMethod.tarjeta);
      expect(order.total, 232);
      expect(order.customer?.id, '3');
      expect(order.customerDisplay, 'María López · 5512345678');
      expect(order.items.single.quantity, 2);
      expect(order.itemCount, 2);
    });

    test('POST /orders vincula cliente por teléfono normalizado y nombre',
        () async {
      late String method;
      late Uri url;
      late Map<String, dynamic> sent;

      final service = _serviceWith((m, u, headers, body) async {
        method = m;
        url = u;
        sent = jsonDecode(body!) as Map<String, dynamic>;
        return (
          statusCode: 201,
          body: jsonEncode({
            'id': 42,
            'payment_method': 'efectivo',
            'total': 104.4,
            'customer': {'id': 7, 'name': 'María López', 'phone': '5512345678'},
            'cashback': 5.22,
          }),
        );
      });

      final order = await service.createOrder(
        paymentMethod: PaymentMethod.efectivo,
        customerPhone: '55 1234-5678',
        customerName: 'María López',
        products: [
          {'product_id': 1, 'quantity': 2},
          {'product_id': 13, 'quantity': 0.5},
        ],
      );

      expect(method, 'POST');
      expect(url.toString(), 'http://127.0.0.1:8000/api/orders');
      expect(sent['payment_method'], 'efectivo');
      expect(sent['customer_phone'], '5512345678');
      expect(sent['customer_name'], 'María López');
      expect(sent['products'], [
        {'product_id': 1, 'quantity': 2},
        {'product_id': 13, 'quantity': 0.5},
      ]);
      expect(order.id, '42');
      expect(order.customer?.id, '7');
      expect(order.cashback, 5.22);
    });

    test('POST /orders sin teléfono omite los campos de cliente', () async {
      late Map<String, dynamic> sent;
      final service = _serviceWith((m, u, headers, body) async {
        sent = jsonDecode(body!) as Map<String, dynamic>;
        return (
          statusCode: 201,
          body: jsonEncode({
            'id': 43,
            'payment_method': 'transferencia',
            'total': 100,
          }),
        );
      });

      final order = await service.createOrder(
        paymentMethod: PaymentMethod.transferencia,
        products: [
          {'product_id': 2, 'quantity': 1},
        ],
      );

      expect(sent.containsKey('customer_phone'), isFalse);
      expect(sent.containsKey('customer_name'), isFalse);
      expect(order.hasCustomer, isFalse);
      expect(order.customerDisplay, 'Sin cliente');
    });

    test('GET /orders/{id} muestra detalle y DELETE elimina la orden', () async {
      final calls = <String>[];
      final service = _serviceWith((method, url, headers, body) async {
        calls.add('$method ${url.path}');
        if (method == 'GET') {
          return (
            statusCode: 200,
            body: jsonEncode({
              'order': {
                'id': 9,
                'payment_method': 'tarjeta',
                'total': 50,
                'order_items': [
                  {'product_id': 4, 'name': 'Pan', 'quantity': 2},
                ],
              },
            }),
          );
        }
        return (statusCode: 204, body: '');
      });

      final order = await service.fetchOrder('9');
      expect(order.items.single.name, 'Pan');
      await service.deleteOrder('9');
      expect(calls, ['GET /api/orders/9', 'DELETE /api/orders/9']);
    });

    test('errores 422 y 401 se traducen a mensajes legibles', () async {
      final badRequest = _serviceWith((m, u, h, b) async => (
            statusCode: 422,
            body: jsonEncode({
              'detail': [
                {'msg': 'El método de pago no es válido'},
              ],
            }),
          ));
      await expectLater(
        badRequest.createOrder(
          paymentMethod: PaymentMethod.efectivo,
          products: [
            {'product_id': 1, 'quantity': 1},
          ],
        ),
        throwsA(
          isA<ApiException>().having(
            (e) => e.message,
            'message',
            contains('El método de pago no es válido'),
          ),
        ),
      );

      final unauthorized = _serviceWith((m, u, h, b) async => (
            statusCode: 401,
            body: jsonEncode({'detail': 'No autenticado'}),
          ));
      await expectLater(
        unauthorized.fetchOrders(),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'code', 401)),
      );
    });
  });
}
