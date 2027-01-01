import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/format.dart';
import '../../domain/measure.dart';
import '../../domain/shopping_cart.dart';

/// Panel lateral de la canasta de compra: renglones con cantidades,
/// totales (subtotal, IVA y total) y botón de cobro.
///
/// [onCheckout] abre el flujo de registro de la orden (teléfono
/// opcional del cliente, método de pago y confirmación).
class CartPanel extends StatelessWidget {
  const CartPanel({
    super.key,
    required this.cart,
    required this.onIncrement,
    required this.onDecrement,
    required this.onClear,
    required this.onCheckout,
    this.onEditMeasured,
    this.onRemoveItem,
  });

  final ShoppingCart cart;
  final ValueChanged<String> onIncrement;
  final ValueChanged<String> onDecrement;
  final VoidCallback onClear;
  final VoidCallback onCheckout;

  /// Editar la cantidad total pesada/medida de un renglón a granel
  /// (por id de producto). Si es null, el botón de edición se muestra
  /// deshabilitado.
  final ValueChanged<String>? onEditMeasured;

  /// Quitar un renglón de la canasta (por id de producto); se usa
  /// para los renglones a granel, que no tienen botones +/-.
  final ValueChanged<String>? onRemoveItem;

  @override
  Widget build(BuildContext context) {
    final items = cart.items;

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(
          left: BorderSide(color: BrandColors.outline),
        ),
        boxShadow: [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 18,
            offset: Offset(-6, 0),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 12, 14),
            child: Row(
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: BrandColors.pink.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Padding(
                    padding: EdgeInsets.all(10),
                    child: Icon(
                      Icons.shopping_basket,
                      color: BrandColors.pink,
                      size: 24,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Canasta',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF111A33),
                        ),
                      ),
                      Text(
                        cart.totalItems == 1
                            ? '1 artículo'
                            : '${cart.totalItems} artículos',
                        style: const TextStyle(
                          color: BrandColors.textSecondary,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Vaciar canasta',
                  icon: const Icon(
                    Icons.delete_sweep_outlined,
                    color: BrandColors.textSecondary,
                  ),
                  onPressed: items.isEmpty ? null : onClear,
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: BrandColors.outline),

          if (items.isEmpty)
            const Expanded(child: _EmptyCart())
          else
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                itemCount: items.length,
                separatorBuilder: (context, index) =>
                    const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final item = items[index];
                  final productId = item.product.id;
                  return _CartRow(
                    item: item,
                    onDecrement: () => onDecrement(productId),
                    onIncrement: () => onIncrement(productId),
                    onEditMeasured: onEditMeasured == null
                        ? null
                        : () => onEditMeasured!(productId),
                    onRemove: onRemoveItem == null
                        ? null
                        : () => onRemoveItem!(productId),
                  );
                },
              ),
            ),

          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: BrandColors.navySoft,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    children: [
                      _TotalRow(
                        label: 'Subtotal',
                        value: formatMoney(cart.subtotal),
                      ),
                      const SizedBox(height: 8),
                      _TotalRow(
                        label: 'IVA (16%)',
                        value: formatMoney(cart.tax),
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 10),
                        child: Divider(height: 1, color: BrandColors.outline),
                      ),
                      Row(
                        children: [
                          const Text(
                            'Total',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF111A33),
                            ),
                          ),
                          const Spacer(),
                          Text(
                            formatMoney(cart.total),
                            style: const TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w800,
                              color: BrandColors.navy,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                _CheckoutButton(
                  enabled: items.isNotEmpty,
                  onPressed: onCheckout,
                ),
                const SizedBox(height: 8),
                const Text(
                  'Las órdenes se registrarán al conectar '
                  'el módulo de ventas.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    color: BrandColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CartRow extends StatelessWidget {
  const _CartRow({
    required this.item,
    required this.onDecrement,
    required this.onIncrement,
    this.onEditMeasured,
    this.onRemove,
  });

  final CartItem item;
  final VoidCallback onDecrement;
  final VoidCallback onIncrement;

  /// Solo aplica a renglones a granel (peso/volumen).
  final VoidCallback? onEditMeasured;

  /// Solo aplica a renglones a granel (peso/volumen).
  final VoidCallback? onRemove;

  String get _priceLabel {
    final product = item.product;
    if (item.isMeasured) {
      return '${formatMoney(product.price)} por '
          '${item.effectiveMeasureFamily.largeUnit.shortLabel}';
    }
    return '${formatMoney(product.price)} c/u';
  }

  @override
  Widget build(BuildContext context) {
    final name = item.product.name;
    final initial = name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase();
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: BrandColors.outline),
        borderRadius: BorderRadius.circular(14),
      ),
      // El nombre va en su propia fila, a todo el ancho útil del
      // renglón y sin límite de líneas: antes compartía la fila con
      // el control de cantidad y el precio ocupaba 76px fijos, así
      // que los nombres largos se cortaban con "…". Ahora el nombre
      // se parte en varias líneas y se ve completo; la cantidad y
      // el importe van en la fila inferior.
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: BrandColors.navySoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: SizedBox(
                  width: 42,
                  height: 42,
                  child: Center(
                    child: Text(
                      initial,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: BrandColors.navyPrimary,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      // Sin maxLines ni ellipsis: el nombre completo,
                      // en una o varias líneas.
                      softWrap: true,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF111A33),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _priceLabel,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: BrandColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                formatMoney(item.lineTotal),
                textAlign: TextAlign.right,
                maxLines: 1,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  color: BrandColors.navy,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (item.isMeasured)
            _MeasuredControls(
              label: item.measuredLabel,
              onEdit: onEditMeasured,
              onRemove: onRemove,
            )
          else
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                _QuantityControl(
                  quantity: item.quantity,
                  onDecrement: onDecrement,
                  onIncrement: onIncrement,
                ),
              ],
            ),
        ],
      ),
    );
  }
}

/// Controles de un renglón a granel: en lugar de +/- muestra la
/// cantidad total pesada/medida (`500 g`, `1.5 kg`, …) con botones
/// para editar ese total o quitar el renglón.
class _MeasuredControls extends StatelessWidget {
  const _MeasuredControls({
    required this.label,
    required this.onEdit,
    required this.onRemove,
  });

  final String label;
  final VoidCallback? onEdit;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: BrandColors.navySoft,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.scale_outlined,
                  size: 15,
                  color: BrandColors.navyPrimary,
                ),
                const SizedBox(width: 5),
                Text(
                  label,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    color: BrandColors.navyPrimary,
                  ),
                ),
              ],
            ),
          ),
        ),
        const Spacer(),
        IconButton(
          tooltip: 'Editar cantidad pesada',
          icon: const Icon(Icons.edit_outlined, size: 19),
          color: BrandColors.navyPrimary,
          padding: const EdgeInsets.all(6),
          constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
          onPressed: onEdit,
        ),
        IconButton(
          tooltip: 'Quitar de la canasta',
          icon: const Icon(Icons.delete_outline, size: 19),
          color: BrandColors.textSecondary,
          padding: const EdgeInsets.all(6),
          constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
          onPressed: onRemove,
        ),
      ],
    );
  }
}

class _QuantityControl extends StatelessWidget {
  const _QuantityControl({
    required this.quantity,
    required this.onDecrement,
    required this.onIncrement,
  });

  final int quantity;
  final VoidCallback onDecrement;
  final VoidCallback onIncrement;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: BrandColors.outline),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'Quitar uno',
            icon: const Icon(Icons.remove, size: 16),
            color: BrandColors.navyPrimary,
            padding: const EdgeInsets.all(6),
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            onPressed: onDecrement,
          ),
          Text(
            '$quantity',
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              color: Color(0xFF111A33),
            ),
          ),
          IconButton(
            tooltip: 'Agregar uno',
            icon: const Icon(Icons.add, size: 16),
            color: BrandColors.navyPrimary,
            padding: const EdgeInsets.all(6),
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            onPressed: onIncrement,
          ),
        ],
      ),
    );
  }
}

class _TotalRow extends StatelessWidget {
  const _TotalRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          label,
          style: const TextStyle(color: BrandColors.textSecondary),
        ),
        const Spacer(),
        Text(
          value,
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            color: Color(0xFF111A33),
          ),
        ),
      ],
    );
  }
}

class _CheckoutButton extends StatelessWidget {
  const _CheckoutButton({required this.enabled, required this.onPressed});

  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: enabled ? BrandColors.brandGradient : null,
          color: enabled ? null : const Color(0xFFC7CEDD),
          borderRadius: BorderRadius.circular(16),
          boxShadow: enabled
              ? [
                  BoxShadow(
                    color: BrandColors.pink.withValues(alpha: 0.35),
                    blurRadius: 18,
                    offset: const Offset(0, 8),
                  ),
                ]
              : const [],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: enabled ? onPressed : null,
            child: const SizedBox(
              height: 54,
              child: Center(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.payments, color: Colors.white, size: 22),
                    SizedBox(width: 10),
                    Text(
                      'Cobrar',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyCart extends StatelessWidget {
  const _EmptyCart();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.shopping_cart_outlined,
              size: 72,
              color: Color(0xFFB9C2D6),
            ),
            SizedBox(height: 14),
            Text(
              'Tu canasta está vacía',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: Color(0xFF111A33),
              ),
            ),
            SizedBox(height: 6),
            Text(
              'Toca un producto para agregarlo aquí.',
              textAlign: TextAlign.center,
              style: TextStyle(color: BrandColors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}
