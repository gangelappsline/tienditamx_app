import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

/// Configuración de la ventana de tienditaMX en Windows.
///
/// El sistema de punto de venta siempre se muestra en pantalla
/// completa (modo kiosco): sin barra de título ni bordes, ocupando
/// todo el monitor desde el primer cuadro.
abstract final class TienditaWindow {
  static Future<void> configure() async {
    try {
      await windowManager.ensureInitialized();

      const options = WindowOptions(
        title: 'tienditaMX — Punto de Venta',
        backgroundColor: Colors.white,
        fullScreen: true,
      );

      await windowManager.waitUntilReadyToShow(options, () async {
        await windowManager.setFullScreen(true);
        await windowManager.show();
        await windowManager.focus();
      });

      // Red de seguridad: si el arranque no aplicó la opción, se fuerza
      // de nuevo y se fija un tamaño mínimo útil para un punto de venta.
      await windowManager.setFullScreen(true);
      await windowManager.setMinimumSize(const Size(1024, 600));
    } catch (_) {
      // Sin ventana nativa (pruebas automatizadas u otra plataforma):
      // la app continúa normalmente en modo ventana.
    }
  }
}
