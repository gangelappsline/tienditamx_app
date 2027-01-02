/// Usuario autenticado dentro de tienditaMX.
class AuthUser {
  const AuthUser({
    required this.name,
    required this.email,
    required this.role,
    this.id,
    this.token,
  });

  /// Id del usuario en el servidor (cuando viene de la API).
  final String? id;

  final String name;
  final String email;

  /// Rol en el negocio: 'Administrador', 'Cajero', etc.
  final String role;

  /// Bearer token devuelto por la API al iniciar sesión.
  /// La pantalla de login lo persiste en el almacenamiento local.
  final String? token;

  /// Verdadero si el usuario puede administrar el negocio (agregar
  /// y modificar productos, ver órdenes y reportes, etc.). La API
  /// es quien manda el rol (`role`/`rol`); aquí basta buscar
  /// "admin" sin importar mayúsculas para aceptar variantes como
  /// `Administrador`, `admin` o `ADMIN`.
  bool get isAdmin => role.trim().toLowerCase().contains('admin');

  /// Iniciales para el avatar (máximo 2 letras).
  String get initials {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return (parts.first[0] + parts[1][0]).toUpperCase();
  }
}

/// Credenciales incorrectas. El mensaje ya viene listo para mostrar.
class InvalidCredentialsException implements Exception {
  const InvalidCredentialsException(
    this.message, [
    this.title = 'No pudimos iniciar sesión',
  ]);

  final String title;
  final String message;

  @override
  String toString() => message;
}

/// Contrato de autenticación. La pantalla de login solo conoce esta
/// interfaz, así que mañana se puede cambiar la implementación
/// (base de datos local, servicio en la nube) sin tocar la UI.
abstract interface class AuthService {
  Future<AuthUser> signIn({required String email, required String password});
}

/// Autenticación 100% local (autosustentable): valida las cuentas
/// registradas en este equipo, sin internet.
///
/// TODO(fase de datos): reemplazar las cuentas demo por una base
/// local (SQLite/Drift) con contraseñas cifradas y registro de
/// empleados dado de alta desde la configuración de la tienda.
class LocalDemoAuthService implements AuthService {
  const LocalDemoAuthService();

  static const String demoEmail = 'admin@tienditamx.mx';
  static const String demoPassword = 'admin123';

  static const String cashierEmail = 'caja@tienditamx.mx';
  static const String cashierPassword = 'caja123';

  static const Map<String, ({String password, AuthUser user})> _accounts = {
    demoEmail: (
      password: demoPassword,
      user: AuthUser(
        name: 'Administración',
        email: demoEmail,
        role: 'Administrador',
      ),
    ),
    cashierEmail: (
      password: cashierPassword,
      user: AuthUser(
        name: 'Caja Principal',
        email: cashierEmail,
        role: 'Cajero',
      ),
    ),
  };

  @override
  Future<AuthUser> signIn({
    required String email,
    required String password,
  }) async {
    // Simula la pequeña espera de una validación real para dar
    // retroalimentación visual en el botón de ingreso.
    await Future<void>.delayed(const Duration(milliseconds: 800));

    final account = _accounts[email.trim().toLowerCase()];
    if (account == null || account.password != password) {
      throw const InvalidCredentialsException(
        'El correo o la contraseña no coinciden con ninguna cuenta de '
        'este equipo. Verifica tus datos e inténtalo de nuevo.',
      );
    }
    return account.user;
  }
}
