import '../../../core/api/api_client.dart';
import '../../../core/api/api_errors.dart';
import '../../pos/domain/catalog_models.dart';
import '../domain/product_input.dart';
import 'webp_image_converter.dart';

/// Servicio de administración de productos contra la API (solo
/// administrador):
///
/// - `POST /products`: registra un producto nuevo.
/// - `PUT /products/{id}`: modifica un producto existente (si la
///   API responde 405 se reintenta con `PATCH`).
/// - `POST /products/{id}/photo`: sube la foto del producto ya
///   convertida a WebP por `WebpImageConverter` y después a
///   base64, como único parámetro `photo` del cuerpo JSON:
///   `{"photo": "<base64>"}`.
///
/// El parseo de las respuestas es tolerante, como en el resto de la
/// app: el producto puede venir plano o envuelto en
/// `product`/`data`.
class ProductsApiService {
  ProductsApiService({required ApiClient client}) : _client = client;

  final ApiClient _client;

  /// URL base de la API (para resolver imágenes relativas).
  String get baseUrl => _client.baseUrl;

  /// Único parámetro que se envía al subir la foto: el WebP en
  /// base64 (`ConvertedProductImage.base64`).
  static const String photoField = 'photo';

  /// Registra un producto nuevo y regresa el producto de la API.
  ///
  /// El id devuelto es el que se usa después para subir la foto,
  /// así que si la respuesta no trae id se lanza [ApiException]
  /// en lugar de fingir un alta completa.
  Future<PosProduct> createProduct(ProductInput input) async {
    final response = await _client.post('/products', body: input.toJson());
    if (!response.isSuccess) {
      throw mapApiError(response, resource: 'registrar el producto');
    }
    final product = _parseProduct(response, input);
    if (product.id.isEmpty) {
      throw ApiException(
        'La API registró el producto pero no devolvió su id; sin id '
        'no se puede subir la foto. Revisa el producto en el listado '
        'antes de continuar.',
        statusCode: response.statusCode,
      );
    }
    return product;
  }

  /// Modifica el producto [id] (precio, stock, categoría, etc.).
  ///
  /// [existing] solo se usa si la API acepta el cambio pero no
  /// devuelve el producto actualizado: conserva el id y la foto
  /// conocidos en lugar de perderlos.
  Future<PosProduct> updateProduct(
    String id,
    ProductInput input, {
    PosProduct? existing,
  }) async {
    final path = '/products/${_encodeId(id)}';
    var response = await _client.put(path, body: input.toJson());
    if (response.statusCode == 405) {
      // Algunos backends solo aceptan PATCH para actualizar.
      response = await _client.patch(path, body: input.toJson());
    }
    if (!response.isSuccess) {
      throw mapApiError(response, resource: 'actualizar el producto');
    }

    final parsed = _parseProduct(response, input);
    if (parsed.id.isNotEmpty) return parsed;
    return PosProduct(
      id: id.trim(),
      name: input.name.trim(),
      price: input.price,
      categoryId: input.categoryId ?? existing?.categoryId,
      stock: input.stock ?? existing?.stock,
      barcode: input.barcode ?? existing?.barcode,
      isByPiece: input.isByPiece,
      measureUnit: input.measureUnit,
      imageUrl: existing?.imageUrl,
    );
  }

  /// Sube la foto a `POST /products/{id}/photo`: el WebP ya
  /// convertido se manda en base64 como único parámetro `photo`
  /// del cuerpo JSON (`{"photo": "<base64>"}`), sin ningún otro
  /// dato (ni nombre de archivo ni tipo de contenido).
  ///
  /// Regresa el producto actualizado si la API lo devuelve en la
  /// respuesta (para leer ahí la URL de la foto), o null si la
  /// respuesta viene vacía/sin el producto.
  Future<PosProduct?> uploadProductPhoto({
    required String productId,
    required ConvertedProductImage image,
  }) async {
    if (productId.trim().isEmpty) {
      throw const ApiException(
        'El producto aún no tiene id, así que no se puede subir la foto.',
      );
    }

    final response = await _client.post(
      '/products/${_encodeId(productId)}/photo',
      body: {photoField: image.base64},
    );
    if (!response.isSuccess) {
      throw mapApiError(response, resource: 'subir la foto del producto');
    }

    final json = response.json;
    if (json == null) return null;
    final source = _productSource(json);
    if (source == null) return null;
    final product = PosProduct.fromJson(source);
    // Una respuesta sin id ni nombre no es el producto: se ignora
    // para no pisar los datos conocidos con valores por defecto.
    if (product.id.isEmpty && product.name == 'Sin nombre') return null;
    return product;
  }

  /// Extrae el mapa del producto de una respuesta que puede venir
  /// plana o envuelta en `product`/`data`. Regresa null si el
  /// cuerpo no parece un producto.
  Map<String, dynamic>? _productSource(Map<String, dynamic> json) {
    final nested = json['product'] ?? json['data'];
    final source = nested is Map
        ? Map<String, dynamic>.from(nested)
        : json;
    const looksLikeProduct = [
      'id',
      'product_id',
      'name',
      'nombre',
      'photo',
      'image_url',
      'photo_url',
    ];
    if (!looksLikeProduct.any(source.containsKey)) return null;
    return source;
  }

  /// Parsea el producto de [response]; si el cuerpo no lo trae,
  /// arma uno con los datos capturados (id vacío: quien llama
  /// decide si eso es aceptable).
  PosProduct _parseProduct(ApiResponse response, ProductInput input) {
    final json = response.json;
    if (json != null) {
      final source = _productSource(json);
      if (source != null) return PosProduct.fromJson(source);
    }
    return PosProduct(
      id: '',
      name: input.name.trim(),
      price: input.price,
      categoryId: input.categoryId,
      stock: input.stock,
      barcode: input.barcode,
      isByPiece: input.isByPiece,
      measureUnit: input.measureUnit,
    );
  }

  String _encodeId(String id) => Uri.encodeQueryComponent(id.trim());
}
