import 'api_client.dart';

/// Extrae el mensaje de error de respuestas JSON habituales de la API
/// (FastAPI / Laravel): `{"detail": "..."}`, `{"message": "..."}`,
/// `{"errors": {"phone": [...]}}` o `{"detail": [{"msg": "..."}]}`.
String? apiErrorMessage(Map<String, dynamic>? json) {
  if (json == null) return null;

  final detail = json['detail'] ?? json['message'] ?? json['error'];
  if (detail is String && detail.trim().isNotEmpty) return detail.trim();
  if (detail is List) {
    final messages = detail
        .whereType<Object?>()
        .map((item) {
          if (item is Map && item['msg'] != null) return item['msg'].toString();
          return item.toString();
        })
        .where((text) => text.trim().isNotEmpty)
        .toList();
    if (messages.isNotEmpty) return messages.join(' · ');
  }

  final errors = json['errors'];
  if (errors is Map && errors.isNotEmpty) {
    final messages = <String>[];
    errors.forEach((key, value) {
      if (value is List) {
        for (final item in value) {
          messages.add('$key: $item');
        }
      } else if (value != null) {
        messages.add('$key: $value');
      }
    });
    if (messages.isNotEmpty) return messages.join(' · ');
  }

  return null;
}

/// Traduce códigos HTTP frecuentes a mensajes listos para mostrar,
/// conservando el detalle que mande la API cuando existe.
ApiException mapApiError(
  ApiResponse response, {
  required String resource,
  String? forbiddenMessage,
}) {
  final code = response.statusCode;
  final detail = apiErrorMessage(response.json);

  if (code == 401 || code == 403) {
    return ApiException(
      forbiddenMessage ??
          'Tu sesión expiró o no tienes permiso para $resource. '
              'Vuelve a iniciar sesión.',
      statusCode: code,
    );
  }
  if (code == 404) {
    return ApiException(
      detail ??
          'La API no encontró $resource (404). Revisa que los endpoints '
              'estén disponibles en el servidor.',
      statusCode: code,
    );
  }
  if (code == 409) {
    return ApiException(
      detail ?? 'Ya existe un registro con esos datos.',
      statusCode: code,
    );
  }
  if (code == 422 || code == 400) {
    return ApiException(
      detail == null
          ? 'Algunos datos de $resource no son válidos. Revisa la información.'
          : 'Revisa los datos: $detail',
      statusCode: code,
    );
  }
  return ApiException(
    detail ??
        'La API respondió con el código $code al procesar $resource. '
            'Inténtalo de nuevo.',
    statusCode: code,
  );
}
