import 'measure.dart';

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
    this.presentation,
    this.barcode,
    this.isByPiece = true,
    this.measureFamily,
    this.measureUnit,
  });

  final String id;
  final String name;

  /// Precio unitario. En productos por pieza es el precio de cada
  /// pieza; en productos a granel (`isByPiece == false`) es el
  /// precio por kilogramo o por litro (ver [MeasureSelection]).
  final double price;

  /// Si el producto se vende por pieza (`is_by_piece` de la API:
  /// 1/true). Cuando es false/0 el producto se vende pesado o
  /// medido y al seleccionarlo hay que capturar la cantidad total
  /// en gramos/kilogramos o mililitros/litros.
  final bool isByPiece;

  /// Verdadero si no se vende por pieza: hay que capturar gramos,
  /// kilogramos, mililitros o litros al agregarlo a la canasta.
  bool get isMeasured => !isByPiece;

  /// Familia de medida conocida del producto, si la API la reporta
  /// (campo `unit`/`unidad`/…); null si no viene especificada, en
  /// cuyo caso el cajero la elige en el diálogo de cantidad.
  final MeasureFamily? measureFamily;

  /// Unidad preferida del producto si la API la especifica
  /// (p. ej. `kg` o `ml`); null si no viene especificada.
  final MeasureUnit? measureUnit;

  final String? categoryId;

  /// Existencias conocidas (null si la API no las reporta).
  final int? stock;

  /// Tal como viene en la JSON: absoluta (`http…/storage/products/…`)
  /// o relativa (`/uploads/…`).
  final String? imageUrl;

  /// Presentación del producto según la API (`600 ml`, `2 L`,
  /// `por kg`…): ayuda a distinguir productos que comparten nombre.
  final String? presentation;
  final String? barcode;

  bool get isOutOfStock => stock != null && stock! <= 0;

  factory PosProduct.fromJson(Map<String, dynamic> json) {
    final category = json['category'] ?? json['categoria'];
    final categoryId =
        _asString(json['category_id'] ?? json['categoryId'] ?? json['categoria_id']) ??
        (category is Map
            ? _asString(category['id'] ?? category['category_id'])
            : null);

    final measureUnit = parseMeasureUnit(_firstOf(json, const [
      'measure_unit',
      'measurement_unit',
      'unit',
      'unidad',
      'unidad_medida',
      'medida',
      'tipo_medida',
      'weight_unit',
    ]));
    final measureFamily =
        measureUnit?.family ??
        parseMeasureFamily(_firstOf(json, const [
          'measure_family',
          'tipo_medida',
          'medida',
          'unit_type',
          'unit',
          'unidad',
        ]));

    return PosProduct(
      id: _asString(json['id'] ?? json['product_id'] ?? json['sku']) ?? '',
      name:
          _asString(json['name'] ?? json['nombre'] ?? json['title']) ??
          'Sin nombre',
      // `is_by_piece`: 1/true = por pieza (valor por defecto si el
      // campo no viene); 0/false = a granel (peso o volumen).
      isByPiece: _asBool(
        _firstOf(json, const [
          'is_by_piece',
          'isByPiece',
          'by_piece',
          'por_pieza',
          'es_por_pieza',
        ]),
        defaultValue: true,
      ),
      measureFamily: measureFamily,
      measureUnit: measureUnit,
      price: _asDouble(
        json['price'] ?? json['precio'] ?? json['cost'] ?? json['amount'],
      ),
      categoryId: categoryId,
      stock: _asInt(json['stock'] ?? json['existencia'] ?? json['inventory']),
      imageUrl: _asString(
        json['photo'] ??
            json['image_url'] ??
            json['image'] ??
            json['imagen'] ??
            json['thumbnail'] ??
            json['photo_url'],
      ),
      presentation: _asString(
        json['presentation'] ?? json['presentacion'] ?? json['format'],
      ),
      barcode: _asString(json['barcode'] ?? json['codigo_barras'] ?? json['code']),
    );
  }
}

/// Primer valor no nulo entre [keys] (para nombres de campo variantes).
Object? _firstOf(Map<String, dynamic> json, List<String> keys) {
  for (final key in keys) {
    final value = json[key];
    if (value != null) return value;
  }
  return null;
}

/// Interpreta booleanos de la API en sus variantes habituales:
/// `true/false`, `1/0` (numérico o en texto), `sí/no`. Si el valor
/// no viene o no se reconoce, regresa [defaultValue].
bool _asBool(Object? value, {required bool defaultValue}) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  if (value is String) {
    final text = value.trim().toLowerCase();
    if (const {'1', 'true', 'sí', 'si', 'yes', 'y'}.contains(text)) {
      return true;
    }
    if (const {'0', 'false', 'no', 'n'}.contains(text)) return false;
  }
  return defaultValue;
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
