import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/api/api_client.dart';
import '../../../core/config/api_config.dart';
import '../../../core/storage/session_storage.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/format.dart';
import '../../pos/data/catalog_api_service.dart';
import '../../pos/domain/catalog_models.dart';
import '../../pos/domain/measure.dart';
import '../data/products_api_service.dart';
import 'product_form_screen.dart';
import 'widgets/product_thumbnail.dart';

/// Administración de productos (solo administrador): listado del
/// catálogo con búsqueda y filtro por categoría, alta de productos
/// nuevos y modificación de los existentes.
///
/// - El catálogo se carga con `GET /categories` y `GET /products`
///   (con `?category=` o `?query=`, igual que el punto de venta).
/// - **Nuevo producto** y tocar un renglón abren
///   [ProductFormScreen]; al volver con resultado se recarga el
///   listado y se invalida la caché de las fotos.
class ProductManagementScreen extends StatefulWidget {
  const ProductManagementScreen({
    super.key,
    this.catalogService,
    this.productsService,
  });

  /// Servicios del catálogo y de productos. Si son null se crean
  /// contra la API real (`API_URL`) compartiendo un solo cliente.
  final CatalogApiService? catalogService;
  final ProductsApiService? productsService;

  @override
  State<ProductManagementScreen> createState() =>
      _ProductManagementScreenState();
}

class _ProductManagementScreenState extends State<ProductManagementScreen> {
  final SessionStorage _storage = SessionStorage();

  late final ApiClient _apiClient = ApiClient(
    baseUrl: ApiConfig.apiUrl,
    tokenProvider: _storage.readToken,
  );

  late final CatalogApiService _catalogService =
      widget.catalogService ?? CatalogApiService(client: _apiClient);

  late final ProductsApiService _productsService =
      widget.productsService ?? ProductsApiService(client: _apiClient);

  final TextEditingController _searchController = TextEditingController();

  Timer? _searchDebounce;

  /// Tiempo de espera tras dejar de teclear antes de buscar
  /// (el mismo criterio que el punto de venta).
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

  /// Secuencia para ignorar respuestas viejas fuera de orden.
  int _loadSeq = 0;

  /// Cambia cada vez que una foto se sube: se agrega a la URL de
  /// las miniaturas (`?v=<n>`) para no ver la imagen cacheada.
  int _imageVersion = 0;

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
      final categories = await _catalogService.fetchCategories();
      if (!mounted) return;
      setState(() {
        _categories = categories;
        _categoriesError = null;
        _loadingCategories = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _categoriesError = _errorMessage(error);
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
        products = await _catalogService.searchProducts(_activeQuery);
      } else {
        products = await _catalogService.fetchProducts(
          categoryId: _selectedCategoryId,
        );
      }
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _products = products;
        _loadingProducts = false;
      });
    } catch (error) {
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _productsError = _errorMessage(error);
        _loadingProducts = false;
      });
    }
  }

  String _errorMessage(Object error) {
    if (error is ApiException) return error.message;
    return 'Algo salió mal al cargar los productos. Inténtalo de nuevo.';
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
    });
    _loadProducts();
  }

  void _onSearchChanged(String value) {
    // Reconstruye para mostrar/ocultar el botón de limpiar.
    setState(() {});
    _searchDebounce?.cancel();
    _searchDebounce = Timer(_searchWait, () {
      if (!mounted) return;
      setState(() => _activeQuery = _searchController.text.trim());
      _loadProducts();
    });
  }

  void _submitSearchImmediately(String value) {
    _searchDebounce?.cancel();
    setState(() => _activeQuery = value.trim());
    _loadProducts();
  }

  void _clearSearch() {
    _searchDebounce?.cancel();
    _searchController.clear();
    setState(() => _activeQuery = '');
    _loadProducts();
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 6),
      ),
    );
  }

  /// Abre el formulario de alta/edición y, si se guardó un
  /// producto, recarga el listado avisando el resultado (incluido
  /// el caso "producto guardado, pero la foto no se pudo subir").
  Future<void> _openProductForm({PosProduct? product}) async {
    final result = await Navigator.of(context).push<ProductFormResult>(
      MaterialPageRoute<ProductFormResult>(
        builder: (_) => ProductFormScreen(
          categories: _categories,
          existingProduct: product,
          productsService: _productsService,
        ),
      ),
    );
    if (!mounted || result == null) return;

    setState(() => _imageVersion++);
    _loadProducts();

    if (result.photoError != null) {
      _showMessage(
        'El producto se guardó, pero no se pudo subir la foto: '
        '${result.photoError} Puedes intentarlo de nuevo al '
        'modificar el producto.',
      );
    } else {
      _showMessage(
        result.isNew
            ? 'Producto creado correctamente.'
            : 'Producto actualizado correctamente.',
      );
    }
  }

  String? _categoryNameFor(PosProduct product) {
    final categoryId = product.categoryId;
    if (categoryId == null) return null;
    for (final category in _categories) {
      if (category.id == categoryId) return category.name;
    }
    return null;
  }

  // --- Construcción de la pantalla ---

  @override
  Widget build(BuildContext context) {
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
          children: [
            Icon(Icons.inventory_2_outlined, size: 22),
            SizedBox(width: 10),
            Text('Productos'),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Actualizar',
            icon: const Icon(Icons.refresh),
            onPressed: _loadingProducts ? null : _refresh,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        children: [
          _buildHeader(),
          const Divider(height: 1, color: BrandColors.outline),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 14, 24, 2),
            child: Row(
              children: [
                Text(
                  _products.length == 1
                      ? '1 producto'
                      : '${_products.length} productos',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: BrandColors.navy,
                  ),
                ),
                const Spacer(),
                if (_loadingProducts)
                  const Chip(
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
              ],
            ),
          ),
          Expanded(child: _buildProductsArea()),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(24, 18, 24, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Catálogo del negocio',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF111A33),
                      ),
                    ),
                    SizedBox(height: 3),
                    Text(
                      'Agrega productos nuevos o modifica precio, stock, '
                      'categoría y foto de los existentes.',
                      style: TextStyle(color: BrandColors.textSecondary),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              FilledButton.icon(
                onPressed: () => _openProductForm(),
                style: FilledButton.styleFrom(
                  backgroundColor: BrandColors.pink,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 14,
                  ),
                ),
                icon: const Icon(Icons.add, size: 19),
                label: const Text('Nuevo producto'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          DecoratedBox(
            decoration: BoxDecoration(
              color: BrandColors.navySoft,
              borderRadius: BorderRadius.circular(16),
            ),
            child: TextField(
              controller: _searchController,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Buscar por nombre o código de barras…',
                prefixIcon: const Icon(
                  Icons.search,
                  color: BrandColors.navyPrimary,
                ),
                suffixIcon: _searchController.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Limpiar búsqueda',
                        icon: const Icon(Icons.close, size: 20),
                        onPressed: _clearSearch,
                      ),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 16,
                ),
              ),
              onChanged: _onSearchChanged,
              onSubmitted: _submitSearchImmediately,
            ),
          ),
          const SizedBox(height: 12),
          _buildCategoryBar(),
        ],
      ),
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
                'No se pudieron cargar los productos',
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF111A33),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _productsError!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: BrandColors.textSecondary),
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: _loadProducts,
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
      final searching = _activeQuery.isNotEmpty;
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
                    ? 'Sin resultados para "$_activeQuery"'
                    : _selectedCategoryId != null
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
                    : 'Agrega el primer producto con el botón de abajo.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: BrandColors.textSecondary),
              ),
              const SizedBox(height: 20),
              if (searching)
                OutlinedButton(
                  onPressed: _clearSearch,
                  child: const Text('Limpiar búsqueda'),
                )
              else
                FilledButton.icon(
                  onPressed: () => _openProductForm(),
                  style: FilledButton.styleFrom(
                    backgroundColor: BrandColors.pink,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 22,
                      vertical: 12,
                    ),
                  ),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Nuevo producto'),
                ),
            ],
          ),
        ),
      );
    }

    // Grid de tarjetas: fotos y stock se ven a golpe de vista y es
    // más fácil ubicar el producto a modificar que en un listado.
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(24, 14, 24, 24),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 240,
        mainAxisSpacing: 14,
        crossAxisSpacing: 14,
        childAspectRatio: 0.72,
      ),
      itemCount: _products.length,
      itemBuilder: (context, index) {
        final product = _products[index];
        return _ProductCard(
          product: product,
          categoryName: _categoryNameFor(product),
          imageBaseUrl: _catalogService.baseUrl,
          cacheBuster: _imageVersion,
          onTap: () => _openProductForm(product: product),
        );
      },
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
                    color: selected
                        ? Colors.white
                        : const Color(0xFF111A33),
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

/// Tarjeta de un producto en el grid de administración: foto
/// grande con distintivo de existencias, nombre, categoría y
/// presentación, y al pie el tipo de venta con el precio. Tocar la
/// tarjeta (o el botón de lápiz) abre la modificación.
class _ProductCard extends StatelessWidget {
  const _ProductCard({
    required this.product,
    required this.categoryName,
    required this.imageBaseUrl,
    required this.cacheBuster,
    required this.onTap,
  });

  final PosProduct product;
  final String? categoryName;
  final String imageBaseUrl;
  final int cacheBuster;
  final VoidCallback onTap;

  String get _typeLabel {
    if (!product.isMeasured) return 'Por pieza';
    return switch (product.measureFamily) {
      MeasureFamily.volume => 'Por volumen',
      MeasureFamily.weight => 'Por peso',
      null => 'A granel',
    };
  }

  String get _priceLabel {
    if (product.isMeasured && product.measureFamily != null) {
      return '${formatMoney(product.price)} / '
          '${product.measureFamily!.largeUnit.shortLabel}';
    }
    return formatMoney(product.price);
  }

  /// Categoría · presentación · código de barras (lo que exista).
  String get _subtitleText {
    final parts = <String>[
      if (categoryName != null) categoryName!,
      if (product.presentation != null && product.presentation!.isNotEmpty)
        product.presentation!,
      if (product.barcode != null && product.barcode!.isNotEmpty)
        'Código: ${product.barcode}',
    ];
    return parts.isEmpty ? null : parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: BrandColors.outline),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: _buildImageArea()),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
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
                    if (_subtitleText != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        _subtitleText!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: BrandColors.textSecondary,
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    const Divider(height: 1, color: BrandColors.outline),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Icon(
                          product.isMeasured
                              ? Icons.scale_outlined
                              : Icons.inventory_outlined,
                          size: 13,
                          color: BrandColors.textSecondary,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            _typeLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: BrandColors.textSecondary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            _priceLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.right,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: BrandColors.navy,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildImageArea() {
    return Stack(
      fit: StackFit.expand,
      children: [
        Center(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final side = constraints.biggest.shortestSide;
              final thumb =
                  (side * 0.66).clamp(84.0, 150.0).toDouble();
              return ProductThumbnail(
                imageUrl: product.imageUrl,
                baseUrl: imageBaseUrl,
                size: thumb,
                cacheBuster: cacheBuster,
              );
            },
          ),
        ),
        Positioned(
          top: 6,
          right: 6,
          child: Material(
            color: Colors.white,
            shape: const CircleBorder(),
            child: IconButton(
              tooltip: 'Modificar producto',
              icon: const Icon(
                Icons.edit_outlined,
                color: BrandColors.pink,
                size: 17,
              ),
              padding: const EdgeInsets.all(6),
              constraints: const BoxConstraints(),
              onPressed: onTap,
            ),
          ),
        ),
        Positioned(
          left: 10,
          bottom: 10,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: _buildStockBadge(),
          ),
        ),
      ],
    );
  }

  /// Distintivo de existencias sobre la foto: se distingue de un
  /// vistazo si el producto está agotado.
  Widget _buildStockBadge() {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: BrandColors.outline),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        child: _StockLabel(stock: product.stock),
      ),
    );
  }
}

class _StockLabel extends StatelessWidget {
  const _StockLabel({required this.stock});

  /// Existencias conocidas; null si la API no las reporta.
  final int? stock;

  @override
  Widget build(BuildContext context) {
    if (stock == null) {
      return const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.circle, size: 8, color: BrandColors.outline),
          SizedBox(width: 5),
          Text(
            'Sin stock registrado',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: BrandColors.textSecondary,
            ),
          ),
        ],
      );
    }

    final outOfStock = stock! <= 0;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          Icons.circle,
          size: 8,
          color: outOfStock ? BrandColors.error : BrandColors.success,
        ),
        const SizedBox(width: 5),
        Text(
          outOfStock ? 'Agotado' : 'Stock: $stock',
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: outOfStock
                ? BrandColors.error
                : BrandColors.textSecondary,
          ),
        ),
      ],
    );
  }
}
