import 'catalog_models.dart';

/// Un renglón de la canasta: producto + cantidad.
class CartItem {
  const CartItem({required this.product, required this.quantity});

  final PosProduct product;
  final int quantity;

  double get lineTotal => product.price * quantity;

  CartItem copyWith({int? quantity}) {
    return CartItem(product: product, quantity: quantity ?? this.quantity);
  }
}

/// Canasta de compra del punto de venta (estado 100% local por ahora:
/// el registro de órdenes en la API llegará en la siguiente fase).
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

  int get totalItems =>
      _items.fold(0, (sum, item) => sum + item.quantity);

  double get subtotal =>
      _items.fold(0.0, (sum, item) => sum + item.lineTotal);

  double get tax => subtotal * taxRate;

  double get total => subtotal + tax;

  int _indexOf(String productId) =>
      _items.indexWhere((item) => item.product.id == productId);

  /// Agrega una unidad del producto (o suma si ya estaba).
  /// Regresa false si se alcanzó el stock conocido.
  bool add(PosProduct product) {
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

  /// Una unidad más. Regresa false si se alcanzó el stock conocido.
  bool increment(String productId) {
    final index = _indexOf(productId);
    if (index < 0) return false;
    final stock = _items[index].product.stock;
    if (stock != null && _items[index].quantity >= stock) return false;
    _items[index] =
        _items[index].copyWith(quantity: _items[index].quantity + 1);
    return true;
  }

  /// Una unidad menos; si la cantidad llega a 0, el renglón se quita.
  void decrement(String productId) {
    final index = _indexOf(productId);
    if (index < 0) return;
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

  int quantityOf(String productId) {
    final index = _indexOf(productId);
    return index >= 0 ? _items[index].quantity : 0;
  }
}
