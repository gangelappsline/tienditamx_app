import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/api/api_client.dart';
import '../../../core/config/api_config.dart';
import '../../../core/storage/session_storage.dart';
import '../../../core/theme/app_theme.dart';
import '../../orders/data/customers_api_service.dart';
import '../../orders/data/orders_api_service.dart';
import '../../orders/presentation/checkout_dialog.dart';
import '../../orders/presentation/order_success_dialog.dart';
import '../../orders/presentation/orders_screen.dart';
import '../data/catalog_api_service.dart';
import '../domain/catalog_models.dart';
import '../domain/measure.dart';
import '../domain/shopping_cart.dart';
import 'widgets/cart_panel.dart';
import 'widgets/measure_entry_dialog.dart';
import 'widgets/product_card.dart';

/// Pantalla del punto de venta.
///
/// - Barra de filtro con búsqueda: al teclear espera 2 segundos de
///   inactividad (debounce) y pide `GET /products?query=<search>`.
/// - Listado de categorías (`GET /categories`); al elegir una se
///   cargan sus productos (`GET /products?category=<id>`).
/// - Grid de productos y canasta lateral. Los productos a granel
///   (`is_by_piece = 0/false`) abren un diálogo para capturar
///   gramos/kilogramos o mililitros/litros al tocarlos.
/// - El botón **Cobrar** abre el registro de la orden: teléfono
///   opcional del cliente (con búsqueda/registro) y método de pago.
class PosScreen extends StatefulWidget {
  const PosScreen({
    super.key,
    this.catalogService,
    this.ordersService,
    this.customersService,
  });

  /// Si es null se crea uno contra la API real (`API_URL`).
  final CatalogApiService? catalogService;

  /// Servicios de órdenes y clientes inyectables (pruebas).
  final OrdersApiService? ordersService;
  final CustomersApiService? customersService;

  @override
  State<PosScreen> createState() => _PosScreenState();
}

class _PosScreenState extends State<PosScreen> {
  late final SessionStorage _storage = SessionStorage();

  late final ApiClient _apiClient = ApiClient(
    baseUrl: ApiConfig.apiUrl,
    tokenProvider: _storage.readToken,
  );

  late final CatalogApiService _service =
      widget.catalogService ?? CatalogApiService(client: _apiClient);

  late final OrdersApiService _ordersService =
      widget.ordersService ?? OrdersApiService(client: _apiClient);

  late final CustomersApiService _customersService =
      widget.customersService ?? CustomersApiService(client: _apiClient);

  /// Evita abrir dos veces el diálogo de cobro mientras se registra.
  bool _checkingOut = false;

  final TextEditingController _searchController = TextEditingController();
  final ShoppingCart _cart = ShoppingCart();

  Timer? _searchDebounce;

  /// Tiempo de espera tras dejar de teclear antes de buscar.
  static const Duration _searchWait = Duration(seconds: 2);

  List<ProductCategory> _categories = const [];
  bool _loadingCategories = true;
  String? _categoriesError;

  List<PosProduct> _products = const [];
  bool _loadingProducts = true;
  String? _productsError;

  /// Categoría elegida (null = "Todos").
  String? _selectedCategoryId;

  /// Búsqueda ya aplicada (la que va en `?query=`).
  String _activeQuery = '';

  /// Hay una búsqueda esperando el debounce de 2 segundos.
  bool _searchPending = false;

  /// Secuencia para ignorar respuestas viejas fuera de orden.
  int _loadSeq = 0;

  @override
  void initState() {
    super.initState();
    _loadCategories();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  // --- Carga de datos ---

  Future<void> _loadCategories() async {
    try {
      final categories = await _service.fetchCategories();
      if (!mounted) return;
      setState(() {
        _categories = categories;
        _categoriesError = null;
        _loadingCategories = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _categoriesError = _errorMessage(e);
        _loadingCategories = false;
      });
    }
    await _loadProducts();
  }

  Future<void> _loadProducts() async {
    final seq = ++_loadSeq;
    if (mounted) {
      setState(() {
        _loadingProducts = true;
        _productsError = null;
      });
    }

    try {
      final List<PosProduct> products;
      if (_activeQuery.isNotEmpty) {
        products = await _service.searchProducts(_activeQuery);
      } else {
        products = await _service.fetchProducts(
          categoryId: _selectedCategoryId,
        );
      }
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _products = products;
        _loadingProducts = false;
      });
    } catch (e) {
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _productsError = _errorMessage(e);
        _loadingProducts = false;
      });
    }
  }

  String _errorMessage(Object error) {
    if (error is ApiException) return error.message;
    return 'Algo salió mal al cargar el catálogo. Inténtalo de nuevo.';
  }

  void _refresh() {
    setState(() => _loadingCategories = true);
    _loadCategories();
  }

  // --- Filtro: categorías y búsqueda con debounce ---

  void _selectCategory(String? categoryId) {
    _searchDebounce?.cancel();
    _searchController.clear();
    setState(() {
      _selectedCategoryId = categoryId;
      _activeQuery = '';
      _searchPending = false;
    });
    _loadProducts();
  }

  void _onSearchChanged(String value) {
    setState(() => _searchPending = true);
    _searchDebounce?.cancel();
    _searchDebounce = Timer(_searchWait, () {
      if (!mounted) return;
      setState(() {
        _activeQuery = _searchController.text.trim();
        _searchPending = false;
      });
      _loadProducts();
    });
  }

  void _submitSearchImmediately(String value) {
    _searchDebounce?.cancel();
    setState(() {
      _activeQuery = value.trim();
      _searchPending = false;
    });
    _loadProducts();
  }

  void _clearSearch() {
    _searchDebounce?.cancel();
    _searchController.clear();
    setState(() {
      _activeQuery = '';
      _searchPending = false;
    });
    _loadProducts();
  }

  // --- Canasta ---

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _addToCart(PosProduct product) async {
    // Los productos a granel (`is_by_piece = 0`) no se agregan por
    // pieza: primero se captura la cantidad total pesada/medida.
    if (product.isMeasured) {
      await _openMeasureDialog(product);
      return;
    }
    final added = _cart.add(product);
    setState(() {});
    if (!added) {
      _showMessage('No hay más stock de "${product.name}".');
    }
  }

  /// Abre el diálogo de gramos/kilogramos o mililitros/litros para
  /// un producto a granel. Si ya está en la canasta, el diálogo se
  /// precarga con su total actual y al guardar lo reemplaza.
  Future<void> _openMeasureDialog(PosProduct product) async {
    final existing = _cart.itemOf(product.id);
    final selection = await showMeasureEntryDialog(
      context,
      product: product,
      initialBaseAmount: existing?.measuredBaseAmount,
      initialFamily: existing?.measureFamily,
    );
    if (!mounted || selection == null) return;

    final saved = _cart.addMeasured(
      product,
      baseAmount: selection.baseAmount,
      family: selection.family,
    );
    setState(() {});
    if (!saved) {
      _showMessage('Ingresa una cantidad válida para "${product.name}".');
    }
  }

  void _editMeasured(String productId) {
    final item = _cart.itemOf(productId);
    if (item == null) return;
    _openMeasureDialog(item.product);
  }

  void _removeItem(String productId) {
    _cart.remove(productId);
    setState(() {});
  }

  void _increment(String productId) {
    final added = _cart.increment(productId);
    setState(() {});
    if (!added) {
      final item = _cart.items.where((i) => i.product.id == productId);
      final name = item.isEmpty ? 'este producto' : item.first.product.name;
      _showMessage('No hay más stock de "$name".');
    }
  }

  void _decrement(String productId) {
    _cart.decrement(productId);
    setState(() {});
  }

  void _clearCart() {
    _cart.clear();
    setState(() {});
    _showMessage('Canasta vaciada.');
  }

  /// Abre el flujo de cobro y, si la orden se registra con éxito,
  /// muestra el comprobante, vacía la canasta y actualiza el catálogo
  /// (para reflejar los cambios de stock).
  Future<void> _onCheckout() async {
    if (_cart.isEmpty || _checkingOut) return;
    setState(() => _checkingOut = true);
    CheckoutResult? result;
    try {
      result = await showCheckoutDialog(
        context,
        cart: _cart,
        ordersService: _ordersService,
        customersService: _customersService,
      );
    } finally {
      if (mounted) setState(() => _checkingOut = false);
    }

    if (!mounted || result == null) return;
    _cart.clear();
    setState(() {});
    await showOrderSuccessDialog(context, order: result.order);
    if (!mounted) return;
    _loadProducts();
  }

  void _openOrdersHistory() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => OrdersScreen(ordersService: _ordersService),
      ),
    );
  }

  /// Etiqueta para la tarjeta de un producto a granel ya en la
  /// canasta (p. ej. `500 g en canasta`); null si no aplica.
  String? _measuredInCartLabel(PosProduct product) {
    if (!product.isMeasured) return null;
    final amount = _cart.measuredAmountOf(product.id);
    if (amount == null) return null;
    final family =
        _cart.measureFamilyOf(product.id) ??
        product.measureFamily ??
        MeasureFamily.weight;
    return '${formatMeasuredAmount(amount, family)} en canasta';
  }

  String? _categoryNameFor(PosProduct product) {
    if (product.categoryId == null) return null;
    for (final category in _categories) {
      if (category.id == product.categoryId) return category.name;
    }
    return null;
  }

  // --- Construcción ---

  @override
  Widget build(BuildContext context) {
    final cartPanel = CartPanel(
      cart: _cart,
      onIncrement: _increment,
      onDecrement: _decrement,
      onClear: _clearCart,
      onCheckout: _onCheckout,
      onEditMeasured: _editMeasured,
      onRemoveItem: _removeItem,
    );

    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FC),
      appBar: AppBar(
        backgroundColor: BrandColors.navy,
        foregroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          tooltip: 'Volver',
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.point_of_sale, size: 24),
            SizedBox(width: 10),
            Text(
              'Punto de venta',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 20),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Órdenes y reportes',
            icon: const Icon(Icons.receipt_long_outlined),
            onPressed: _openOrdersHistory,
          ),
          IconButton(
            tooltip: 'Actualizar catálogo',
            icon: const Icon(Icons.refresh),
            onPressed: _loadingCategories ? null : _refresh,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final main = _buildMain();

          if (constraints.maxWidth >= 900) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: main),
                SizedBox(width: 372, child: cartPanel),
              ],
            );
          }

          return Column(
            children: [
              Expanded(child: main),
              SizedBox(height: 320, child: cartPanel),
            ],
          );
        },
      ),
    );
  }

  Widget _buildMain() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 0),
          child: _buildSearchBar(),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 4),
          child: _buildCategoryBar(),
        ),
        if (_activeQuery.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 6, 18, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Chip(
                avatar: const Icon(
                  Icons.search,
                  size: 16,
                  color: BrandColors.navyPrimary,
                ),
                label: Text('Resultados para "$_activeQuery"'),
                //deleteIconTooltip: 'Limpiar búsqueda',
                onDeleted: _clearSearch,
              ),
            ),
          ),
        Expanded(child: _buildProductsArea()),
      ],
    );
  }

  Widget _buildSearchBar() {
    final hasText = _searchController.text.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: BrandColors.outline),
            boxShadow: const [
              BoxShadow(
                color: Color(0x0D000000),
                blurRadius: 12,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: TextField(
            controller: _searchController,
            textInputAction: TextInputAction.search,
            onChanged: _onSearchChanged,
            onSubmitted: _submitSearchImmediately,
            decoration: InputDecoration(
              hintText: 'Buscar productos por nombre o código…',
              hintStyle: const TextStyle(color: Color(0xFF9AA5B8)),
              prefixIcon: const Icon(
                Icons.search,
                color: BrandColors.navyPrimary,
              ),
              suffixIcon: hasText
                  ? IconButton(
                      tooltip: 'Limpiar búsqueda',
                      icon: const Icon(
                        Icons.close,
                        color: BrandColors.textSecondary,
                      ),
                      onPressed: _clearSearch,
                    )
                  : null,
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 16,
              ),
            ),
          ),
        ),
        if (_searchPending)
          const Padding(
            padding: EdgeInsets.only(top: 6, left: 4),
            child: Text(
              'Escribe y espera 2 segundos para buscar…',
              style: TextStyle(
                fontSize: 12,
                color: BrandColors.textSecondary,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildCategoryBar() {
    if (_loadingCategories && _categories.isEmpty) {
      return const SizedBox(
        height: 46,
        child: Align(
          alignment: Alignment.centerLeft,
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
    }

    if (_categoriesError != null && _categories.isEmpty) {
      return SizedBox(
        height: 46,
        child: Row(
          children: [
            const Icon(
              Icons.error_outline,
              color: BrandColors.error,
              size: 20,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                _categoriesError!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: BrandColors.error),
              ),
            ),
            TextButton(
              onPressed: _refresh,
              child: const Text('Reintentar'),
            ),
          ],
        ),
      );
    }

    return SizedBox(
      height: 46,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            _CategoryChip(
              label: 'Todos',
              icon: Icons.grid_view,
              selected: _selectedCategoryId == null,
              onTap: () => _selectCategory(null),
            ),
            for (final category in _categories)
              _CategoryChip(
                label: category.name,
                icon: Icons.sell_outlined,
                selected: _selectedCategoryId == category.id,
                onTap: () => _selectCategory(category.id),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildProductsArea() {
    if (_productsError != null && _products.isEmpty) {
      return _ErrorState(
        message: _productsError!,
        onRetry: _loadProducts,
      );
    }

    if (_loadingProducts && _products.isEmpty) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: BrandColors.navyPrimary),
            SizedBox(height: 16),
            Text(
              'Cargando productos…',
              style: TextStyle(color: BrandColors.textSecondary),
            ),
          ],
        ),
      );
    }

    if (!_loadingProducts && _products.isEmpty) {
      return _EmptyProducts(
        activeQuery: _activeQuery,
        hasCategory: _selectedCategoryId != null,
        onClearSearch: _clearSearch,
      );
    }

    return Stack(
      children: [
        GridView.builder(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
          gridDelegate:
              const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 210,
            mainAxisExtent: 252,
            crossAxisSpacing: 14,
            mainAxisSpacing: 14,
          ),
          itemCount: _products.length,
          itemBuilder: (context, index) {
            final product = _products[index];
            return ProductCard(
              product: product,
              categoryName: _categoryNameFor(product),
              imageBaseUrl: _service.baseUrl,
              inCartQuantity: product.isMeasured
                  ? 0
                  : _cart.quantityOf(product.id),
              inCartLabel: _measuredInCartLabel(product),
              onTap: () => _addToCart(product),
            );
          },
        ),
        if (_loadingProducts)
          const Positioned(
            top: 18,
            left: 0,
            right: 0,
            child: Center(
              child: Chip(
                avatar: SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: BrandColors.navyPrimary,
                  ),
                ),
                label: Text('Actualizando…'),
                backgroundColor: Colors.white,
                side: BorderSide(color: BrandColors.outline),
              ),
            ),
          ),
      ],
    );
  }
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 10),
      child: Material(
        color: selected ? BrandColors.navy : Colors.white,
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: selected ? BrandColors.navy : BrandColors.outline,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: 17,
                  color: selected
                      ? BrandColors.amber
                      : BrandColors.navyPrimary,
                ),
                const SizedBox(width: 8),
                Text(
                  label,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: selected ? Colors.white : const Color(0xFF111A33),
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

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.cloud_off_outlined,
              size: 68,
              color: BrandColors.pink,
            ),
            const SizedBox(height: 16),
            const Text(
              'No se pudo cargar el catálogo',
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: Color(0xFF111A33),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: BrandColors.textSecondary),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: onRetry,
              style: FilledButton.styleFrom(
                backgroundColor: BrandColors.navyPrimary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: 12,
                ),
              ),
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('Reintentar'),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyProducts extends StatelessWidget {
  const _EmptyProducts({
    required this.activeQuery,
    required this.hasCategory,
    required this.onClearSearch,
  });

  final String activeQuery;
  final bool hasCategory;
  final VoidCallback onClearSearch;

  @override
  Widget build(BuildContext context) {
    final searching = activeQuery.isNotEmpty;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              searching ? Icons.search_off : Icons.inventory_2_outlined,
              size: 68,
              color: const Color(0xFFB9C2D6),
            ),
            const SizedBox(height: 16),
            Text(
              searching
                  ? 'Sin resultados para "$activeQuery"'
                  : hasCategory
                      ? 'Esta categoría no tiene productos'
                      : 'No hay productos todavía',
              style: const TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: Color(0xFF111A33),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              searching
                  ? 'Prueba con otro nombre o código de barras.'
                  : 'Cuando la API tenga productos, aparecerán aquí.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: BrandColors.textSecondary),
            ),
            if (searching) ...[
              const SizedBox(height: 16),
              OutlinedButton(
                onPressed: onClearSearch,
                child: const Text('Limpiar búsqueda'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
