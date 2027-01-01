import 'customer_models.dart';

/// Métodos de pago permitidos por la API de órdenes.
enum PaymentMethod {
  efectivo,
  tarjeta,
  transferencia;

  /// Valor exacto que espera la API (`payment_method`).
  String get apiValue => name;

  /// Etiqueta legible para la interfaz.
  String get label => switch (this) {
        PaymentMethod.efectivo => 'Efectivo',
        PaymentMethod.tarjeta => 'Tarjeta',
        PaymentMethod.transferencia => 'Transferencia',
      };

  /// Interpreta el valor devuelto por la API sin distinguir mayúsculas
  /// ni acentos (`Efectivo`, `efectivo`, `TARJETA`, etc.).
  static PaymentMethod? fromApi(Object? value) {
    if (value == null) return null;
    final key = value
        .toString()
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z]'), '');
    for (final method in PaymentMethod.values) {
      if (method.name == key) return method;
    }
    return null;
  }
}

/// Filtros de la lista de órdenes (`GET /orders`).
class OrderQuery {
  const OrderQuery({
    this.from,
    this.to,
    this.paymentMethod,
    this.customerId,
    this.withoutCustomer = false,
    this.perPage = 100,
    this.page,
  });

  /// Fecha inicial (inclusive), se envía como `YYYY-MM-DD`.
  final DateTime? from;

  /// Fecha final (inclusive), se envía como `YYYY-MM-DD`.
  final DateTime? to;
  final PaymentMethod? paymentMethod;
  final String? customerId;
  final bool withoutCustomer;
  final int perPage;
  final int? page;

  bool get hasFilters =>
      from != null ||
      to != null ||
      paymentMethod != null ||
      (customerId != null && customerId!.trim().isNotEmpty) ||
      withoutCustomer;

  /// Parámetros de consulta listos para la API.
  Map<String, String> toQueryParameters() {
    final params = <String, String>{'per_page': '$perPage'};
    if (from != null) params['from'] = formatDateKey(from!);
    if (to != null) params['to'] = formatDateKey(to!);
    if (paymentMethod != null) params['payment_method'] = paymentMethod!.apiValue;
    if (customerId != null && customerId!.trim().isNotEmpty) {
      params['customer_id'] = customerId!.trim();
    }
    if (withoutCustomer) params['without_customer'] = '1';
    if (page != null) params['page'] = '$page';
    return params;
  }

  OrderQuery copyWith({int? page}) => OrderQuery(
        from: from,
        to: to,
        paymentMethod: paymentMethod,
        customerId: customerId,
        withoutCustomer: withoutCustomer,
        perPage: perPage,
        page: page ?? this.page,
      );

  /// `YYYY-MM-DD` sin depender de `intl`.
  static String formatDateKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';
}

String formatDateKey(DateTime date) => OrderQuery.formatDateKey(date);

/// Producto dentro de una orden.
class OrderItem {
  const OrderItem({
    required this.productId,
    required this.name,
    required this.quantity,
    this.unitPrice,
    this.lineTotal,
  });

  final String productId;
  final String name;
  final double quantity;
  final double? unitPrice;
  final double? lineTotal;

  factory OrderItem.fromJson(Map<String, dynamic> json) {
    final product = json['product'] ?? json['producto'];
    final productMap = product is Map
        ? Map<String, dynamic>.from(product)
        : const <String, dynamic>{};

    return OrderItem(
      productId: _asString(
            json['product_id'] ??
                json['id'] ??
                productMap['id'] ??
                json['sku'],
          ) ??
          '',
      name: _asString(
            json['name'] ??
                json['nombre'] ??
                json['product_name'] ??
                productMap['name'] ??
                productMap['nombre'],
          ) ??
          'Producto',
      quantity: _asDouble(json['quantity'] ?? json['cantidad']),
      unitPrice: _nullableDouble(
        json['unit_price'] ??
            json['price'] ??
            json['precio'] ??
            productMap['price'] ??
            productMap['precio'],
      ),
      lineTotal: _nullableDouble(
        json['line_total'] ??
            json['subtotal'] ??
            json['total'] ??
            json['importe'],
      ),
    );
  }
}

/// Orden registrada en la API.
class Order {
  const Order({
    required this.id,
    required this.createdAt,
    required this.paymentMethod,
    required this.total,
    this.subtotal,
    this.tax,
    this.cashback,
    this.customer,
    this.customerName,
    this.customerPhone,
    this.items = const [],
    this.status,
  });

  final String id;
  final DateTime? createdAt;
  final PaymentMethod paymentMethod;
  final double total;
  final double? subtotal;
  final double? tax;
  final double? cashback;

  /// Cliente vinculado, si la orden tiene uno.
  final Customer? customer;

  /// Datos planos del cliente cuando la API no devuelve el objeto
  /// completo (o para órdenes históricas sin perfil).
  final String? customerName;
  final String? customerPhone;
  final List<OrderItem> items;
  final String? status;

  bool get hasCustomer =>
      customer != null ||
      (customerName != null && customerName!.trim().isNotEmpty) ||
      (customerPhone != null && customerPhone!.trim().isNotEmpty);

  /// Texto para mostrar en la columna/línea de cliente.
  String get customerDisplay {
    final name = customer?.name ?? customerName;
    final phone = customer?.phone ?? customerPhone;
    if (name != null && name.trim().isNotEmpty &&
        phone != null && phone.trim().isNotEmpty) {
      return '$name · $phone';
    }
    if (name != null && name.trim().isNotEmpty) return name;
    if (phone != null && phone.trim().isNotEmpty) return phone;
    return 'Sin cliente';
  }

  int get itemCount => items.isEmpty
      ? 0
      : items.fold(0, (sum, item) => sum + item.quantity.round());

  factory Order.fromJson(Map<String, dynamic> json) {
    final customerValue = json['customer'] ?? json['cliente'];
    final customerMap = customerValue is Map
        ? Map<String, dynamic>.from(customerValue)
        : const <String, dynamic>{};
    final customer = customerValue is Map ? Customer.fromJson(customerMap) : null;

    return Order(
      id: _asString(json['id'] ?? json['order_id'] ?? json['folio']) ?? '',
      createdAt: _asDate(
        json['created_at'] ??
            json['date'] ??
            json['fecha'] ??
            json['order_date'],
      ),
      paymentMethod: PaymentMethod.fromApi(
            json['payment_method'] ?? json['metodo_pago'] ?? json['method'],
          ) ??
          PaymentMethod.efectivo,
      total: _asDouble(
        json['total'] ?? json['total_amount'] ?? json['grand_total'],
      ),
      subtotal: _nullableDouble(json['subtotal'] ?? json['sub_total']),
      tax: _nullableDouble(json['tax'] ?? json['iva'] ?? json['tax_amount']),
      cashback: _nullableDouble(
        json['cashback'] ??
            json['cashback_amount'] ??
            json['cashback_generated'],
      ),
      customer: customer,
      customerName: _asString(
            json['customer_name'] ??
                json['nombre_cliente'] ??
                customerMap['name'] ??
                customerMap['nombre'],
          ) ??
          customer?.name,
      customerPhone: _asString(
            json['customer_phone'] ??
                json['telefono_cliente'] ??
                customerMap['phone'] ??
                customerMap['telefono'],
          ) ??
          customer?.phone,
      items: _asOrderItems(
        json['order_items'] ??
            json['items'] ??
            json['products'] ??
            json['productos'],
      ),
      status: _asString(json['status'] ?? json['estatus']),
    );
  }
}

/// Una página de órdenes devuelta por `GET /orders`.
class OrdersPage {
  const OrdersPage({
    required this.orders,
    this.total,
    this.currentPage,
    this.lastPage,
    this.hasMore = false,
  });

  final List<Order> orders;
  final int? total;
  final int? currentPage;
  final int? lastPage;
  final bool hasMore;
}

String? _asString(Object? value) {
  if (value == null) return null;
  final text = value.toString().trim();
  return text.isEmpty ? null : text;
}

double _asDouble(Object? value) => _nullableDouble(value) ?? 0;

double? _nullableDouble(Object? value) {
  if (value is num) return value.toDouble();
  if (value is String) {
    return double.tryParse(value.replaceAll(',', ''));
  }
  return null;
}

DateTime? _asDate(Object? value) {
  if (value == null) return null;
  final text = value.toString().trim();
  if (text.isEmpty) return null;
  return DateTime.tryParse(text);
}

List<OrderItem> _asOrderItems(Object? value) {
  if (value is List) {
    return value
        .whereType<Map>()
        .map((item) => OrderItem.fromJson(Map<String, dynamic>.from(item)))
        .toList();
  }
  return const [];
}
