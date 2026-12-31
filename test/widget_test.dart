import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:tienditamx_app/features/auth/domain/auth_service.dart';
import 'package:tienditamx_app/main.dart';

void main() {
  group('Pantalla de login (split screen)', () {
    testWidgets('muestra carrusel, logo y formulario; valida e inicia sesión',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1600, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(const TienditaApp());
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

      // Credenciales demo correctas: entra al punto de venta.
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
