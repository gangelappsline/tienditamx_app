import 'dart:convert';
import 'dart:io';

/// Almacenamiento local del correo recordado en el login.
///
/// tienditaMX es autosustentable: guarda sus datos en la propia
/// computadora (carpeta de aplicación del usuario en Windows),
/// sin depender de un servidor ni de internet.
/// Por seguridad aquí solo se guarda el correo, nunca la contraseña.
///
/// La lectura/escritura es síncrona a propósito: es un archivo
/// diminuto y así el correo recordado está disponible antes del
/// primer cuadro de la pantalla de login.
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

  /// Correo guardado con "Recuérdame", si existe.
  String? readRememberedEmail() {
    try {
      final file = _sessionFile();
      if (!file.existsSync()) return null;
      final decoded = jsonDecode(file.readAsStringSync());
      if (decoded is Map<String, dynamic>) {
        final email = decoded['rememberedEmail'];
        if (email is String && email.trim().isNotEmpty) return email;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  void saveRememberedEmail(String email) {
    try {
      final file = _sessionFile();
      file.writeAsStringSync(
        jsonEncode({'rememberedEmail': email.trim()}),
        flush: true,
      );
    } catch (_) {
      // Si no se puede escribir, el login sigue funcionando sin recordar.
    }
  }

  void clearRememberedEmail() {
    try {
      final file = _sessionFile();
      if (file.existsSync()) file.deleteSync();
    } catch (_) {
      // Nada que limpiar.
    }
  }
}
