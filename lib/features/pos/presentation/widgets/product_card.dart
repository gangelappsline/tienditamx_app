import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/format.dart';
import '../../domain/catalog_models.dart';

/// Tarjeta de un producto en el grid del punto de venta.
/// Tocar la tarjeta (o el botón +) lo agrega a la canasta.
class ProductCard extends StatelessWidget {
  const ProductCard({
    super.key,
    required this.product,
    required this.onTap,
    this.categoryName,
    this.imageBaseUrl = '',
    this.inCartQuantity = 0,
  });

  final PosProduct product;
  final VoidCallback? onTap;
  final String? categoryName;

  /// URL base de la API para resolver imágenes relativas.
  final String imageBaseUrl;

  /// Cuántas unidades hay en la canasta (para la etiqueta ×N).
  final int inCartQuantity;

  String? get _resolvedImageUrl {
    final raw = product.imageUrl;
    if (raw == null || raw.isEmpty) return null;
    if (raw.startsWith('http://') || raw.startsWith('https://')) return raw;
    if (imageBaseUrl.isEmpty) return raw;
    final path = raw.startsWith('/') ? raw.substring(1) : raw;
    return '$imageBaseUrl/$path';
  }

  @override
  Widget build(BuildContext context) {
    final outOfStock = product.isOutOfStock;
    final imageUrl = _resolvedImageUrl;

    return Opacity(
      opacity: outOfStock ? 0.55 : 1,
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: outOfStock ? null : onTap,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: BrandColors.outline),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Imagen (o marcador si el producto no tiene foto).
                SizedBox(
                  height: 104,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ClipRRect(
                        borderRadius: const BorderRadius.only(
                          topLeft: Radius.circular(17),
                          topRight: Radius.circular(17),
                        ),
                        child: imageUrl == null
                            ? const _ImagePlaceholder()
                            : Image.network(
                                imageUrl,
                                fit: BoxFit.cover,
                                // Sin cache innecesaria entre lo mismo.
                                errorBuilder: (context, error, stackTrace) =>
                                    const _ImagePlaceholder(),
                                loadingBuilder: (context, child, progress) {
                                  if (progress == null) return child;
                                  return const ColoredBox(
                                    color: BrandColors.navySoft,
                                    child: Center(
                                      child: SizedBox(
                                        width: 22,
                                        height: 22,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2.5,
                                          color: BrandColors.navyPrimary,
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                      ),
                      if (inCartQuantity > 0)
                        Positioned(
                          top: 8,
                          right: 8,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: BrandColors.pink,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 4,
                              ),
                              child: Text(
                                '×$inCartQuantity en canasta',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),

                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          product.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF111A33),
                            height: 1.2,
                          ),
                        ),
                        if (categoryName != null) ...[
                          const SizedBox(height: 3),
                          Text(
                            categoryName!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              color: BrandColors.textSecondary,
                            ),
                          ),
                        ],
                        const Spacer(),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                formatMoney(product.price),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                  color: BrandColors.navy,
                                ),
                              ),
                            ),
                            Material(
                              color: outOfStock
                                  ? const Color(0xFFE3E8F2)
                                  : BrandColors.pink,
                              shape: const CircleBorder(),
                              child: IconButton(
                                tooltip: outOfStock
                                    ? 'Agotado'
                                    : 'Agregar a la canasta',
                                icon: const Icon(
                                  Icons.add,
                                  color: Colors.white,
                                  size: 20,
                                ),
                                padding: const EdgeInsets.all(7),
                                constraints: const BoxConstraints(),
                                onPressed: outOfStock ? null : onTap,
                              ),
                            ),
                          ],
                        ),
                        if (product.stock != null) ...[
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Icon(
                                Icons.circle,
                                size: 8,
                                color: outOfStock
                                    ? BrandColors.error
                                    : BrandColors.success,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                outOfStock
                                    ? 'Agotado'
                                    : 'Stock: ${product.stock}',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: outOfStock
                                      ? BrandColors.error
                                      : BrandColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ImagePlaceholder extends StatelessWidget {
  const _ImagePlaceholder();

  @override
  Widget build(BuildContext context) {
    return const ColoredBox(
      color: BrandColors.navySoft,
      child: Center(
        child: Icon(
          Icons.inventory_2_outlined,
          size: 40,
          color: BrandColors.navyPrimary,
        ),
      ),
    );
  }
}
