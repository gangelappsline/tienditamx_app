/// Script para hacer peticiones a la API de tienditaMX desde la
/// terminal, controlando la URL con la variable de entorno `API_URL`.
///
/// Uso (bash / PowerShell / cmd):
///
/// ```bash
/// # GET con la URL por defecto (http://127.0.0.1:8000/api)
/// dart run scripts/api_request.dart GET /health
///
/// # POST a /auth/login con cuerpo JSON
/// API_URL=http://127.0.0.1:8000/api dart run scripts/api_request.dart \
///   POST /auth/login '{"email":"admin@tienditamx.mx","password":"admin123"}'
///
/// # Petición autenticada con el Bearer Token
/// dart run scripts/api_request.dart GET /me --token <TOKEN>
/// # o con la variable BEARER_TOKEN
/// BEARER_TOKEN=<TOKEN> dart run scripts/api_request.dart GET /me
/// ```
///
/// En PowerShell:
/// ```powershell
/// $env:API_URL = "http://127.0.0.1:8000/api"
/// dart run scripts/api_request.dart POST /auth/login '{"email":"a@b.mx","password":"secreto"}'
/// ```
///
/// Códigos de salida: 0 = respuesta 2xx, 1 = respuesta de error HTTP,
/// 2 = no se pudo conectar o uso incorrecto.
import 'dart:convert';
import 'dart:io';

const String _defaultApiUrl = 'http://127.0.0.1:8000/api';

const String _usage = '''
Uso: dart run scripts/api_request.dart <METODO> <RUTA> [CUERPO_JSON] [--token TOKEN]

  METODO       GET, POST, PUT, PATCH, DELETE...
  RUTA         Ej. /auth/login (se une a API_URL)
  CUERPO_JSON  Texto JSON opcional para el cuerpo de la petición
  --token      Bearer token (o variable de entorno BEARER_TOKEN)

Variables de entorno:
  API_URL        URL base de la API (defecto: $_defaultApiUrl)
  BEARER_TOKEN   Token para el encabezado Authorization: Bearer ...
''';

String _normalizeBase(String value) {
  var result = value.trim();
  while (result.length > 1 && result.endsWith('/')) {
    result = result.substring(0, result.length - 1);
  }
  return result.isEmpty ? _defaultApiUrl : result;
}

Future<void> main(List<String> args) async {
  if (args.isEmpty || args.first == '--help' || args.first == '-h') {
    stdout.writeln(_usage);
    return;
  }

  final method = args[0].toUpperCase();
  final path = args.length > 1 ? args[1] : '/';

  String? body;
  String? token = Platform.environment['BEARER_TOKEN'];

  for (var i = 2; i < args.length; i++) {
    final arg = args[i];
    if (arg == '--token' && i + 1 < args.length) {
      token = args[++i];
    } else if (arg.startsWith('--token=')) {
      token = arg.substring('--token='.length);
    } else if (body == null) {
      body = arg;
    }
  }

  final base = _normalizeBase(
    Platform.environment['API_URL'] ?? _defaultApiUrl,
  );
  final normalizedPath = path.startsWith('/') ? path : '/$path';
  final uri = Uri.parse('$base$normalizedPath');

  stdout.writeln('$method $uri');

  final client = HttpClient();
  try {
    final request = await client.openUrl(method, uri);
    if (body != null) {
      request.headers.contentType = ContentType.json;
      request.write(body);
    }
    if (token != null && token.isNotEmpty) {
      request.headers.set('Authorization', 'Bearer $token');
    }

    final response = await request.close();
    final text = await response.transform(utf8.decoder).join();

    stdout.writeln('HTTP ${response.statusCode}');

    final decoded = _tryDecode(text);
    if (decoded != null) {
      stdout.writeln(const JsonEncoder.withIndent('  ').convert(decoded));
    } else if (text.isNotEmpty) {
      stdout.writeln(text);
    }

    exitCode = (response.statusCode >= 200 && response.statusCode < 300)
        ? 0
        : 1;
  } on SocketException {
    stderr.writeln(
      'No se pudo conectar con la API en $base. '
      'Verifica que el servidor esté en marcha y que API_URL sea correcta.',
    );
    exitCode = 2;
  } catch (error) {
    stderr.writeln('Error en la petición: $error');
    exitCode = 2;
  } finally {
    client.close(force: true);
  }
}

Object? _tryDecode(String text) {
  try {
    return jsonDecode(text);
  } catch (_) {
    return null;
  }
}
