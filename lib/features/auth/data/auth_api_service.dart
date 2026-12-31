import '../../../core/api/api_client.dart';
import '../../../core/config/api_config.dart';
import '../domain/auth_service.dart';

/// Autenticación contra la API real de tienditaMX.
///
/// Hace `POST <API_URL>/auth/login` con `{email, password}`:
/// - Con respuesta 200 guarda la información del usuario y el bearer
///   token en el [AuthUser] devuelto (la pantalla de login los
///   persiste en el almacenamiento local).
/// - Con cualquier otro código lanza el error listo para mostrarse
///   en el formulario (credenciales inválidas, datos inválidos, etc.).
///
/// La respuesta se parsea de forma tolerante a variantes comunes:
/// `access_token`/`token`, usuario anidado en `user`/`data` o plano
/// en la raíz, y campos `name`/`nombre`, `role`/`rol`, etc.
class ApiAuthService implements AuthService {
  const ApiAuthService({required ApiClient client}) : _client = client;

  factory ApiAuthService.fromEnvironment({
    String? Function()? tokenProvider,
  }) {
    return ApiAuthService(
      client: ApiClient(
        baseUrl: ApiConfig.apiUrl,
        tokenProvider: tokenProvider,
      ),
    );
  }

  final ApiClient _client;

  @override
  Future<AuthUser> signIn({
    required String email,
    required String password,
  }) async {
    final response = await _client.post(
      '/auth/login',
      body: {'email': email.trim(), 'password': password},
      auth: false,
    );

    if (response.isSuccess) {
      return _parseUser(response, fallbackEmail: email.trim());
    }
    throw _mapError(response);
  }

  AuthUser _parseUser(ApiResponse response, {required String fallbackEmail}) {
    final json = response.json;
    if (json == null) {
      throw ApiException(
        'La API respondió ${response.statusCode} pero el contenido '
        'no es un JSON válido. Revisa el endpoint /auth/login.',
        statusCode: response.statusCode,
      );
    }

    final token = _pick(json, const [
      'access_token',
      'token',
      'bearer_token',
      'accessToken',
    ])?.toString();

    if (token == null || token.isEmpty) {
      throw ApiException(
        'La API respondió ${response.statusCode} pero no incluyó el '
        'token de acceso (access_token). Revisa el endpoint /auth/login.',
        statusCode: response.statusCode,
      );
    }

    final nested = json['user'] ?? json['usuario'] ?? json['data'];
    final user = nested is Map
        ? Map<String, dynamic>.from(nested)
        : json;

    final email =
        _pick(user, const ['email', 'correo'])?.toString() ?? fallbackEmail;

    final name =
        _pick(user, const ['name', 'nombre', 'full_name', 'username'])
            ?.toString() ??
        email.split('@').first;

    final role =
        _pick(user, const ['role', 'rol', 'tipo'])?.toString() ?? 'Usuario';

    final id = _pick(user, const ['id', 'uuid', 'user_id'])?.toString();

    return AuthUser(
      id: id,
      name: name,
      email: email,
      role: role,
      token: token,
    );
  }

  ApiException _mapError(ApiResponse response) {
    final detail = _detailMessage(response.json);
    final code = response.statusCode;

    if (code == 401 || code == 403) {
      return InvalidCredentialsException(
        detail ?? 'El correo o la contraseña no coinciden con ninguna '
            'cuenta. Verifica tus datos e inténtalo de nuevo.',
      );
    }
    if (code == 422) {
      return ApiException(
        detail == null
            ? 'Algunos datos del formulario no son válidos. '
                  'Revisa el correo y la contraseña.'
            : 'Revisa los datos: $detail',
        statusCode: code,
      );
    }
    if (code == 404) {
      return ApiException(
        'No existe el endpoint POST /auth/login en ${_client.baseUrl}. '
        'Revisa la variable API_URL.',
        statusCode: code,
      );
    }
    return ApiException(
      detail ??
          'La API respondió con el código $code. Inténtalo de nuevo '
              'en unos segundos.',
      statusCode: code,
    );
  }

  /// Extrae el mensaje de error de formatos comunes (FastAPI/REST):
  /// `{"detail": "…"}`, `{"detail": [{"msg": "…"}]}`, `{"message": "…"}`.
  static String? _detailMessage(Map<String, dynamic>? json) {
    if (json == null) return null;
    final detail = json['detail'] ?? json['message'] ?? json['error'];

    if (detail is String && detail.trim().isNotEmpty) return detail.trim();

    if (detail is List) {
      final messages = <String>[];
      for (final item in detail) {
        if (item is Map && item['msg'] != null) {
          messages.add(item['msg'].toString());
        } else if (item != null) {
          messages.add(item.toString());
        }
      }
      if (messages.isNotEmpty) return messages.join(' · ');
    }
    return null;
  }

  static Object? _pick(Map<String, dynamic> map, List<String> keys) {
    for (final key in keys) {
      final value = map[key];
      if (value != null && value.toString().isNotEmpty) return value;
    }
    return null;
  }
}
