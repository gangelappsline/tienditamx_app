import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/brand_widgets.dart';
import '../domain/order_models.dart';

/// Confirmación visible al cajero tras registrar una orden.
Future<void> showOrderSuccessDialog(
  BuildContext context, {
  required Order order,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      contentPadding: EdgeInsets.zero,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const AwningStripes(height: 10),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 22, 24, 0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircleAvatar(
                  radius: 32,
                  backgroundColor: BrandColors.success.withValues(alpha: 0.12),
                  child: const Icon(
                    Icons.check_circle,
                    color: BrandColors.success,
                    size: 44,
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  '¡Orden registrada!',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF111A33),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  order.id.isNotEmpty ? 'Folio #${order.id}' : 'Venta completada',
                  style: const TextStyle(
                    color: BrandColors.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 18),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: BrandColors.navySoft,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    children: [
                      _Row('Cliente', order.customerDisplay),
                      const SizedBox(height: 8),
                      _Row('Método de pago', order.paymentMethod.label),
                      const SizedBox(height: 8),
                      _Row('Total', formatMoney(order.total), bold: true),
                      if (order.cashback != null && order.cashback! > 0) ...[
                        const SizedBox(height: 8),
                        _Row(
                          'Cashback generado',
                          formatMoney(order.cashback!),
                          color: BrandColors.success,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      actionsPadding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
      actions: [
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            style: FilledButton.styleFrom(
              backgroundColor: BrandColors.navyPrimary,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text('Listo, siguiente venta'),
          ),
        ),
      ],
    ),
  );
}

class _Row extends StatelessWidget {
  const _Row(this.label, this.value, {this.bold = false, this.color});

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
