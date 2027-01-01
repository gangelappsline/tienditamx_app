/// Modelos de clientes y sus beneficios.
///
/// El teléfono identifica al cliente y se guarda normalizado (solo
/// dígitos, con `+` opcional al inicio); la búsqueda ignora espacios
/// y guiones, de modo que `55 1234 5678` y `5512345678` apuntan al
/// mismo perfil. El parseo tolera nombres de campos en inglés o
/// español y respuestas envueltas en `customer`/`data`.
library;

/// Normaliza un teléfono a solo dígitos, conservando un `+` inicial
/// si el usuario lo escribió (p. ej. `+52 55 1234 5678` →
/// `+525512345678`, `55-1234-5678` → `5512345678`).
String normalizePhone(String input) {
  final trimmed = input.trim();
  final hasPlus = trimmed.startsWith('+');
  final digits = trimmed.replaceAll(RegExp(r'[^0-9]'), '');
  return '${hasPlus ? '+' : ''}$digits';
}

/// Solo los dígitos del teléfono (sin `+`), útil para validar longitud.
String phoneDigits(String input) =>
    normalizePhone(input).replaceAll('+', '');

/// Un teléfono válido tiene entre 10 y 15 dígitos (10 locales en MX o
/// hasta 15 con código de país).
bool isValidPhone(String input) {
  final digits = phoneDigits(input);
  return digits.length >= 10 && digits.length <= 15;
}

/// Saldo y totales de beneficios (cashback) de un cliente.
class CustomerBenefits {
  const CustomerBenefits({
    this.balance = 0,
    this.totalEarned = 0,
    this.totalUsed = 0,
    this.history = const [],
  });

  final double balance;
  final double totalEarned;
  final double totalUsed;
  final List<Map<String, dynamic>> history;

  factory CustomerBenefits.fromJson(Map<String, dynamic> json) {
    return CustomerBenefits(
      balance: _asDouble(
        json['balance'] ?? json['saldo'] ?? json['cashback_balance'] ??
            json['available_balance'] ?? json['available'],
      ),
      totalEarned: _asDouble(
        json['total_earned'] ??
            json['total_acumulado'] ??
            json['earned'] ??
            json['acumulado'],
      ),
      totalUsed: _asDouble(
        json['total_used'] ??
            json['total_usado'] ??
            json['total_redeemed'] ??
            json['redeemed'] ??
            json['usado'],
      ),
      history: _asMapList(
        json['history'] ?? json['historial'] ?? json['movements'] ?? json['movimientos'],
      ),
    );
  }
}

/// Perfil de un cliente de la tienda.
class Customer {
  const Customer({
    required this.id,
    required this.name,
    required this.phone,
    this.email,
    this.benefits,
  });

  final String id;
  final String name;
  final String phone;
  final String? email;
  final CustomerBenefits? benefits;

  /// Iniciales para el avatar (máximo dos letras).
  String get initials {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return (parts.first[0] + parts.last[0]).toUpperCase();
  }

  factory Customer.fromJson(Map<String, dynamic> json) {
    // Algunas respuestas envuelven el cliente en `customer`/`data`.
    final nested = json['customer'] ?? json['cliente'] ?? json['data'];
    final source = nested is Map
        ? Map<String, dynamic>.from(nested)
        : json;

    final benefitsValue = source['benefits'] ?? source['beneficios'];
    final benefits = benefitsValue is Map
        ? CustomerBenefits.fromJson(Map<String, dynamic>.from(benefitsValue))
        : null;

    return Customer(
      id: _asString(source['id'] ?? source['customer_id'] ?? source['cliente_id']) ?? '',
      name: _asString(
            source['name'] ??
                source['nombre'] ??
                source['full_name'] ??
                source['nombre_completo'],
          ) ??
          'Cliente',
      phone: _asString(
            source['phone'] ??
                source['telefono'] ??
                source['phone_number'] ??
                source['celular'],
          ) ??
          '',
      email: _asString(source['email'] ?? source['correo']),
      benefits: benefits,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is Customer && other.id == id && other.phone == phone;

  @override
  int get hashCode => Object.hash(id, phone);
}

String? _asString(Object? value) {
  if (value == null) return null;
  final text = value.toString().trim();
  return text.isEmpty ? null : text;
}

double _asDouble(Object? value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value) ?? 0;
  return 0;
}

List<Map<String, dynamic>> _asMapList(Object? value) {
  if (value is List) {
    return value
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }
  return const [];
}
