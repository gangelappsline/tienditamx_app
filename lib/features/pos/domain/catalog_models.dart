/// Modelos del catálogo del punto de venta.
///
/// El parseo es tolerante a las variantes más comunes de la API
/// (nombres en inglés/español, números como texto o como número,
/// usuario de categoría anidado o plano), para no romperse si el
/// backend ajusta el formato.
class ProductCategory {
  const ProductCategory({required this.id, required this.name});

  /// Id como texto (la API puede mandarlo numérico).
  final String id;
  final String name;

  factory ProductCategory.fromJson(Map<String, dynamic> json) {
    return ProductCategory(
      id: _asString(json['id'] ?? json['category_id'] ?? json['slug']) ?? '',
      name:
          _asString(json['name'] ?? json['nombre'] ?? json['title']) ??
          'Sin nombre',
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ProductCategory && other.id == id && other.name == name;

  @override
  int get hashCode => Object.hash(id, name);
}

class PosProduct {
  const PosProduct({
    required this.id,
    required this.name,
    required this.price,
    this.categoryId,
    this.stock,
    this.imageUrl,
    this.barcode,
  });

  final String id;
  final String name;

  /// Precio unitario.
  final double price;

  final String? categoryId;

  /// Existencias conocidas (null si la API no las reporta).
  final int? stock;

  /// Tal como viene en la JSON: absoluta (http…) o relativa (/uploads/…).
  final String? imageUrl;
  final String? barcode;

  bool get isOutOfStock => stock != null && stock! <= 0;

  factory PosProduct.fromJson(Map<String, dynamic> json) {
    final category = json['category'] ?? json['categoria'];
    final categoryId =
        _asString(json['category_id'] ?? json['categoryId'] ?? json['categoria_id']) ??
        (category is Map
            ? _asString(category['id'] ?? category['category_id'])
            : null);

    return PosProduct(
      id: _asString(json['id'] ?? json['product_id'] ?? json['sku']) ?? '',
      name:
          _asString(json['name'] ?? json['nombre'] ?? json['title']) ??
          'Sin nombre',
      price: _asDouble(
        json['price'] ?? json['precio'] ?? json['cost'] ?? json['amount'],
      ),
      categoryId: categoryId,
      stock: _asInt(json['stock'] ?? json['existencia'] ?? json['inventory']),
      imageUrl: _asString(
        json['image_url'] ??
            json['image'] ??
            json['imagen'] ??
            json['thumbnail'] ??
            json['photo_url'],
      ),
      barcode: _asString(json['barcode'] ?? json['codigo_barras'] ?? json['code']),
    );
  }
}

String? _asString(Object? value) {
  if (value == null) return null;
  final text = value.toString().trim();
  return text.isEmpty ? null : text;
}

double _asDouble(Object? value) {
  if (value is num) return value.toDouble();
  if (value is String) {
    return double.tryParse(value.replaceAll(',', '')) ?? 0;
  }
  return 0;
}

int? _asInt(Object? value) {
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value);
  return null;
}
