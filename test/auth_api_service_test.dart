import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:tienditamx_app/core/api/api_client.dart';
import 'package:tienditamx_app/features/auth/data/auth_api_service.dart';
import 'package:tienditamx_app/features/auth/domain/auth_service.dart';

ApiAuthService _serviceWith(JsonTransport transport) {
  return ApiAuthService(
    client: ApiClient(
      baseUrl: 'http://127.0.0.1:8000/api/',
      transport: transport,
    ),
  );
}

void main() {
  group('ApiAuthService (POST /auth/login)', () {
    test('con 200 regresa el usuario y el bearer token', () async {
      late String method;
      late Uri url;
      late Map<String, String> headers;
      late String? body;

      final service = _serviceWith((m, u, h, b) async {
        method = m;
        url = u;
        headers = h;
        body = b;
        return (
          statusCode: 200,
          body: jsonEncode({
            'access_token': 'abc123',
            'token_type': 'bearer',
            'user': {
              'id': 7,
              'name': 'María López',
              'email': 'maria@tiendita.mx',
              'role': 'Cajero',
            },
          }),
        );
      });

      final user = await service.signIn(
        email: 'maria@tiendita.mx',
        password: 'secreta',
      );

      expect(method, 'POST');
      expect(url.toString(), 'http://127.0.0.1:8000/api/auth/login');
      expect(headers.containsKey('Authorization'), isFalse);

      final sent = jsonDecode(body!) as Map<String, dynamic>;
      expect(sent['email'], 'maria@tiendita.mx');
      expect(sent['password'], 'secreta');

      expect(user.token, 'abc123');
      expect(user.id, '7');
      expect(user.name, 'María López');
      expect(user.email, 'maria@tiendita.mx');
      expect(user.role, 'Cajero');
    });

    test('con 401 lanza credenciales inválidas con el detalle de la API',
        () async {
      final service = _serviceWith(
        (m, u, h, b) async => (
          statusCode: 401,
          body: jsonEncode({'detail': 'Credenciales inválidas'}),
        ),
      );

      await expectLater(
        service.signIn(email: 'a@b.mx', password: 'incorrecta'),
        throwsA(
          isA<InvalidCredentialsException>().having(
            (e) => e.message,
            'message',
            contains('Credenciales inválidas'),
          ),
        ),
      );
    });

    test('con 422 (FastAPI) muestra los mensajes de validación', () async {
      final service = _serviceWith(
        (m, u, h, b) async => (
          statusCode: 422,
          body: jsonEncode({
            'detail': [
              {'msg': 'El correo no es válido'},
            ],
          }),
        ),
      );

      await expectLater(
        service.signIn(email: 'correo-malo', password: 'secreta'),
        throwsA(
          isA<ApiException>().having(
            (e) => e.message,
            'message',
            contains('El correo no es válido'),
          ),
        ),
      );
    });

    test('sin conexión con la API lanza ApiConnectionException', () async {
      final service = _serviceWith(
        (m, u, h, b) async => throw SocketException('refused'),
      );

      await expectLater(
        service.signIn(email: 'a@b.mx', password: 'secreta'),
        throwsA(isA<ApiConnectionException>()),
      );
    });
  });

  group('ApiClient', () {
    test('une la URL base con la ruta y agrega el Bearer token', () async {
      final captured = <String, Uri>{};
      final capturedHeaders = <String, Map<String, String>>{};

      final client = ApiClient(
        baseUrl: 'http://127.0.0.1:8000/api',
        tokenProvider: () => 'tok-123',
        transport: (method, url, headers, body) async {
          captured[method] = url;
          capturedHeaders[method] = headers;
          return (statusCode: 200, body: '{}');
        },
      );

      await client.get('me');
      expect(
        captured['GET'].toString(),
        'http://127.0.0.1:8000/api/me',
      );
      expect(capturedHeaders['GET']?['Authorization'], 'Bearer tok-123');

      await client.post('/auth/login', body: const {}, auth: false);
      expect(
        captured['POST'].toString(),
        'http://127.0.0.1:8000/api/auth/login',
      );
      expect(capturedHeaders['POST']?.containsKey('Authorization'), isFalse);
    });
  });
}
