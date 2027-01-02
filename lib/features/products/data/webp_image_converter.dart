import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show compute;
import 'package:image/image.dart' as img;

/// Imagen de producto ya convertida a WebP, lista para subir a
/// `POST /products/{id}/photo`.
class ConvertedProductImage {
  const ConvertedProductImage({
    required this.bytes,
    required this.fileName,
    required this.width,
    required this.height,
    required this.sourceSizeBytes,
  });

  /// Bytes del archivo WebP (empiezan con `RIFF....WEBP`).
  final Uint8List bytes;

  /// Nombre de archivo con extensión `.webp` (deriva del archivo
  /// original, sin espacios ni acentos).
  final String fileName;

  /// Dimensiones del WebP ya convertido (tras limitar el tamaño).
  final int width;
  final int height;

  /// Tamaño en bytes del archivo original elegido.
  final int sourceSizeBytes;

  /// Tamaño en bytes del WebP resultante.
  int get sizeBytes => bytes.length;

  /// `1200×900`, para mostrarlo en la vista previa.
  String get dimensionsLabel => '$width×$height';

  /// El WebP en base64 (sin prefijo `data:`), listo para enviarlo
  /// a la API como único parámetro `photo`:
  /// `POST /products/{id}/photo` con `{"photo": "<base64>"}`.
  String get base64 => base64Encode(bytes);
}

/// Convierte la foto elegida por el administrador a WebP antes de
/// subirla a la API, con el paquete `image` (Dart puro, sin
/// dependencias nativas de Windows):
///
/// 1. Decodifica el archivo original (JPG, PNG, BMP, GIF o WebP).
/// 2. Endereza la foto si trae orientación EXIF (fotos de celular).
/// 3. La reduce para que el lado mayor no pase de [maxDimension]
///    (1200 px por defecto: la foto se ve en tarjetas de ~200 px).
/// 4. La codifica como WebP con pérdida a [quality] 80.
///
/// La conversión pesada corre con [convertAsync] en un isolate
/// (`compute`) para no congelar la pantalla; [convert] es la
/// versión síncrona (útil en pruebas). Una imagen que ya era WebP
/// se vuelve a codificar igual: así siempre se manda un WebP
/// normalizado y de tamaño conocido.
///
/// Si el archivo no se puede leer o el resultado no es un WebP
/// válido, lanza [FormatException] con un mensaje para el usuario.
class WebpImageConverter {
  const WebpImageConverter({
    this.maxDimension = 1200,
    this.quality = 80,
    this.method = 4,
  });

  /// Lado mayor máximo del WebP resultante, en píxeles.
  final int maxDimension;

  /// Calidad lossy del WebP (0-100). 80 mantiene el detalle de la
  /// foto y reduce mucho el tamaño frente al JPG/PNG original.
  final int quality;

  /// Esfuerzo de compresión lossy del codificador (0-6). 4 es el
  /// equilibrio habitual entre velocidad y tamaño.
  final int method;

  /// Convierte [sourceBytes] a WebP en el isolate actual.
  ConvertedProductImage convert(Uint8List sourceBytes, {String sourceName = ''}) {
    if (sourceBytes.isEmpty) {
      throw const FormatException(
        'El archivo de imagen está vacío. Elige otra foto.',
      );
    }

    img.Image? decoded;
    try {
      decoded = img.decodeImage(sourceBytes);
    } catch (_) {
      decoded = null;
    }
    if (decoded == null) {
      throw const FormatException(
        'No se pudo leer la imagen. Usa un archivo JPG, PNG, BMP o '
        'WebP válido.',
      );
    }

    var image = img.bakeOrientation(decoded);
    final longestSide = math.max(image.width, image.height);
    if (maxDimension > 0 && longestSide > maxDimension) {
      image = image.width >= image.height
          ? img.copyResize(image, width: maxDimension)
          : img.copyResize(image, height: maxDimension);
    }

    final Uint8List bytes;
    try {
      bytes = img.encodeWebP(
        image,
        lossless: false,
        quality: quality,
        method: method,
      );
    } catch (_) {
      throw const FormatException(
        'No se pudo convertir la imagen a WebP. Inténtalo con otra foto.',
      );
    }

    if (!isWebp(bytes)) {
      throw const FormatException(
        'La conversión a WebP no generó un archivo válido. '
        'Inténtalo con otra foto.',
      );
    }

    return ConvertedProductImage(
      bytes: bytes,
      fileName: webpFileNameFor(sourceName),
      width: image.width,
      height: image.height,
      sourceSizeBytes: sourceBytes.length,
    );
  }

  /// Convierte [sourceBytes] a WebP en un isolate separado para no
  /// bloquear la interfaz mientras se decodifica/codifica la foto.
  Future<ConvertedProductImage> convertAsync(
    Uint8List sourceBytes, {
    String sourceName = '',
  }) {
    return compute(
      _convertJob,
      _WebpJob(
        bytes: sourceBytes,
        sourceName: sourceName,
        maxDimension: maxDimension,
        quality: quality,
        method: method,
      ),
    );
  }

  /// Verdadero si [bytes] es un contenedor WebP (`RIFF....WEBP`).
  static bool isWebp(Uint8List bytes) {
    if (bytes.length < 12) return false;
    return String.fromCharCodes(bytes.sublist(0, 4)) == 'RIFF' &&
        String.fromCharCodes(bytes.sublist(8, 12)) == 'WEBP';
  }
}

/// Nombre de archivo `.webp` para una foto original: conserva solo
/// letras/números/guiones en minúsculas y pone `producto.webp` si
/// el nombre original no sirve (p. ej. `Foto del Queso.JPG` →
/// `foto-del-queso.webp`).
String webpFileNameFor(String sourceName) {
  var base = sourceName.trim().replaceAll(r'\', '/');
  final slash = base.lastIndexOf('/');
  if (slash >= 0) base = base.substring(slash + 1);
  final dot = base.lastIndexOf('.');
  if (dot > 0) base = base.substring(0, dot);
  final slug = base
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  return '${slug.isEmpty ? 'producto' : slug}.webp';
}

/// Paquete de trabajo para correr la conversión en otro isolate.
class _WebpJob {
  const _WebpJob({
    required this.bytes,
    required this.sourceName,
    required this.maxDimension,
    required this.quality,
    required this.method,
  });

  final Uint8List bytes;
  final String sourceName;
  final int maxDimension;
  final int quality;
  final int method;
}

/// Punto de entrada del isolate de [WebpImageConverter.convertAsync]
/// (debe ser una función de nivel superior para `compute`).
ConvertedProductImage _convertJob(_WebpJob job) {
  return WebpImageConverter(
    maxDimension: job.maxDimension,
    quality: job.quality,
    method: job.method,
  ).convert(job.bytes, sourceName: job.sourceName);
}
