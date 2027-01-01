# tienditaMX — Punto de venta para Windows

Sistema de punto de venta **autosustentable** (funciona sin servidor ni
internet para operar; tus datos se guardan en tu propia computadora) y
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
  mostrar/ocultar contraseña, "recuerdame" y ayuda para recuperarla.

## Autenticación contra la API

El formulario hace `POST <API_URL>/auth/login` con
`{"email": ..., "password": ...}`:

- **Respuesta 200:** se guardan en este equipo (`%APPDATA%\.tienditamx\session.json`)
  el **bearer token** y la **información del usuario** (id, nombre,
  correo y rol). Nunca se guarda la contraseña. Al cerrar sesión se
  borran token y usuario, pero se conserva el correo recordado.
- **Otro código:** se muestra en el formulario el mensaje de la API
  (credenciales inválidas, errores de validación 422, endpoint no
  encontrado, servidor apagado, etc.).

Se aceptan respuestas comunes del tipo:

```json
{
  "access_token": "eyJ...",
  "token_type": "bearer",
  "user": { "id": 1, "name": "María", "email": "maria@tiendita.mx", "role": "Cajero" }
}
```

(también `token` en lugar de `access_token`, y usuario plano sin anidar).

### Variable de entorno `API_URL`

La URL base de la API se controla con la variable de entorno `API_URL`
(por defecto `http://127.0.0.1:8000/api`). En Flutter se pasa en tiempo
de compilación con `--dart-define`; ver `.env.example`:

```bash
flutter run -d windows --dart-define=API_URL=http://127.0.0.1:8000/api
flutter build windows --release --dart-define=API_URL=https://api.mitendita.mx/api
```

En PowerShell:

```powershell
flutter run -d windows --dart-define=API_URL=http://127.0.0.1:8000/api
```

### Script para probar la API

`scripts/api_request.dart` hace peticiones sueltas a la API usando la
misma variable `API_URL` (y `BEARER_TOKEN` si aplica):

```bash
API_URL=http://127.0.0.1:8000/api dart run scripts/api_request.dart GET /health

API_URL=http://127.0.0.1:8000/api dart run scripts/api_request.dart \
  POST /auth/login '{"email":"admin@tienditamx.mx","password":"admin123"}'

dart run scripts/api_request.dart GET /me --token <TOKEN>
```

> En PowerShell se asigna con `$env:API_URL = "http://127.0.0.1:8000/api"`.

### Desarrollo sin API

`LocalDemoAuthService` (cuentas `admin@tienditamx.mx / admin123` y
`caja@tienditamx.mx / caja123`) se conserva para pruebas y desarrollo
sin servidor: basta inyectarlo en `TienditaApp(authService: ...)` o en
`LoginScreen(authService: ...)`. Por defecto el login usa la API real.

Al iniciar sesión se entra a la pantalla principal del punto de venta,
con los accesos a Ventas, Inventario, Reportes y Configuración
(módulos en construcción en las siguientes fases).

## Punto de venta (categorías, productos y canasta)

Desde el menú principal, la tarjeta **Punto de venta** abre la pantalla
de venta, pensada para monitor completo:

- **Barra de filtro:** campo de búsqueda. Al teclear espera **2 segundos**
  de inactividad (debounce) y pide `GET /products?query=<search>`; Enter
  busca de inmediato y la ✕ limpia. Debajo, el **listado de categorías**
  (`GET /categories`) como chips: *Todos* y cada categoría.
- **Productos:** grid de tarjetas con foto (URL absoluta o relativa a
  `API_URL`), nombre, categoría, precio, stock y etiqueta ×N si ya está
  en la canasta. Al elegir categoría se cargan con
  `GET /products?category=<category_id>`; con *Todos*, `GET /products`.
  Incluye estados de carga, vacío, sin resultados y error con reintento.
- **Canasta:** panel lateral con los renglones agregados (+/− respetando
  el stock conocido), subtotal, IVA (16 %) y total, vaciar canasta y
  botón **Cobrar**. El nombre del producto se muestra completo en el
  renglón (se parte en varias líneas si es largo).
- **Productos a granel (peso o volumen):** si un producto viene con
  `is_by_piece` en `0`/`false`, no se vende por pieza. Al tocarlo se
  abre un diálogo para elegir la familia (**Peso**: gramos o
  kilogramos; **Volumen**: mililitros o litros) e ingresar la cantidad
  total pesada/medida (con cantidades rápidas, p. ej. 250 g, 0.5 kg).
  El `price` de estos productos se interpreta por kilogramo o por
  litro, así que 500 g de un producto de $180.00/kg cuestan $90.00.
  En la canasta el renglón muestra la cantidad capturada (`500 g`,
  `1.5 kg`, `750 ml`, …) con botones para editar ese total o quitar
  el renglón. Si la API además reporta la unidad del producto
  (`unit`/`unidad`/`medida`: `g`, `kg`, `ml`, `L`…), el diálogo abre
  con esa familia/unidad preseleccionada. Sin el campo (o con
  `is_by_piece` en `1`/`true`), el producto se vende por pieza como
  siempre.

> El registro de **órdenes** quedó pendiente a propósito: el botón
> *Cobrar* solo avisa que el módulo de ventas se conectará después.
> Por ahora la canasta es local; categorías y productos sí vienen de
> la API (con el Bearer token guardado al iniciar sesión).

El parseo es tolerante a variantes de la API (lista directa o envuelta
en `products`/`data`/`items`; `name`/`nombre`, `price`/`precio`,
`category_id`, `stock`, `image_url`, números como texto, etc.).

## Requisitos

- Windows 10/11
- Flutter (canal estable) con soporte de escritorio:
  `flutter config --enable-windows-desktop`

## Ejecutar y compilar

```bash
flutter pub get      # descarga window_manager (pantalla completa)
flutter run -d windows --dart-define=API_URL=http://127.0.0.1:8000/api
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
    config/api_config.dart      # API_URL desde --dart-define
    api/api_client.dart         # Cliente HTTP (Bearer, errores, timeout)
    theme/app_theme.dart        # Colores de marca (azul, rosa MX, naranja)
    window/tiendita_window.dart # Pantalla completa obligatoria
    storage/session_storage.dart# Token, usuario y correo recordado (local)
    utils/format.dart           # Formato de moneda $1,234.50
    widgets/brand_widgets.dart  # Logo, ícono y toldo de marca
  features/
    auth/
      domain/auth_service.dart  # Contrato + servicio local demo
      data/auth_api_service.dart# POST /auth/login contra la API
      presentation/             # Login split screen, carrusel y formulario
    pos/
      domain/                   # Catálogo (categorías/productos) y canasta
      data/catalog_api_service.dart # /categories y /products (+query)
      presentation/             # Menú principal + pantalla del POS
scripts/api_request.dart        # Script de pruebas contra la API (API_URL)
assets/images/                  # Logo oficial + fotos del carrusel
```

## Siguientes pasos sugeridos

1. **Órdenes**: conectar el botón *Cobrar* con el endpoint de ventas
   (`POST /orders` con el contenido de la canasta).
2. Base de datos local (SQLite/Drift): productos, ventas, corte de caja.
3. Pantalla de configuración automática (logo, impuestos, impresora de
   tickets, cajón de dinero, empleados) para completar lo
   "autoconfigurable".
4. Escaneo con lector de código de barras en la barra de filtro.
