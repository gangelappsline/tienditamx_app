import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:tienditamx_app/core/storage/session_storage.dart';
import 'package:tienditamx_app/features/auth/domain/auth_service.dart';
import 'package:tienditamx_app/main.dart';

/// Servicio falso con la misma espera que el real, para no pegarle
/// a la red durante la prueba del widget.
class _FakeAuthService implements AuthService {
  const _FakeAuthService();

  @override
  Future<AuthUser> signIn({
    required String email,
    required String password,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 800));
    return const AuthUser(
      name: 'Administración',
      email: 'admin@tienditamx.mx',
      role: 'Administrador',
      token: 'token-de-prueba',
    );
  }
}

void main() {
  group('Pantalla de login (split screen)', () {
    testWidgets('muestra carrusel, logo y formulario; valida e inicia sesión',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1600, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const TienditaApp(authService: _FakeAuthService()),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Lado izquierdo: carrusel. Lado derecho: logo + formulario.
      expect(find.byType(PageView), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is Image &&
              widget.image is AssetImage &&
              (widget.image as AssetImage).assetName.contains('logo_full'),
        ),
        findsOneWidget,
      );
      expect(find.text('Inicia sesión'), findsOneWidget);
      expect(find.byType(TextFormField), findsNWidgets(2));

      // Validación: correo inválido.
      await tester.enterText(
        find.byType(TextFormField).first,
        'no-es-un-correo',
      );
      await tester.enterText(find.byType(TextFormField).last, 'admin123');
      await tester.tap(find.text('Iniciar sesión'));
      await tester.pump();
      expect(
        find.textContaining('Ingresa un correo válido'),
        findsOneWidget,
      );

      // Credenciales correctas: entra al punto de venta y guarda
      // el token + la información del usuario en este equipo.
      await tester.enterText(
        find.byType(TextFormField).first,
        'admin@tienditamx.mx',
      );
      await tester.tap(find.text('Iniciar sesión'));
      await tester.pump();
      expect(find.text('Ingresando…'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 900));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.textContaining('Hola, Administración'), findsOneWidget);
      expect(find.text('Punto de venta'), findsOneWidget);

      final storage = SessionStorage();
      expect(storage.readToken(), 'token-de-prueba');
      expect(storage.readSessionUser()?['email'], 'admin@tienditamx.mx');
      storage.clearSession();
      expect(storage.readToken(), isNull);

      // Desmonta para cancelar el temporizador del carrusel.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  });

  group('LocalDemoAuthService', () {
    test('acepta la cuenta demo (sin importar mayúsculas)', () async {
      final user = await const LocalDemoAuthService().signIn(
        email: '  ADMIN@tienditamx.mx ',
        password: 'admin123',
      );
      expect(user.role, 'Administrador');
      expect(user.email, 'admin@tienditamx.mx');
    });

    test('rechaza una contraseña incorrecta', () async {
      await expectLater(
        const LocalDemoAuthService().signIn(
          email: 'admin@tienditamx.mx',
          password: 'incorrecta',
        ),
        throwsA(isA<InvalidCredentialsException>()),
      );
    });
  });
}
