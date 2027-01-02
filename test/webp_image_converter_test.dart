import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import 'package:tienditamx_app/features/products/data/webp_image_converter.dart';

/// PNG/JPG sintético con un degradado, generado con el mismo
/// paquete que usa la conversión (Dart puro).
Uint8List _png(int width, int height) {
  final image = img.Image(width: width, height: height);
  for (final pixel in image) {
    pixel
      ..r = pixel.x % 256
      ..g = pixel.y % 256
      ..b = 128;
  }
  return img.encodePng(image);
}

Uint8List _jpg(int width, int height) {
  final image = img.Image(width: width, height: height);
  for (final pixel in image) {
    pixel
      ..r = 200
      ..g = pixel.x % 256
      ..b = pixel.y % 256;
  }
  return img.encodeJpg(image, quality: 90);
}

void main() {
  group('WebpImageConverter', () {
    const converter = WebpImageConverter();

    test('convierte un PNG a un WebP válido conservando el tamaño', () {
      final source = _png(120, 80);

      final result = converter.convert(source, sourceName: 'foto.png');

      expect(WebpImageConverter.isWebp(result.bytes), isTrue);
      expect(result.width, 120);
      expect(result.height, 80);
      expect(result.fileName, 'foto.webp');
      expect(result.sourceSizeBytes, source.length);
    });

    test('convierte un JPG (formato típico de foto) a WebP', () {
      final result = converter.convert(_jpg(64, 48), sourceName: 'Foto.JPG');

      expect(WebpImageConverter.isWebp(result.bytes), isTrue);
      expect(result.dimensionsLabel, '64×48');
      expect(result.fileName, 'foto.webp');
    });

    test('reduce las fotos grandes a 1200 px del lado mayor', () {
      final result = converter.convert(_png(1600, 800));

      expect(result.width, 1200);
      expect(result.height, 600);
      expect(WebpImageConverter.isWebp(result.bytes), isTrue);
    });

    test('un WebP ya convertido se vuelve a codificar como WebP', () {
      final first = converter.convert(_png(40, 40));
      final second = converter.convert(first.bytes, sourceName: 'foto.webp');

      expect(WebpImageConverter.isWebp(second.bytes), isTrue);
      expect(second.width, 40);
    });

    test('rechaza archivos vacíos o que no son imagen', () {
      expect(
        () => converter.convert(Uint8List(0)),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('vacío'),
          ),
        ),
      );
      expect(
        () => converter.convert(Uint8List.fromList([1, 2, 3, 4, 5])),
        throwsA(isA<FormatException>()),
      );
    });

    test('base64 es el WebP codificado, sin prefijo data:', () {
      final result = converter.convert(_png(24, 16));

      expect(result.base64, base64Encode(result.bytes));
      expect(result.base64, isNot(startsWith('data:')));
      expect(base64Decode(result.base64), result.bytes);
      expect(WebpImageConverter.isWebp(base64Decode(result.base64)), isTrue);
    });

    test('isWebp valida la firma RIFF/WEBP', () {
      final webp = converter.convert(_png(8, 8)).bytes;
      expect(WebpImageConverter.isWebp(webp), isTrue);
      expect(WebpImageConverter.isWebp(_png(8, 8)), isFalse);
      expect(WebpImageConverter.isWebp(Uint8List(4)), isFalse);
    });
  });

  group('webpFileNameFor', () {
    test('normaliza nombres con espacios, ruta y extensión', () {
      expect(webpFileNameFor('Foto del Queso.JPG'), 'foto-del-queso.webp');
      expect(webpFileNameFor(r'C:\fotos\img_001.png'), 'img-001.webp');
      expect(webpFileNameFor('/home/user/foto final.jpeg'), 'foto-final.webp');
      expect(webpFileNameFor('ya-es.webp'), 'ya-es.webp');
    });

    test('sin nombre útil usa producto.webp', () {
      expect(webpFileNameFor(''), 'producto.webp');
      expect(webpFileNameFor('   '), 'producto.webp');
      expect(webpFileNameFor('.png'), 'producto.webp');
    });
  });
}
