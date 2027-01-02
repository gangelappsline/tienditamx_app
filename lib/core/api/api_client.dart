import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Transporte HTTP intercambiable (útil para pruebas sin red real).
/// Recibe método, URL final, encabezados y cuerpo (texto o null) y
/// regresa el código de estado y el cuerpo de la respuesta.
typedef JsonTransport =
    Future<({int statusCode, String body})> Function(
      String method,
      Uri url,
      Map<String, String> headers,
      String? body,
    );

/// Respuesta de la API con el cuerpo ya decodificado cuando es JSON.
class ApiResponse {
  const ApiResponse({required this.statusCode, required this.body});

  final int statusCode;
  final String body;

  bool get isSuccess => statusCode >= 200 && statusCode < 300;

  /// Cuerpo como mapa JSON, o null si no es un objeto JSON válido.
  Map<String, dynamic>? get json {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
      return null;
    } catch (_) {
      return null;
    }
  }
}

/// Error devuelto por la API (respuesta no exitosa) o por el contrato
/// cliente-servidor. El [message] ya viene listo para mostrarse.
class ApiException implements Exception {
  const ApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

/// No se pudo establecer la conexión con la API (servidor apagado,
/// URL incorrecta, timeout, etc.).
class ApiConnectionException extends ApiException {
  const ApiConnectionException(super.message);
}

/// Cliente HTTP mínimo para la API de tienditaMX.
///
/// - La URL base sale de `API_URL` (ver `ApiConfig`).
/// - Si [tokenProvider] regresa un token, lo agrega como
///   `Authorization: Bearer <token>` en las peticiones autenticadas.
/// - Sin dependencias externas: usa `dart:io` (HttpClient).
class ApiClient {
  ApiClient({
    required String baseUrl,
    this.tokenProvider,
    JsonTransport? transport,
  }) : _baseUrl = _trimBaseUrl(baseUrl),
       _transport = transport ?? _defaultTransport;

  final String _baseUrl;
  final String? Function()? tokenProvider;
  final JsonTransport _transport;

  String get baseUrl => _baseUrl;

  static String _trimBaseUrl(String value) {
    var result = value.trim();
    while (result.length > 1 && result.endsWith('/')) {
      result = result.substring(0, result.length - 1);
    }
    return result;
  }

  /// Une la URL base con una ruta como `/auth/login`
  /// (acepta rutas con o sin diagonal inicial).
  Uri resolve(String path) {
    final normalized = path.startsWith('/') ? path : '/$path';
    return Uri.parse('$_baseUrl$normalized');
  }

  Future<ApiResponse> request(
    String method,
    String path, {
    Object? body,
    bool auth = true,
    Map<String, String>? headers,
  }) async {
    final hasBody = body != null;
    final payload = !hasBody
        ? null
        : (body is String ? body : jsonEncode(body));

    final requestHeaders = <String, String>{
      if (hasBody) 'Content-Type': 'application/json',
      if (headers != null) ...headers,
    };

    if (auth) {
      final token = tokenProvider?.call();
      if (token != null && token.isNotEmpty) {
        requestHeaders['Authorization'] = 'Bearer $token';
      }
    }

    final url = resolve(path);
    try {
      final result = await _transport(
        method.toUpperCase(),
        url,
        requestHeaders,
        payload,
      );
      return ApiResponse(statusCode: result.statusCode, body: result.body);
    } on ApiException {
      rethrow;
    } catch (error) {
      throw _mapTransportError(error);
    }
  }

  /// Traduce los errores de conexión habituales de `dart:io` a un
  /// [ApiConnectionException] con mensaje listo para mostrar. Los
  /// demás errores se regresan tal cual para relanzarlos.
  Object _mapTransportError(Object error) {
    if (error is SocketException) {
      return ApiConnectionException(
        'No se pudo conectar con la API en $_baseUrl. '
        'Verifica que el servidor esté en marcha y que la variable '
        'API_URL apunte a la dirección correcta.',
      );
    }
    if (error is TimeoutException) {
      return ApiConnectionException(
        'La API en $_baseUrl tardó demasiado en responder. '
        'Inténtalo de nuevo en unos segundos.',
      );
    }
    if (error is HttpException) {
      return ApiConnectionException(
        'La API en $_baseUrl devolvió una respuesta inválida.',
      );
    }
    return error;
  }

  Future<ApiResponse> get(String path, {bool auth = true}) {
    return request('GET', path, auth: auth);
  }

  Future<ApiResponse> post(
    String path, {
    Object? body,
    bool auth = true,
  }) {
    return request('POST', path, body: body, auth: auth);
  }

  Future<ApiResponse> put(
    String path, {
    Object? body,
    bool auth = true,
  }) {
    return request('PUT', path, body: body, auth: auth);
  }

  Future<ApiResponse> patch(
    String path, {
    Object? body,
    bool auth = true,
  }) {
    return request('PATCH', path, body: body, auth: auth);
  }

  Future<ApiResponse> delete(
    String path, {
    Object? body,
    bool auth = true,
  }) {
    return request('DELETE', path, body: body, auth: auth);
  }

  /// Transporte real con HttpClient (timeout de 15 segundos).
  static Future<({int statusCode, String body})> _defaultTransport(
    String method,
    Uri url,
    Map<String, String> headers,
    String? body,
  ) async {
    final client = HttpClient();
    try {
      final request = await client
          .openUrl(method, url)
          .timeout(const Duration(seconds: 15));

      headers.forEach(request.headers.set);

      if (body != null) {
        request.write(body);
      }

      final response = await request
          .close()
          .timeout(const Duration(seconds: 15));
      final text = await response
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 15));

      return (statusCode: response.statusCode, body: text);
    } finally {
      client.close(force: true);
    }
  }
}
