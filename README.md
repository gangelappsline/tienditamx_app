# tienditaMX — Punto de venta para Windows

Sistema de punto de venta **autosustentable** (funciona sin servidor ni
internet; tus datos se guardan en tu propia computadora) y
**autoconfigurable** (logo, impuestos, impresora y empleados propios de
cada tienda). Proyecto Flutter dirigido a Windows.

## Pantalla de inicio de sesión

Al abrir la app siempre se muestra en **pantalla completa** (modo kiosco,
sin barra de título) y lo primero que se ve es el login en formato
*pantalla dividida*:

- **Lado izquierdo:** carrusel automático con imágenes y textos que
  muestran lo que la tienda puede hacer con tienditaMX (cobro rápido,
  inventario, corte de caja y modo local sin internet). Avanza solo cada
  5 segundos, se pausa con el mouse encima y se puede navegar con
  flechas o puntos.
- **Lado derecho:** logo de tienditaMX en la parte superior y el
  formulario de **correo y contraseña**, con validaciones, botón para
  mostrar/ocultar contraseña, "recuérdame" (solo guarda el correo, en
  `.tienditamx` dentro de la carpeta de aplicación del usuario) y ayuda
  para recuperar la contraseña.

### Cuentas demo (fase inicial, sin base de datos todavía)

| Rol           | Correo               | Contraseña |
| ------------- | -------------------- | ---------- |
| Administrador | admin@tienditamx.mx  | admin123   |
| Cajero        | caja@tienditamx.mx   | caja123    |

Al iniciar sesión se entra a la pantalla principal del punto de venta,
con los accesos a Ventas, Inventario, Reportes y Configuración
(módulos en construcción en las siguientes fases).

## Requisitos

- Windows 10/11
- Flutter (canal estable) con soporte de escritorio:
  `flutter config --enable-windows-desktop`

## Ejecutar y compilar

```bash
flutter pub get      # descarga window_manager (pantalla completa)
flutter run -d windows
flutter test
flutter build windows --release
```

El ejecutable resultante es `tienditaMX.exe` (en
`build/windows/x64/runner/Release/`), con el ícono y el nombre
tienditaMX en Windows.

## Estructura

```
lib/
  main.dart                     # Arranque: pantalla completa + app
  core/
    theme/app_theme.dart        # Colores de marca (azul, rosa MX, naranja)
    window/tiendita_window.dart # Pantalla completa obligatoria
    storage/session_storage.dart# Correo recordado, guardado local
    widgets/brand_widgets.dart  # Logo, ícono y toldo de marca
  features/
    auth/
      domain/auth_service.dart  # Contrato + servicio local de login
      presentation/             # Login split screen, carrusel y formulario
    pos/
      presentation/             # Pantalla principal tras el login (shell)
assets/images/                  # Logo oficial + fotos del carrusel
```

## Siguientes pasos sugeridos

1. Base de datos local (SQLite/Drift): productos, ventas, corte de caja.
2. Pantalla de configuración automática (logo, impuestos, impresora de
   tickets, cajón de dinero, empleados) para completar lo
   "autoconfigurable".
3. Módulo de venta con lector de código de barras.
