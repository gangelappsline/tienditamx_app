import 'package:flutter/material.dart';

import 'core/theme/app_theme.dart';
import 'core/window/tiendita_window.dart';
import 'features/auth/presentation/login_screen.dart';

/// tienditaMX — Sistema de punto de venta para Windows.
///
/// Autosustentable: funciona sin servidor ni internet, con los datos
/// guardados en el propio equipo.
/// Autoconfigurable: la tienda define logo, impuestos, impresora y
/// empleados desde su configuración (próximas fases).
///
/// La ventana siempre se abre en pantalla completa (ver
/// [TienditaWindow]) y la primera pantalla es el inicio de sesión.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await TienditaWindow.configure();
  runApp(const TienditaApp());
}

class TienditaApp extends StatelessWidget {
  const TienditaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'tienditaMX — Punto de Venta',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      home: const LoginScreen(),
    );
  }
}
