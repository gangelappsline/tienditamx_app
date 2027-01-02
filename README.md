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

El parseo es tolerante a variantes de la API (lista directa o envuelta
en `products`/`data`/`items`; `name`/`nombre`, `price`/`precio`,
`category_id`, `stock`, `image_url`, números como texto, etc.).

## Registro de órdenes y clientes

Al tocar **Cobrar** se abre el diálogo de registro de la venta:

- **Cliente opcional:** el cajero puede teclear el teléfono y pulsar
  *Buscar* (o Enter). Se consulta `GET /customers/search?phone=...`
  (la búsqueda ignora espacios y guiones, así que `55 1234 5678` y
  `5512345678` son el mismo cliente). Si existe, se muestran su
  nombre, teléfono, id y saldo de beneficios
  (`GET /customers/{id}/benefits`) y la orden queda relacionada a su
  id por medio de `customer_phone` / `customer_name`.
  Si el teléfono no está registrado, se ofrece crearlo con
  `POST /customers` (`name` y `phone` obligatorios; un teléfono
  duplicado responde 409 y se recupera el perfil existente).
- **Sin cliente:** pulsando *Omitir teléfono / Sin cliente* (o
  dejando el campo vacío) la orden se envía sin `customer_phone` ni
  `customer_name`, tal como permite la API.
- **Método de pago:** `efectivo`, `tarjeta` o `transferencia`.
- **Confirmación:** `POST /orders` envía `payment_method`,
  `products` (`product_id` y `quantity`) y, si aplica, los datos del
  cliente. En los productos a granel la cantidad se envía en la
  unidad del precio (kg o L; p. ej. 500 g → `0.5`). Tras el éxito se
  muestra el folio, total y cashback generado, se vacía la canasta y
  se recarga el catálogo para reflejar el stock.

## Órdenes y reportes (administrador)

Desde el menú principal (**Órdenes y reportes**) o el ícono de
recibo del punto de venta se consulta el historial de ventas:

- Listado paginado de `GET /orders` con resumen de órdenes cargadas,
  total de ventas y ventas sin cliente.
- **Filtros por fecha** (*Desde* / *Hasta*, con atajos *Hoy*,
  *Últimos 7 días*, *Este mes*, *Todos*) enviados como `from` y `to`
  (`YYYY-MM-DD`), más filtro por método de pago y *Solo sin cliente*
  (`without_customer=1`).
- **Detalle** (`GET /orders/{id}`) con cliente, productos, totales y
  cashback, y opción de **eliminar** la orden (`DELETE /orders/{id}`).
- **Exportar a PDF:** genera un reporte con los filtros aplicados, el
  listado y los totales y lo guarda en
  `<Documentos>/tienditaMX/ordenes_YYYY-MM-DD_HHMMSS.pdf` (con botón
  para abrir la carpeta en Windows). El PDF se construye en Dart puro
  (PDF 1.4, Helvetica con WinAnsiEncoding para acentos), sin paquetes
  ni conexión a internet, coherente con el espíritu autosustentable.

## Administrar productos (solo administrador)

Desde el menú principal, la tarjeta **Productos** (visible solo si
el rol del usuario contiene `admin`, p. ej. *Administrador*) abre
la administración del catálogo:

- **Grid de tarjetas:** se carga con `GET /categories` y `GET /products`
  (filtro por categoría con `?category=` y búsqueda con debounce de
  2 segundos `?query=`, igual que el punto de venta). Cada tarjeta
  muestra en grande la foto del campo `photo` de la API (URL absoluta
  o relativa a `API_URL`) con un distintivo de existencias
  (**Stock: N** / **Agotado** / *Sin stock registrado*), y debajo el
  nombre, la categoría, la presentación (p. ej. `600 ml`) y el código
  de barras, con el tipo de venta y el precio al pie. El grid
  reacomoda las columnas según el ancho de la ventana para que sea
  fácil ubicar el producto buscado. Tocar una tarjeta (o el botón de
  lápiz) abre su modificación.
- **Nuevo / modificar:** el formulario captura nombre, categoría,
  código de barras, tipo de venta (**por pieza** o **a granel** por
  peso/volumen, con su unidad), precio y stock. Al guardar hace
  `POST /products` (alta) o `PUT /products/{id}` (edición; si la API
  responde `405` se reintenta con `PATCH`). Los productos a granel
  envían `is_by_piece: 0` y `unit` (`g`/`kg`/`ml`/`L`, la unidad de
  su precio), y el `category_id` viaja como número si es numérico.
- **Foto del producto:** se elige con el diálogo nativo de Windows
  y **antes de subirla se convierte a WebP** en Dart puro con el
  paquete `image` (en un isolate, para no congelar la pantalla):
  se decodifica el archivo original (JPG/PNG/BMP/GIF/WebP), se
  endereza la orientación EXIF, se reduce a máx. 1200 px por el
  lado mayor y se codifica como WebP con pérdida (calidad 80),
  verificando la firma `RIFF…WEBP`. La vista previa del formulario
  ya muestra ese WebP con sus dimensiones y tamaño. Al guardar (el
  producto ya tiene id) el WebP se convierte a base64 y se envía
  con `POST /products/{id}/photo` como **único parámetro** `photo`
  del cuerpo JSON (`{"photo": "<base64>"}`), sin nombre de archivo
  ni otros datos. Si la foto falla,
  el producto **no se pierde**: el producto queda guardado y al
  volver a la lista se avisa del error para reintentar la subida al
  modificarlo.
- Tras una subida exitosa se recarga el listado con un parámetro
  `?v=<n>` en la URL de la foto para no ver la imagen cacheada.

Las dependencias nuevas (`file_picker` para el selector nativo e
`image` para la conversión) se descargan con `flutter pub get`.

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
    api/api_errors.dart         # Traducción de errores de la API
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
    orders/
      domain/                   # Clientes, beneficios, órdenes y filtros
      data/                     # /customers, /orders y exportación PDF
      presentation/             # Cobro, comprobante, historial y detalle
    products/
      domain/                   # Captura del producto (JSON y parseo)
      data/                     # POST/PUT /products, foto WebP y selector
      presentation/             # Administración, alta/edición y miniaturas
scripts/api_request.dart        # Script de pruebas contra la API (API_URL)
assets/images/                  # Logo oficial + fotos del carrusel
```

## Siguientes pasos sugeridos

1. Base de datos local (SQLite/Drift): caché de catálogo, ventas y
   corte de caja para operar sin conexión.
2. Pantalla de configuración automática (logo, impuestos, impresora de
   tickets, cajón de dinero, empleados) para completar lo
   "autoconfigurable".
3. Escaneo con lector de código de barras en la barra de filtro.
