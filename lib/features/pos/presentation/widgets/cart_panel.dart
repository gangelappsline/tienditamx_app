import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/format.dart';
import '../../domain/shopping_cart.dart';

/// Panel lateral de la canasta de compra: renglones con cantidades,
/// totales (subtotal, IVA y total) y botón de cobro.
///
/// El registro de la orden en la API está pendiente (siguiente fase),
/// por eso [onCheckout] solo avisa por ahora.
class CartPanel extends StatelessWidget {
  const CartPanel({
    super.key,
    required this.cart,
    required this.onIncrement,
    required this.onDecrement,
    required this.onClear,
    required this.onCheckout,
  });

  final ShoppingCart cart;
  final ValueChanged<String> onIncrement;
  final ValueChanged<String> onDecrement;
  final VoidCallback onClear;
  final VoidCallback onCheckout;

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
                  final product = item.product;
                  return _CartRow(
                    name: product.name,
                    unitPrice: product.price,
                    quantity: item.quantity,
                    lineTotal: item.lineTotal,
                    onDecrement: () => onDecrement(product.id),
                    onIncrement: () => onIncrement(product.id),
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
    required this.name,
    required this.unitPrice,
    required this.quantity,
    required this.lineTotal,
    required this.onDecrement,
    required this.onIncrement,
  });

  final String name;
  final double unitPrice;
  final int quantity;
  final double lineTotal;
  final VoidCallback onDecrement;
  final VoidCallback onIncrement;

  @override
  Widget build(BuildContext context) {
    final initial = name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase();
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        border: Border.all(color: BrandColors.outline),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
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
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF111A33),
                  ),
                ),
                Text(
                  '${formatMoney(unitPrice)} c/u',
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: BrandColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          _QuantityControl(
            quantity: quantity,
            onDecrement: onDecrement,
            onIncrement: onIncrement,
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 76,
            child: Text(
              formatMoney(lineTotal),
              textAlign: TextAlign.right,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                color: BrandColors.navy,
              ),
            ),
          ),
        ],
      ),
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
