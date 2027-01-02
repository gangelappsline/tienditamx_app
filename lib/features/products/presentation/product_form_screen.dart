import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/api/api_client.dart';
import '../../../core/config/api_config.dart';
import '../../../core/storage/session_storage.dart';
import '../../../core/theme/app_theme.dart';
import '../../pos/domain/catalog_models.dart';
import '../../pos/domain/measure.dart';
import '../data/product_image_picker.dart';
import '../data/products_api_service.dart';
import '../data/webp_image_converter.dart';
import '../domain/product_input.dart';
import 'widgets/product_thumbnail.dart';

/// Resultado de [ProductFormScreen] al guardar con éxito: el
/// producto actualizado y, si la foto no se pudo subir, el mensaje
/// del error (el producto sí quedó guardado).
class ProductFormResult {
  const ProductFormResult({
    required this.product,
    required this.isNew,
    this.photoError,
  });

  final PosProduct product;

  /// True si el producto se creó en este guardado.
  final bool isNew;

  /// Error al subir la foto, si ocurrió (el producto sí se guardó).
  final String? photoError;
}

/// Formulario del administrador para agregar un producto nuevo
/// ([existingProduct] null) o modificar uno existente.
///
/// - Al guardar un producto nuevo se hace `POST /products`; al
///   modificar, `PUT /products/{id}`. La foto elegida ya viene
///   convertida a WebP (ver [WebpImageConverter]) y se sube al
///   final en base64 como único parámetro `photo` con
///   `POST /products/{id}/photo`, porque la ruta necesita el id
///   del producto.
/// - Si la subida de la foto falla, el producto no se pierde: el
///   formulario regresa con [ProductFormResult.photoError] para
///   avisar y que se pueda reintentar al modificar el producto.
///
/// Regresa un [ProductFormResult] por `Navigator.pop`, o null si
/// se cancela.
class ProductFormScreen extends StatefulWidget {
  const ProductFormScreen({
    super.key,
    required this.categories,
    this.existingProduct,
    this.productsService,
    this.imagePicker,
    this.imageConverter = const WebpImageConverter(),
  });

  /// Categorías del negocio (para el selector). Las precarga la
  /// pantalla de administración con `GET /categories`.
  final List<ProductCategory> categories;

  /// Producto a modificar, o null si es un alta nueva.
  final PosProduct? existingProduct;

  /// Servicio de productos. Si es null se crea uno contra la API
  /// real (`API_URL`).
  final ProductsApiService? productsService;

  /// Selector de la foto del producto. Si es null se abre el
  /// diálogo nativo del sistema (`pickProductImage`).
  final ProductImagePicker? imagePicker;

  /// Conversor de la foto elegida a WebP.
  final WebpImageConverter imageConverter;

  @override
  State<ProductFormScreen> createState() => _ProductFormScreenState();
}

class _ProductFormScreenState extends State<ProductFormScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final SessionStorage _storage = SessionStorage();

  late final ProductsApiService _service =
      widget.productsService ??
      ProductsApiService(
        client: ApiClient(
          baseUrl: ApiConfig.apiUrl,
          tokenProvider: _storage.readToken,
        ),
      );

  late final TextEditingController _nameController;
  late final TextEditingController _priceController;
  late final TextEditingController _stockController;
  late final TextEditingController _barcodeController;

  String? _categoryId;
  bool _isByPiece = true;
  MeasureFamily _measureFamily = MeasureFamily.weight;
  MeasureUnit _measureUnit = MeasureUnit.kilogram;

  /// Foto ya convertida a WebP, esperando a que el producto se
  /// guarde para poder subirla (la ruta necesita el id).
  ConvertedProductImage? _pendingImage;

  bool _pickingImage = false;
  bool _saving = false;
  String _saveStage = 'Guardando…';
  String? _errorMessage;
  bool _dirty = false;

  bool get _isEditing => widget.existingProduct != null;

  @override
  void initState() {
    super.initState();
    final product = widget.existingProduct;

    _nameController = TextEditingController(text: product?.name ?? '');
    _priceController = TextEditingController(
      text: product == null ? '' : formatMeasureValue(product.price),
    );
    _stockController = TextEditingController(
      text: product?.stock?.toString() ?? '',
    );
    _barcodeController = TextEditingController(
      text: product?.barcode ?? '',
    );

    // La categoría solo se precarga si sigue en el listado: un id
    // que ya no existe dejaría el selector sin opción válida.
    final productCategoryId = product?.categoryId;
    _categoryId =
        productCategoryId != null &&
            widget.categories.any((c) => c.id == productCategoryId)
        ? productCategoryId
        : null;

    _isByPiece = product?.isByPiece ?? true;
    _measureFamily =
        product?.measureFamily ??
        product?.measureUnit?.family ??
        MeasureFamily.weight;
    final productUnit = product?.measureUnit;
    _measureUnit =
        productUnit != null && productUnit.family == _measureFamily
        ? productUnit
        : _measureFamily.largeUnit;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _priceController.dispose();
    _stockController.dispose();
    _barcodeController.dispose();
    super.dispose();
  }

  void _markDirty() {
    _dirty = true;
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  String _errorText(Object error, String fallback) {
    if (error is ApiException) return error.message;
    return fallback;
  }

  // --- Foto: elegir, convertir a WebP y quitar ---

  Future<void> _pickImage() async {
    if (_pickingImage || _saving) return;
    setState(() => _pickingImage = true);
    try {
      final picker = widget.imagePicker ?? pickProductImage;
      final picked = await picker();
      if (picked == null || !mounted) return;

      // La conversión corre en un isolate y el resultado ya es el
      // WebP que se va a mostrar en la vista previa y a subir.
      final converted = await widget.imageConverter.convertAsync(
        picked.bytes,
        sourceName: picked.name,
      );
      if (!mounted) return;
      setState(() {
        _pendingImage = converted;
        _dirty = true;
        _errorMessage = null;
      });
    } on FormatException catch (error) {
      _showMessage(error.message);
    } catch (_) {
      _showMessage('No se pudo preparar la foto. Inténtalo con otra imagen.');
    } finally {
      if (mounted) setState(() => _pickingImage = false);
    }
  }

  void _removePendingImage() {
    if (_saving) return;
    setState(() {
      _pendingImage = null;
      _dirty = true;
    });
  }

  // --- Guardar / cancelar ---

  Future<void> _cancel() async {
    if (_saving || _pickingImage) return;
    if (!_dirty) {
      Navigator.of(context).pop();
      return;
    }
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(
          Icons.warning_amber_rounded,
          color: BrandColors.orange,
        ),
        title: const Text('Descartar cambios'),
        content: const Text(
          'Se perderán los datos capturados de este producto. '
          'La foto elegida tampoco se subirá.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Seguir editando'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: BrandColors.pink,
              foregroundColor: Colors.white,
            ),
            child: const Text('Descartar cambios'),
          ),
        ],
      ),
    );
    if (discard == true && mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final input = ProductInput(
      name: _nameController.text.trim(),
      price: parseProductPrice(_priceController.text)!,
      categoryId: _categoryId,
      stock: _stockController.text.trim().isEmpty
          ? null
          : parseProductStock(_stockController.text),
      barcode: _barcodeController.text.trim().isEmpty
          ? null
          : _barcodeController.text.trim(),
      isByPiece: _isByPiece,
      measureUnit: _isByPiece ? null : _measureUnit,
    );

    setState(() {
      _saving = true;
      _saveStage = _isEditing ? 'Guardando cambios…' : 'Creando producto…';
      _errorMessage = null;
    });

    try {
      final existing = widget.existingProduct;
      var saved = _isEditing
          ? await _service.updateProduct(
              existing!.id,
              input,
              existing: existing,
            )
          : await _service.createProduct(input);

      // La foto ya está en WebP desde que se eligió; aquí solo se
      // sube, ahora que el producto tiene id. Si falla, el producto
      // no se pierde: se avisa al volver a la lista.
      String? photoError;
      final pendingImage = _pendingImage;
      if (pendingImage != null) {
        if (mounted) {
          setState(() => _saveStage = 'Subiendo foto en WebP (base64)…');
        }
        try {
          final withPhoto = await _service.uploadProductPhoto(
            productId: saved.id,
            image: pendingImage,
          );
          if (withPhoto != null && withPhoto.id == saved.id) {
            saved = withPhoto;
          }
        } catch (error) {
          photoError = _errorText(
            error,
            'No se pudo subir la foto del producto.',
          );
        }
      }

      if (!mounted) return;
      Navigator.of(context).pop(
        ProductFormResult(
          product: saved,
          isNew: existing == null,
          photoError: photoError,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _errorMessage = _errorText(
          error,
          'No se pudo guardar el producto. Inténtalo de nuevo.',
        );
      });
    }
  }

  // --- Construcción de la pantalla ---

  String get _priceLabel {
    if (_isByPiece) return 'Precio por pieza';
    return 'Precio por ${_measureFamily.largeUnit.longLabel.toLowerCase()}';
  }

  InputDecoration _decoration(
    String label, {
    String? hint,
    IconData? prefixIcon,
    String? suffixText,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      suffixText: suffixText,
      prefixIcon: prefixIcon == null ? null : Icon(prefixIcon),
      border: const OutlineInputBorder(),
      filled: true,
      fillColor: Colors.white,
    );
  }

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
          onPressed: _saving ? null : _cancel,
        ),
        title: Row(
          children: [
            Icon(
              _isEditing ? Icons.edit_outlined : Icons.add_box_outlined,
              size: 22,
            ),
            const SizedBox(width: 10),
            Text(_isEditing ? 'Modificar producto' : 'Nuevo producto'),
          ],
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(28, 24, 28, 32),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 780),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_errorMessage != null) ...[
                    _buildErrorBanner(),
                    const SizedBox(height: 16),
                  ],
                  _buildDataSection(),
                  const SizedBox(height: 18),
                  _buildSaleSection(),
                  const SizedBox(height: 18),
                  _buildPhotoSection(),
                  const SizedBox(height: 22),
                  _buildButtons(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildErrorBanner() {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: BrandColors.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            const Icon(Icons.error_outline, color: BrandColors.error),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                _errorMessage!,
                style: const TextStyle(color: BrandColors.error),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _section({
    required String title,
    required IconData icon,
    required List<Widget> children,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: BrandColors.outline),
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, color: BrandColors.navyPrimary, size: 20),
              const SizedBox(width: 8),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF111A33),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ...children,
        ],
      ),
    );
  }

  Widget _buildDataSection() {
    return _section(
      title: 'Datos del producto',
      icon: Icons.inventory_2_outlined,
      children: [
        TextFormField(
          controller: _nameController,
          textInputAction: TextInputAction.next,
          decoration: _decoration(
            'Nombre del producto',
            hint: 'Ej. Coca-Cola 600 ml',
            prefixIcon: Icons.label_outline,
          ),
          validator: (value) {
            final text = value?.trim() ?? '';
            if (text.isEmpty) return 'Escribe el nombre del producto.';
            if (text.length > 120) {
              return 'El nombre es muy largo (máx. 120 caracteres).';
            }
            return null;
          },
          onChanged: (_) => _markDirty(),
        ),
        const SizedBox(height: 14),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: _buildCategoryField()),
            const SizedBox(width: 14),
            Expanded(
              child: TextFormField(
                controller: _barcodeController,
                textInputAction: TextInputAction.next,
                decoration: _decoration(
                  'Código de barras',
                  hint: 'Opcional',
                  prefixIcon: Icons.qr_code_2_outlined,
                ),
                validator: (value) {
                  final text = value?.trim() ?? '';
                  if (text.isEmpty) return null;
                  if (text.contains(' ')) {
                    return 'El código no puede tener espacios.';
                  }
                  if (text.length > 60) {
                    return 'El código es muy largo (máx. 60 caracteres).';
                  }
                  return null;
                },
                onChanged: (_) => _markDirty(),
              ),
            ),
          ],
        ),
        if (widget.categories.isEmpty) ...[
          const SizedBox(height: 8),
          const Text(
            'No hay categorías disponibles: el producto se guardará sin categoría.',
            style: TextStyle(
              fontSize: 12.5,
              color: BrandColors.textSecondary,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildCategoryField() {
    return InputDecorator(
      decoration: _decoration('Categoría', prefixIcon: Icons.sell_outlined),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String?>(
          value: _categoryId,
          isDense: true,
          isExpanded: true,
          items: [
            const DropdownMenuItem<String?>(
              value: null,
              child: Text('Sin categoría'),
            ),
            for (final category in widget.categories)
              DropdownMenuItem<String?>(
                value: category.id,
                child: Text(category.name, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: _saving
              ? null
              : (value) {
                  setState(() {
                    _categoryId = value;
                    _dirty = true;
                  });
                },
        ),
      ),
    );
  }

  Widget _buildSaleSection() {
    return _section(
      title: 'Venta y precio',
      icon: Icons.point_of_sale_outlined,
      children: [
        const _FieldLabel('Tipo de venta'),
        SegmentedButton<bool>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment<bool>(
              value: true,
              icon: Icon(Icons.inventory_outlined, size: 18),
              label: Text('Por pieza'),
            ),
            ButtonSegment<bool>(
              value: false,
              icon: Icon(Icons.scale_outlined, size: 18),
              label: Text('A granel'),
            ),
          ],
          selected: {_isByPiece},
          onSelectionChanged: _saving
              ? (_) {}
              : (selection) {
                  if (selection.isEmpty) return;
                  setState(() {
                    _isByPiece = selection.first;
                    _dirty = true;
                  });
                },
        ),
        if (!_isByPiece) ...[
          const SizedBox(height: 14),
          const _FieldLabel('Medida del precio (a granel)'),
          SegmentedButton<MeasureFamily>(
            showSelectedIcon: false,
            segments: [
              for (final family in MeasureFamily.values)
                ButtonSegment<MeasureFamily>(
                  value: family,
                  label: Text(family.label),
                ),
            ],
            selected: {_measureFamily},
            onSelectionChanged: _saving
                ? (_) {}
                : (selection) {
                    if (selection.isEmpty || selection.first == _measureFamily) {
                      return;
                    }
                    setState(() {
                      _measureFamily = selection.first;
                      _measureUnit = _measureFamily.largeUnit;
                      _dirty = true;
                    });
                  },
          ),
          const SizedBox(height: 10),
          SegmentedButton<MeasureUnit>(
            showSelectedIcon: false,
            segments: [
              for (final unit in _measureFamily.units)
                ButtonSegment<MeasureUnit>(
                  value: unit,
                  label: Text(unit.longLabel),
                ),
            ],
            selected: {_measureUnit},
            onSelectionChanged: _saving
                ? (_) {}
                : (selection) {
                    if (selection.isEmpty) return;
                    setState(() {
                      _measureUnit = selection.first;
                      _dirty = true;
                    });
                  },
          ),
          const SizedBox(height: 10),
          DecoratedBox(
            decoration: BoxDecoration(
              color: BrandColors.navySoft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Text(
                'En el punto de venta se pedirá la cantidad en '
                '${_measureFamily.baseUnit.longLabel.toLowerCase()} o en '
                '${_measureFamily.largeUnit.longLabel.toLowerCase()} '
                'y el precio se calcula por '
                '${_measureFamily.largeUnit.longLabel.toLowerCase()}.',
                style: const TextStyle(
                  fontSize: 13,
                  color: BrandColors.textSecondary,
                ),
              ),
            ),
          ),
        ],
        const SizedBox(height: 14),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextFormField(
                controller: _priceController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.,$ ]')),
                ],
                decoration: _decoration(
                  _priceLabel,
                  hint: 'Ej. 15.00',
                  prefixIcon: Icons.attach_money,
                ),
                validator: (value) {
                  final text = value?.trim() ?? '';
                  if (text.isEmpty) return 'Escribe el precio.';
                  final price = parseProductPrice(text);
                  if (price == null || price <= 0) {
                    return 'Escribe un precio válido mayor que cero.';
                  }
                  return null;
                },
                onChanged: (_) => _markDirty(),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: TextFormField(
                controller: _stockController,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9]')),
                ],
                decoration: _decoration(
                  'Stock',
                  hint: 'Opcional',
                  prefixIcon: Icons.production_quantity_limits_outlined,
                ),
                validator: (value) {
                  final text = value?.trim() ?? '';
                  if (text.isEmpty) return null;
                  final stock = parseProductStock(text);
                  if (stock == null || stock < 0) {
                    return 'Usa un entero mayor o igual a cero.';
                  }
                  return null;
                },
                onChanged: (_) => _markDirty(),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildPhotoSection() {
    final pending = _pendingImage;
    final existingUrl = resolveProductImageUrl(
      widget.existingProduct?.imageUrl,
      _service.baseUrl,
    );

    return _section(
      title: 'Foto del producto',
      icon: Icons.photo_outlined,
      children: [
        const Text(
          'La foto se convierte a WebP y se envía en base64 a '
          '/products/{id}/photo como único parámetro photo, así '
          'que el archivo guardado ocupa mucho menos que el original.',
          style: TextStyle(fontSize: 13, color: BrandColors.textSecondary),
        ),
        const SizedBox(height: 14),
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Container(
            height: 190,
            color: BrandColors.navySoft,
            child: pending != null
                ? Image.memory(pending.bytes, fit: BoxFit.cover)
                : existingUrl != null
                ? Image.network(
                    existingUrl,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) =>
                        const _PhotoPlaceholder(),
                    loadingBuilder: (context, child, progress) {
                      if (progress == null) return child;
                      return const _PhotoPlaceholder();
                    },
                  )
                : const _PhotoPlaceholder(),
          ),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            FilledButton.icon(
              onPressed: _pickingImage || _saving ? null : _pickImage,
              style: FilledButton.styleFrom(
                backgroundColor: BrandColors.navyPrimary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 12,
                ),
              ),
              icon: _pickingImage
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.photo_library_outlined, size: 19),
              label: Text(
                _pickingImage
                    ? 'Convirtiendo a WebP…'
                    : pending != null
                    ? 'Cambiar foto'
                    : 'Elegir foto',
              ),
            ),
            if (pending != null)
              OutlinedButton.icon(
                onPressed: _saving ? null : _removePendingImage,
                icon: const Icon(Icons.delete_outline, size: 19),
                label: const Text('Quitar foto nueva'),
              ),
          ],
        ),
        const SizedBox(height: 10),
        if (pending != null)
          Text(
            'Foto lista en WebP · ${pending.dimensionsLabel} · '
            '${_formatBytes(pending.sizeBytes)} (antes '
            '${_formatBytes(pending.sourceSizeBytes)}). Se sube al guardar '
            'el producto.',
            style: const TextStyle(
              fontSize: 13,
              color: BrandColors.textSecondary,
            ),
          )
        else if (_isEditing)
          const Text(
            'Foto actual del producto. Al elegir una nueva se sustituirá '
            'por la versión en WebP cuando guardes.',
            style: TextStyle(fontSize: 13, color: BrandColors.textSecondary),
          ),
      ],
    );
  }

  Widget _buildButtons() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        OutlinedButton(
          onPressed: _saving ? null : _cancel,
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
          ),
          child: const Text('Cancelar'),
        ),
        const SizedBox(width: 12),
        FilledButton.icon(
          onPressed: _saving ? null : _save,
          style: FilledButton.styleFrom(
            backgroundColor: BrandColors.pink,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          ),
          icon: _saving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : Icon(
                  _isEditing ? Icons.save_outlined : Icons.add,
                  size: 19,
                ),
          label: Text(
            _saving
                ? _saveStage
                : _isEditing
                ? 'Guardar cambios'
                : 'Guardar producto',
          ),
        ),
      ],
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: BrandColors.textSecondary,
        ),
      ),
    );
  }
}

class _PhotoPlaceholder extends StatelessWidget {
  const _PhotoPlaceholder();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.add_photo_alternate_outlined,
            size: 44,
            color: BrandColors.navyPrimary,
          ),
          SizedBox(height: 8),
          Text(
            'Sin foto todavía',
            style: TextStyle(color: BrandColors.textSecondary),
          ),
        ],
      ),
    );
  }
}

/// `850 B`, `84.0 KB`, `1.2 MB` para el resumen de la foto.
String _formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}
