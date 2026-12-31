/// Formatea un monto como moneda mexicana: `$1,234.50`.
/// Sin dependencias (no usa `intl`): suficiente para el punto de venta.
String formatMoney(num value) {
  final negative = value < 0;
  final absolute = value.abs();
  final fixed = absolute.toStringAsFixed(2);
  final parts = fixed.split('.');
  final integerPart = parts[0];
  final decimalPart = parts.length > 1 ? parts[1] : '00';

  final grouped = StringBuffer();
  for (var i = 0; i < integerPart.length; i++) {
    grouped.write(integerPart[i]);
    final remaining = integerPart.length - i - 1;
    if (remaining > 0 && remaining % 3 == 0) {
      grouped.write(',');
    }
  }

  return '${negative ? '-' : ''}\$${grouped.toString()}.$decimalPart';
}
