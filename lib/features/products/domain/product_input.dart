import '../../pos/domain/catalog_models.dart';
import '../../pos/domain/measure.dart';

/// Datos capturados en el formulario de alta/edición de un producto,
/// listos para enviar a la API (`POST /products` y
/// `PUT /products/{id}`).
///
/// Los campos opcionales (categoría, stock y código de barras) solo
/// se incluyen en el JSON cuando tienen valor: así un formulario
/// "sin categoría" o "sin stock conocido" no manda claves vacías
/// que la API pudiera rechazar.
class ProductInput {
  const ProductInput({
    required this.name,
    required this.price,
    this.categoryId,
    this.stock,
    this.barcode,
    this.isByPiece = true,
    this.measureUnit,
  });

  /// Nombre visible del producto (se recorta al enviarlo).
  final String name;

  /// Precio unitario. En productos por pieza es el precio de cada
  /// pieza; en productos a granel es el precio por kilogramo o por
  /// litro (convención del punto de venta, ver `measure.dart`).
  final double price;

  /// Id de la categoría elegida, o null si quedó "Sin categoría".
  final String? categoryId;

  /// Existencias conocidas, o null si no se llevan (no se envía).
  final int? stock;

  /// Código de barras, o null si no aplica.
  final String? barcode;

  /// Si el producto se vende por pieza (`is_by_piece = 1`). Cuando
  /// es false se vende pesado o medido (`is_by_piece = 0`).
  final bool isByPiece;

  /// Unidad del precio en productos a granel (`g`, `kg`, `ml`, `L`);
  /// se ignora cuando el producto es por pieza.
  final MeasureUnit? measureUnit;

  /// Precarga el formulario a partir de un producto existente.
  factory ProductInput.fromProduct(PosProduct product) {
    return ProductInput(
      name: product.name,
      price: product.price,
      categoryId: product.categoryId,
      stock: product.stock,
      barcode: product.barcode,
      isByPiece: product.isByPiece,
      measureUnit: product.measureUnit,
    );
  }

  /// Cuerpo JSON para `POST /products` / `PUT /products/{id}`.
  Map<String, dynamic> toJson() {
    final trimmedBarcode = barcode?.trim();
    final unit = isByPiece ? null : measureUnit;
    final category = categoryId?.trim();

    return <String, dynamic>{
      'name': name.trim(),
      'price': price,
      if (category != null && category.isNotEmpty)
        'category_id': _idValue(category),
      if (stock != null) 'stock': stock,
      if (trimmedBarcode != null && trimmedBarcode.isNotEmpty)
        'barcode': trimmedBarcode,
      'is_by_piece': isByPiece ? 1 : 0,
      if (unit != null) 'unit': unit.shortLabel,
    };
  }
}

/// Convierte un id de texto (`"3"`) al entero equivalente cuando se
/// puede, para que el `category_id` viaje como número si la API lo
/// espera así; si no es numérico se manda tal cual.
Object _idValue(String id) {
  final trimmed = id.trim();
  return int.tryParse(trimmed) ?? trimmed;
}

/// Parsea el precio tecleado por el administrador aceptando los
/// formatos habituales en México: `$1,234.50`, `1234.50`, `120,50`
/// y `120`. Regresa null si no es un número válido.
double? parseProductPrice(String text) {
  var normalized = text.trim().replaceAll('\$', '').replaceAll(' ', '');
  if (normalized.isEmpty) return null;
  if (normalized.contains(',') && normalized.contains('.')) {
    // 1,234.50: la coma es separador de miles.
    normalized = normalized.replaceAll(',', '');
  } else if (normalized.contains(',')) {
    // 120,50: la coma es el decimal.
    normalized = normalized.replaceAll(',', '.');
  }
  return double.tryParse(normalized);
}

/// Parsea el stock tecleado. El texto vacío significa "sin stock
/// conocido" y regresa null; un valor no entero también regresa
/// null (la validación del formulario distingue ambos casos).
int? parseProductStock(String text) {
  final trimmed = text.trim();
  if (trimmed.isEmpty) return null;
  return int.tryParse(trimmed);
}
