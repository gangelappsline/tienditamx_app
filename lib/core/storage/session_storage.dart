import 'dart:convert';
import 'dart:io';

/// Almacenamiento local de la sesión de tienditaMX.
///
/// tienditaMX es autosustentable: guarda sus datos en la propia
/// computadora (carpeta de aplicación del usuario en Windows),
/// sin depender de un servidor ni de internet. Todo vive en un
/// solo archivo JSON (`.tienditamx/session.json`) con esta forma:
///
/// ```json
/// {
///   "rememberedEmail": "caja@tunegocio.mx",
///   "token": "<bearer token>",
///   "tokenType": "bearer",
///   "user": { "id": "1", "name": "...", "email": "...", "role": "..." }
/// }
/// ```
///
/// Por seguridad nunca se guarda la contraseña. Al cerrar sesión se
/// borran el token y el usuario, pero se conserva el correo recordado.
///
/// La lectura/escritura es síncrona a propósito: es un archivo
/// diminuto y así el correo recordado y el token están disponibles
/// antes del primer cuadro de la app.
class SessionStorage {
  SessionStorage();

  File _sessionFile() {
    final appData = Platform.environment['APPDATA'];
    final base = appData ?? Directory.current.path;
    final dir = Directory('$base${Platform.pathSeparator}.tienditamx');
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }
    return File('${dir.path}${Platform.pathSeparator}session.json');
  }

  Map<String, dynamic> _readAll() {
    try {
      final file = _sessionFile();
      if (!file.existsSync()) return {};
      final decoded = jsonDecode(file.readAsStringSync());
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
      return {};
    } catch (_) {
      return {};
    }
  }

  void _writeAll(Map<String, dynamic> data) {
    try {
      final file = _sessionFile();
      if (data.isEmpty) {
        if (file.existsSync()) file.deleteSync();
        return;
      }
      file.writeAsStringSync(jsonEncode(data), flush: true);
    } catch (_) {
      // Si no se puede escribir, la app sigue funcionando sin persistir.
    }
  }

  // --- Correo recordado ("Recuérdame en este equipo") ---

  /// Correo guardado con "Recuérdame", si existe.
  String? readRememberedEmail() {
    final email = _readAll()['rememberedEmail'];
    if (email is String && email.trim().isNotEmpty) return email;
    return null;
  }

  void saveRememberedEmail(String email) {
    final data = _readAll();
    data['rememberedEmail'] = email.trim();
    _writeAll(data);
  }

  void clearRememberedEmail() {
    final data = _readAll();
    data.remove('rememberedEmail');
    _writeAll(data);
  }

  // --- Sesión iniciada: bearer token + datos del usuario ---

  /// Guarda el token y la información del usuario tras un login 200.
  /// No toca el correo recordado si existía.
  void saveSession({
    required String token,
    required Map<String, dynamic> user,
    String? tokenType,
  }) {
    final data = _readAll();
    data['token'] = token;
    data['user'] = user;
    if (tokenType != null && tokenType.isNotEmpty) {
      data['tokenType'] = tokenType;
    }
    _writeAll(data);
  }

  /// Bearer token guardado, si hay sesión iniciada.
  String? readToken() {
    final token = _readAll()['token'];
    if (token is String && token.isNotEmpty) return token;
    return null;
  }

  /// Información del usuario guardada (id, nombre, correo, rol).
  Map<String, dynamic>? readSessionUser() {
    final user = _readAll()['user'];
    if (user is Map) return Map<String, dynamic>.from(user);
    return null;
  }

  /// Cierra la sesión local: borra token y usuario, pero conserva
  /// el correo recordado para precargar el formulario.
  void clearSession() {
    final data = _readAll();
    data.remove('token');
    data.remove('user');
    data.remove('tokenType');
    _writeAll(data);
  }
}
