import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';

/// Resuelve la URL de la foto de un producto: si ya es absoluta
/// (`http…`) se usa tal cual; si es relativa (`/uploads/…`) se une
/// a la URL base de la API. Regresa null cuando no hay foto.
String? resolveProductImageUrl(String? rawUrl, String baseUrl) {
  final raw = rawUrl?.trim();
  if (raw == null || raw.isEmpty) return null;
  if (raw.startsWith('http://') || raw.startsWith('https://')) return raw;
  if (baseUrl.isEmpty) return raw;
  final base = baseUrl.endsWith('/')
      ? baseUrl.substring(0, baseUrl.length - 1)
      : baseUrl;
  final path = raw.startsWith('/') ? raw.substring(1) : raw;
  return '$base/$path';
}

/// Miniatura cuadrada de la foto de un producto, con marcador
/// cuando el producto no tiene foto o esta no carga.
///
/// [cacheBuster] se agrega como `?v=<n>` a la URL: tras subir una
/// foto nueva la dirección puede no cambiar, y sin esto la app
/// seguiría mostrando la imagen cacheada anterior.
class ProductThumbnail extends StatelessWidget {
  const ProductThumbnail({
    super.key,
    required this.imageUrl,
    this.baseUrl = '',
    this.size = 56,
    this.cacheBuster,
  });

  /// URL tal como viene en el producto (absoluta o relativa).
  final String? imageUrl;

  /// URL base de la API para resolver imágenes relativas.
  final String baseUrl;

  /// Lado del cuadrado de la miniatura.
  final double size;

  /// Versión de la foto para invalidar la caché (`?v=<n>`).
  final int? cacheBuster;

  String? get _resolvedUrl {
    final resolved = resolveProductImageUrl(imageUrl, baseUrl);
    if (resolved == null || cacheBuster == null) return resolved;
    final withoutQuery = resolved.split('?').first.split('#').first;
    return '$withoutQuery?v=$cacheBuster';
  }

  Widget _placeholder() {
    return Container(
      width: size,
      height: size,
      color: BrandColors.navySoft,
      child: Icon(
        Icons.inventory_2_outlined,
        color: BrandColors.navyPrimary,
        size: size * 0.45,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final url = _resolvedUrl;
    if (url == null) return _placeholder();

    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Image.network(
        url,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) => _placeholder(),
        loadingBuilder: (context, child, progress) {
          if (progress == null) return child;
          return Container(
            width: size,
            height: size,
            color: BrandColors.navySoft,
            child: const Center(
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: BrandColors.navyPrimary,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
