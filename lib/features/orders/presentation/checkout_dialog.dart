import 'package:flutter/material.dart';

import '../../../core/api/api_client.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/brand_widgets.dart';
import '../../pos/domain/shopping_cart.dart';
import '../data/customers_api_service.dart';
import '../data/orders_api_service.dart';
import '../domain/customer_models.dart';
import '../domain/order_models.dart';
import 'widgets/customer_selector.dart';

/// Resultado de un cobro exitoso.
class CheckoutResult {
  const CheckoutResult({required this.order, this.customer});

  final Order order;
  final Customer? customer;
}

/// Abre el flujo de cobro: teléfono opcional del cliente, método de
/// pago y confirmación de la orden contra `POST /orders`.
Future<CheckoutResult?> showCheckoutDialog(
  BuildContext context, {
  required ShoppingCart cart,
  required OrdersApiService ordersService,
  required CustomersApiService customersService,
}) {
  return showDialog<CheckoutResult>(
    context: context,
    barrierDismissible: false,
    builder: (_) => CheckoutDialog(
      cart: cart,
      ordersService: ordersService,
      customersService: customersService,
    ),
  );
}

/// Diálogo de cobro del punto de venta.
class CheckoutDialog extends StatefulWidget {
  const CheckoutDialog({
    super.key,
    required this.cart,
    required this.ordersService,
    required this.customersService,
  });

  final ShoppingCart cart;
  final OrdersApiService ordersService;
  final CustomersApiService customersService;

  @override
  State<CheckoutDialog> createState() => _CheckoutDialogState();
}

class _CheckoutDialogState extends State<CheckoutDialog> {
  PaymentMethod _paymentMethod = PaymentMethod.efectivo;
  Customer? _customer;
  bool _submitting = false;
  String? _error;

  Future<void> _confirm() async {
    if (widget.cart.isEmpty || _submitting) return;
    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      final order = await widget.ordersService.createOrder(
        paymentMethod: _paymentMethod,
        products: widget.cart.toOrderProducts(),
        customerPhone: _customer?.phone,
        customerName: _customer?.name,
      );
      if (!mounted) return;
      Navigator.of(context).pop(
        CheckoutResult(order: order, customer: _customer),
      );
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'No se pudo registrar la orden. Inténtalo de nuevo.',
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const AwningStripes(height: 10),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
              child: Row(
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: BrandColors.navySoft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Padding(
                      padding: EdgeInsets.all(10),
                      child: Icon(
                        Icons.receipt_long,
                        color: BrandColors.navyPrimary,
                        size: 24,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Registrar orden',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF111A33),
                          ),
                        ),
                        Text(
                          'Confirma los datos antes de cobrar',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: BrandColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Cerrar',
                    icon: const Icon(Icons.close),
                    onPressed: _submitting
                        ? null
                        : () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    CustomerSelector(
                      customersService: widget.customersService,
                      onCustomerChanged: (customer) {
                        setState(() => _customer = customer);
                      },
                    ),
                    const Divider(height: 28, color: BrandColors.outline),
                    const Text(
                      'Método de pago',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF111A33),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 10,
                      children: [
                        for (final method in PaymentMethod.values)
                          ChoiceChip(
                            avatar: Icon(
                              _paymentIcon(method),
                              size: 18,
                              color: _paymentMethod == method
                                  ? Colors.white
                                  : BrandColors.navyPrimary,
                            ),
                            label: Text(method.label),
                            selected: _paymentMethod == method,
                            selectedColor: BrandColors.navyPrimary,
                            backgroundColor: BrandColors.navySoft,
                            labelStyle: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: _paymentMethod == method
                                  ? Colors.white
                                  : const Color(0xFF111A33),
                            ),
                            side: BorderSide(
                              color: _paymentMethod == method
                                  ? BrandColors.navyPrimary
                                  : BrandColors.outline,
                            ),
                            onSelected: _submitting
                                ? null
                                : (_) => setState(() => _paymentMethod = method),
                          ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: BrandColors.navySoft,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Column(
                        children: [
                          _SummaryRow(
                            label:
                                '${widget.cart.totalItems} ${widget.cart.totalItems == 1 ? 'artículo' : 'artículos'}',
                            value: formatMoney(widget.cart.subtotal),
                            bold: false,
                          ),
                          const SizedBox(height: 8),
                          _SummaryRow(
                            label: 'IVA (16%)',
                            value: formatMoney(widget.cart.tax),
                            bold: false,
                          ),
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 10),
                            child: Divider(height: 1, color: BrandColors.outline),
                          ),
                          _SummaryRow(
                            label: 'Total a cobrar',
                            value: formatMoney(widget.cart.total),
                            bold: true,
                          ),
                        ],
                      ),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: BrandColors.errorContainer,
                          borderRadius: BorderRadius.circular(12),
                        ),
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
                                _error!,
                                style: const TextStyle(
                                  color: BrandColors.error,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
              child: Row(
                children: [
                  OutlinedButton(
                    onPressed: _submitting
                        ? null
                        : () => Navigator.of(context).pop(),
                    child: const Text('Cancelar'),
                  ),
                  const SizedBox(width: 12),
                  const Spacer(),
                  SizedBox(
                    height: 48,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: _submitting ? null : BrandColors.brandGradient,
                        color: _submitting ? BrandColors.outline : null,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Material(
                        color: Colors.transparent,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onPressed: _submitting ? null : _confirm,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (_submitting)
                                  const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                else
                                  const Icon(
                                    Icons.check_circle_outline,
                                    color: Colors.white,
                                    size: 20,
                                  ),
                                const SizedBox(width: 8),
                                Text(
                                  _submitting
                                      ? 'Registrando…'
                                      : 'Confirmar venta · ${formatMoney(widget.cart.total)}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 15,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static IconData _paymentIcon(PaymentMethod method) => switch (method) {
        PaymentMethod.efectivo => Icons.payments_outlined,
        PaymentMethod.tarjeta => Icons.credit_card,
        PaymentMethod.transferencia => Icons.account_balance_wallet_outlined,
      };
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    required this.label,
    required this.value,
    required this.bold,
  });

  final String label;
  final String value;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          label,
          style: TextStyle(
            color: bold ? const Color(0xFF111A33) : BrandColors.textSecondary,
            fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
            fontSize: bold ? 15 : 13.5,
          ),
        ),
        const Spacer(),
        Text(
          value,
          style: TextStyle(
            color: bold ? BrandColors.navy : const Color(0xFF111A33),
            fontWeight: bold ? FontWeight.w800 : FontWeight.w700,
            fontSize: bold ? 17 : 13.5,
          ),
        ),
      ],
    );
  }
}
