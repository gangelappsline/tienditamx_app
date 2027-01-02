import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

/// Foto elegida por el administrador, todavía en su formato
/// original (JPG/PNG/…): la conversión a WebP la hace
/// `WebpImageConverter` antes de subirla a la API.
class PickedProductImage {
  const PickedProductImage({required this.name, required this.bytes});

  /// Nombre del archivo elegido (para nombrar el WebP resultante).
  final String name;

  /// Contenido completo del archivo elegido.
  final Uint8List bytes;
}

/// Selector de la foto del producto. El formulario lo recibe como
/// parámetro para poder sustituirlo por un falso en pruebas (sin
/// abrir el diálogo nativo del sistema).
typedef ProductImagePicker = Future<PickedProductImage?> Function();

/// Extensiones de imagen que acepta el selector (se filtran en el
/// diálogo nativo). El WebP de salida lo genera siempre la
/// conversión previa a la subida.
const List<String> productImageExtensions = [
  'jpg',
  'jpeg',
  'png',
  'webp',
  'bmp',
  'gif',
];

/// Abre el diálogo nativo de Windows para elegir la foto del
/// producto. Regresa null si el administrador cancela.
Future<PickedProductImage?> pickProductImage() async {
  final file = await FilePicker.pickFile(
    dialogTitle: 'Elige la foto del producto',
    type: FileType.custom,
    allowedExtensions: productImageExtensions,
  );
  if (file == null) return null;
  final bytes = await file.readAsBytes();
  return PickedProductImage(name: file.name, bytes: bytes);
}
