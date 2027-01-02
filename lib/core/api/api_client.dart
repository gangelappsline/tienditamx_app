import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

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

/// Transporte para subir un archivo como `multipart/form-data`.
/// Recibe método, URL final, encabezados (incluido el
/// `Content-Type` con su `boundary`) y el cuerpo ya construido en
/// bytes, y regresa el código de estado y el cuerpo de la respuesta.
/// Se separa del [JsonTransport] porque el cuerpo es binario.
typedef MultipartTransport =
    Future<({int statusCode, String body})> Function(
      String method,
      Uri url,
      Map<String, String> headers,
      Uint8List body,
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
    MultipartTransport? multipartTransport,
  }) : _baseUrl = _trimBaseUrl(baseUrl),
       _transport = transport ?? _defaultTransport,
       _multipartTransport =
           multipartTransport ?? _defaultMultipartTransport;

  final String _baseUrl;
  final String? Function()? tokenProvider;
  final JsonTransport _transport;
  final MultipartTransport _multipartTransport;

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

  /// Sube un solo archivo como `multipart/form-data` con POST:
  /// construye el cuerpo con [buildMultipartBody] (un campo de
  /// archivo llamado [field]) y lo manda con [contentType].
  ///
  /// Es el transporte de la foto del producto:
  /// `POST /products/<id>/photo` con el campo `photo` y la imagen
  /// ya convertida a WebP (`image/webp`). El cuerpo de la respuesta
  /// se interpreta igual que en [request].
  Future<ApiResponse> uploadFile(
    String path, {
    required String field,
    required String filename,
    required Uint8List bytes,
    required String contentType,
    bool auth = true,
  }) async {
    final boundary =
        '----tienditaMX${DateTime.now().microsecondsSinceEpoch.toRadixString(16)}';
    final body = buildMultipartBody(
      boundary: boundary,
      field: field,
      filename: filename,
      bytes: bytes,
      contentType: contentType,
    );

    final requestHeaders = <String, String>{
      'Content-Type': 'multipart/form-data; boundary=$boundary',
    };
    if (auth) {
      final token = tokenProvider?.call();
      if (token != null && token.isNotEmpty) {
        requestHeaders['Authorization'] = 'Bearer $token';
      }
    }

    final url = resolve(path);
    try {
      final result = await _multipartTransport(
        'POST',
        url,
        requestHeaders,
        body,
      );
      return ApiResponse(statusCode: result.statusCode, body: result.body);
    } on ApiException {
      rethrow;
    } catch (error) {
      throw _mapTransportError(error);
    }
  }

  /// Arma el cuerpo `multipart/form-data` de un solo archivo:
  ///
  /// ```
  /// --<boundary>
  /// Content-Disposition: form-data; name="<field>"; filename="<filename>"
  /// Content-Type: <contentType>
  ///
  /// <bytes>
  /// --<boundary>--
  /// ```
  static Uint8List buildMultipartBody({
    required String boundary,
    required String field,
    required String filename,
    required Uint8List bytes,
    required String contentType,
  }) {
    final safeField = field.replaceAll(RegExp(r'["\r\n]'), '_');
    final safeFilename = filename.replaceAll(RegExp(r'["\r\n]'), '_');
    final builder = BytesBuilder(copy: false);
    builder.add(utf8.encode('--$boundary\r\n'));
    builder.add(
      utf8.encode(
        'Content-Disposition: form-data; name="$safeField"; '
        'filename="$safeFilename"\r\n',
      ),
    );
    builder.add(utf8.encode('Content-Type: $contentType\r\n\r\n'));
    builder.add(bytes);
    builder.add(utf8.encode('\r\n--$boundary--\r\n'));
    return builder.takeBytes();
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

  /// Transporte real de archivos con HttpClient. Subir una foto
  /// puede tardar más que una consulta JSON, así que el timeout
  /// es de 60 segundos en lugar de 15.
  static Future<({int statusCode, String body})> _defaultMultipartTransport(
    String method,
    Uri url,
    Map<String, String> headers,
    Uint8List body,
  ) async {
    final client = HttpClient();
    try {
      final request = await client
          .openUrl(method, url)
          .timeout(const Duration(seconds: 60));

      headers.forEach(request.headers.set);
      request.contentLength = body.length;
      request.add(body);

      final response = await request
          .close()
          .timeout(const Duration(seconds: 60));
      final text = await response
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 60));

      return (statusCode: response.statusCode, body: text);
    } finally {
      client.close(force: true);
    }
  }
}
