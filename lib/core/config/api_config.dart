/// Configuración de la API de tienditaMX, controlada por la variable
/// de entorno `API_URL`.
///
/// En Flutter las variables de entorno de tiempo de compilación se
/// pasan con `--dart-define`:
///
/// ```bash
/// flutter run -d windows --dart-define=API_URL=http://127.0.0.1:8000/api
/// flutter build windows --release --dart-define=API_URL=https://api.mitendita.mx/api
/// ```
///
/// Si no se define, se usa el servidor local de desarrollo.
abstract final class ApiConfig {
  static const String defaultApiUrl = 'http://127.0.0.1:8000/api';

  static const String _rawBaseUrl = String.fromEnvironment(
    'API_URL',
    defaultValue: defaultApiUrl,
  );

  /// URL base de la API, sin espacios y sin diagonales finales,
  /// lista para concatenar rutas como `/auth/login`.
  static String get apiUrl {
    var value = _rawBaseUrl.trim();
    while (value.length > 1 && value.endsWith('/')) {
      value = value.substring(0, value.length - 1);
    }
    return value.isEmpty ? defaultApiUrl : value;
  }
}
