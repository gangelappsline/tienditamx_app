import 'catalog_models.dart';
import 'measure.dart';

/// Un renglón de la canasta: producto + cantidad.
///
/// Hay dos clases de renglón:
/// - Por pieza: [quantity] es el número de piezas y
///   [measuredBaseAmount] es null.
/// - A granel (peso o volumen): [measuredBaseAmount] es la cantidad
///   total pesada/medida en gramos (peso) o mililitros (volumen),
///   [measureFamily] dice a qué familia pertenece y [quantity] es 0.
class CartItem {
  const CartItem({
    required this.product,
    this.quantity = 0,
    this.measuredBaseAmount,
    this.measureFamily,
  });

  final PosProduct product;

  /// Piezas en la canasta (0 cuando el renglón es a granel).
  final int quantity;

  /// Cantidad total a granel en unidades base (g o ml); null si el
  /// producto se vende por pieza.
  final double? measuredBaseAmount;

  /// Familia (peso/volumen) de la cantidad a granel.
  final MeasureFamily? measureFamily;

  bool get isMeasured => measuredBaseAmount != null;

  /// Familia efectiva del renglón a granel: la capturada por el
  /// cajero, o la conocida del producto, o peso como respaldo.
  MeasureFamily get effectiveMeasureFamily =>
      measureFamily ?? product.measureFamily ?? MeasureFamily.weight;

  /// Etiqueta de la cantidad a granel (`500 g`, `1.5 kg`, …);
  /// cadena vacía en renglones por pieza.
  String get measuredLabel => isMeasured
      ? formatMeasuredAmount(measuredBaseAmount!, effectiveMeasureFamily)
      : '';

  /// Importe del renglón: precio × piezas, o precio × (kg o L) si
  /// es a granel (ver la convención de precios en `measure.dart`).
  double get lineTotal => isMeasured
      ? product.price * measuredBaseAmount! / 1000
      : product.price * quantity;

  /// Cantidad que se envía a `POST /orders` en `products[].quantity`.
  /// Por pieza es un entero; a granel se expresa en kilogramos o
  /// litros (la unidad del precio), de modo que `price * quantity`
  /// coincide con [lineTotal] (p. ej. 500 g → 0.5 kg).
  num get orderQuantity => isMeasured
      ? num.parse((measuredBaseAmount! / 1000).toStringAsFixed(4))
      : quantity;

  /// Id del producto en el formato que espera la API (numérico si
  /// viene como número, texto en otro caso).
  Object get orderProductId => int.tryParse(product.id) ?? product.id;

  CartItem copyWith({
    int? quantity,
    double? measuredBaseAmount,
    MeasureFamily? measureFamily,
  }) {
    return CartItem(
      product: product,
      quantity: quantity ?? this.quantity,
      measuredBaseAmount: measuredBaseAmount ?? this.measuredBaseAmount,
      measureFamily: measureFamily ?? this.measureFamily,
    );
  }
}

/// Canasta de compra del punto de venta. El registro de la orden en
/// la API se hace al cobrar (ver [toOrderProducts]).
class ShoppingCart {
  ShoppingCart();

  /// Tasa de IVA aplicada sobre el subtotal.
  /// TODO(configuración): mover a la configuración de la tienda
  /// (autoconfigurable) cuando exista la pantalla de ajustes.
  static const double taxRate = 0.16;

  final List<CartItem> _items = [];

  List<CartItem> get items => List.unmodifiable(_items);
  bool get isEmpty => _items.isEmpty;
  bool get isNotEmpty => _items.isNotEmpty;

  /// Artículos de la canasta: las piezas suman por unidad y cada
  /// renglón a granel cuenta como un artículo (no como gramos).
  int get totalItems => _items.fold(
        0,
        (sum, item) => sum + (item.isMeasured ? 1 : item.quantity),
      );

  double get subtotal =>
      _items.fold(0.0, (sum, item) => sum + item.lineTotal);

  double get tax => subtotal * taxRate;

  double get total => subtotal + tax;

  int _indexOf(String productId) =>
      _items.indexWhere((item) => item.product.id == productId);

  /// Renglón de [productId], o null si no está en la canasta.
  CartItem? itemOf(String productId) {
    final index = _indexOf(productId);
    return index >= 0 ? _items[index] : null;
  }

  /// Agrega una unidad del producto (o suma si ya estaba).
  /// Regresa false si se alcanzó el stock conocido, o si el
  /// producto es a granel (esos entran con [addMeasured]).
  bool add(PosProduct product) {
    if (product.isMeasured) return false;
    final index = _indexOf(product.id);
    final current = index >= 0 ? _items[index].quantity : 0;

    final stock = product.stock;
    if (stock != null && current >= stock) return false;

    if (index >= 0) {
      _items[index] = _items[index].copyWith(quantity: current + 1);
    } else {
      _items.add(CartItem(product: product, quantity: 1));
    }
    return true;
  }

  /// Fija la cantidad total a granel de un producto (gramos o
  /// mililitros según [family]): si el producto ya estaba en la
  /// canasta, la cantidad capturada reemplaza a la anterior (es el
  /// total pesado, no una suma incremental).
  ///
  /// Regresa false si el producto se vende por pieza o si la
  /// cantidad no es positiva.
  bool addMeasured(
    PosProduct product, {
    required double baseAmount,
    required MeasureFamily family,
  }) {
    if (product.isByPiece || baseAmount <= 0) return false;

    final index = _indexOf(product.id);
    final item = CartItem(
      product: product,
      measuredBaseAmount: baseAmount,
      measureFamily: family,
    );
    if (index >= 0) {
      _items[index] = item;
    } else {
      _items.add(item);
    }
    return true;
  }

  /// Una pieza más. Regresa false si se alcanzó el stock conocido
  /// o si el renglón es a granel (ahí los +/- no aplican: la
  /// cantidad se edita capturando el nuevo total pesado).
  bool increment(String productId) {
    final index = _indexOf(productId);
    if (index < 0 || _items[index].isMeasured) return false;
    final stock = _items[index].product.stock;
    if (stock != null && _items[index].quantity >= stock) return false;
    _items[index] =
        _items[index].copyWith(quantity: _items[index].quantity + 1);
    return true;
  }

  /// Una pieza menos; si la cantidad llega a 0, el renglón se quita.
  /// En renglones a granel no hace nada (se quitan con [remove]).
  void decrement(String productId) {
    final index = _indexOf(productId);
    if (index < 0 || _items[index].isMeasured) return;
    final next = _items[index].quantity - 1;
    if (next <= 0) {
      _items.removeAt(index);
    } else {
      _items[index] = _items[index].copyWith(quantity: next);
    }
  }

  void remove(String productId) {
    _items.removeWhere((item) => item.product.id == productId);
  }

  void clear() => _items.clear();

  /// Piezas de [productId] en la canasta (0 si no está, o si es a granel).
  int quantityOf(String productId) {
    final index = _indexOf(productId);
    return index >= 0 ? _items[index].quantity : 0;
  }

  /// Cantidad total a granel de [productId] en gramos o mililitros,
  /// o null si no está en la canasta o se vende por pieza.
  double? measuredAmountOf(String productId) =>
      itemOf(productId)?.measuredBaseAmount;

  /// Familia de la cantidad a granel de [productId], si está en la canasta.
  MeasureFamily? measureFamilyOf(String productId) =>
      itemOf(productId)?.measureFamily;

  /// Renglones en el formato que espera `POST /orders`:
  /// `{"product_id": 1, "quantity": 2}`. Los productos a granel se
  /// envían en kilogramos o litros (ver [CartItem.orderQuantity]).
  List<Map<String, Object>> toOrderProducts() => _items
      .map(
        (item) => <String, Object>{
          'product_id': item.orderProductId,
          'quantity': item.orderQuantity,
        },
      )
      .toList();
}
