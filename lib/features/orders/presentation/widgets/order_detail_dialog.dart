import 'package:flutter/material.dart';

import '../../../../core/api/api_client.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/format.dart';
import '../../data/orders_api_service.dart';
import '../../domain/order_models.dart';

/// Muestra el detalle de una orden (`GET /orders/{id}`) con cliente,
/// productos, totales y cashback. Regresa `true` si la orden se eliminó.
Future<bool> showOrderDetailDialog(
  BuildContext context, {
  required String orderId,
  required OrdersApiService ordersService,
}) async {
  return await showDialog<bool>(
        context: context,
        builder: (_) => _OrderDetailDialog(
          orderId: orderId,
          ordersService: ordersService,
        ),
      ) ??
      false;
}

class _OrderDetailDialog extends StatefulWidget {
  const _OrderDetailDialog({
    required this.orderId,
    required this.ordersService,
  });

  final String orderId;
  final OrdersApiService ordersService;

  @override
  State<_OrderDetailDialog> createState() => _OrderDetailDialogState();
}

class _OrderDetailDialogState extends State<_OrderDetailDialog> {
  Order? _order;
  String? _error;
  bool _loading = true;
  bool _deleting = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final order = await widget.ordersService.fetchOrder(widget.orderId);
      if (!mounted) return;
      setState(() {
        _order = order;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'No se pudo cargar el detalle de la orden.');
      }
    }
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('¿Eliminar esta orden?'),
        content: const Text(
          'Se eliminará la orden y el cashback que generó. Esta acción '
          'no se puede deshacer.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: FilledButton.styleFrom(backgroundColor: BrandColors.error),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _deleting = true);
    try {
      await widget.ordersService.deleteOrder(widget.orderId);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _deleting = false;
          _error = e.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _deleting = false;
          _error = 'No se pudo eliminar la orden. Inténtalo de nuevo.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 720),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 12, 12),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Detalle de la orden',
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF111A33),
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(false),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: BrandColors.outline),
            Flexible(
              child: _loading
                  ? const Padding(
                      padding: EdgeInsets.all(48),
                      child: Center(
                        child: CircularProgressIndicator(
                          color: BrandColors.navyPrimary,
                        ),
                      ),
                    )
                  : _error != null && _order == null
                      ? Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _error!,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: BrandColors.error,
                                ),
                              ),
                              const SizedBox(height: 12),
                              TextButton(
                                onPressed: _load,
                                child: const Text('Reintentar'),
                              ),
                            ],
                          ),
                        )
                      : _buildBody(_order!),
            ),
            if (_error != null && _order != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text(
                  _error!,
                  style: const TextStyle(
                    color: BrandColors.error,
                    fontSize: 12.5,
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 18),
              child: Row(
                children: [
                  OutlinedButton.icon(
                    onPressed: _deleting ? null : _delete,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: BrandColors.error,
                      side: const BorderSide(color: BrandColors.error),
                    ),
                    icon: const Icon(Icons.delete_outline, size: 18),
                    label: Text(_deleting ? 'Eliminando…' : 'Eliminar orden'),
                  ),
                  const Spacer(),
                  FilledButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    style: FilledButton.styleFrom(
                      backgroundColor: BrandColors.navyPrimary,
                      foregroundColor: Colors.white,
                    ),
                    child: const Text('Cerrar'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(Order order) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: BrandColors.navySoft,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              children: [
                _DetailRow('Folio', '#${order.id}'),
                const SizedBox(height: 8),
                if (order.createdAt != null) ...[
                  _DetailRow(
                    'Fecha',
                    '${order.createdAt!.day.toString().padLeft(2, '0')}/'
                    '${order.createdAt!.month.toString().padLeft(2, '0')}/'
                    '${order.createdAt!.year} '
                    '${order.createdAt!.hour.toString().padLeft(2, '0')}:'
                    '${order.createdAt!.minute.toString().padLeft(2, '0')}',
                  ),
                  const SizedBox(height: 8),
                ],
                _DetailRow('Cliente', order.customerDisplay),
                const SizedBox(height: 8),
                _DetailRow('Método de pago', order.paymentMethod.label),
              ],
            ),
          ),
          const SizedBox(height: 18),
          const Text(
            'Productos',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: Color(0xFF111A33),
            ),
          ),
          const SizedBox(height: 8),
          if (order.items.isEmpty)
            const Text(
              'La API no devolvió el detalle de productos.',
              style: TextStyle(color: BrandColors.textSecondary),
            )
          else
            ...order.items.map(
              (item) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        item.name,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '× ${_formatQuantity(item.quantity)}',
                      style: const TextStyle(color: BrandColors.textSecondary),
                    ),
                    const SizedBox(width: 12),
                    SizedBox(
                      width: 90,
                      child: Text(
                        item.lineTotal != null
                            ? formatMoney(item.lineTotal!)
                            : item.unitPrice != null
                                ? formatMoney(item.unitPrice! * item.quantity)
                                : '—',
                        textAlign: TextAlign.right,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          const Divider(height: 24, color: BrandColors.outline),
          if (order.subtotal != null) ...[
            _DetailRow('Subtotal', formatMoney(order.subtotal!)),
            const SizedBox(height: 8),
          ],
          if (order.tax != null) ...[
            _DetailRow('IVA', formatMoney(order.tax!)),
            const SizedBox(height: 8),
          ],
          _DetailRow('Total', formatMoney(order.total), bold: true),
          if (order.cashback != null && order.cashback! > 0) ...[
            const SizedBox(height: 10),
            _DetailRow(
              'Cashback generado',
              formatMoney(order.cashback!),
              color: BrandColors.success,
            ),
          ],
        ],
      ),
    );
  }

  static String _formatQuantity(double value) => value == value.roundToDouble()
      ? value.toInt().toString()
      : value
          .toStringAsFixed(3)
          .replaceAll(RegExp(r'0+$'), '')
          .replaceAll(RegExp(r'\.$'), '');
}

class _DetailRow extends StatelessWidget {
  const _DetailRow(
    this.label,
    this.value, {
    this.bold = false,
    this.color,
  });

  final String label;
  final String value;
  final bool bold;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          label,
          style: const TextStyle(
            color: BrandColors.textSecondary,
            fontSize: 13,
          ),
        ),
        const Spacer(),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: TextStyle(
              fontWeight: bold ? FontWeight.w800 : FontWeight.w700,
              fontSize: bold ? 16 : 13,
              color: color ?? const Color(0xFF111A33),
            ),
          ),
        ),
      ],
    );
  }
}
