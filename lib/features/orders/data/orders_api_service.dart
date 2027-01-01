import 'dart:convert';

import '../../../core/api/api_client.dart';
import '../../../core/api/api_errors.dart';
import '../domain/customer_models.dart';
import '../domain/order_models.dart';

/// Servicio de órdenes contra la API de tienditaMX:
///
/// - `GET /orders`: lista con filtros `from`, `to`, `payment_method`,
///   `customer_id`, `without_customer`, `per_page` y `page`.
/// - `POST /orders`: registra una orden con su lista de productos.
/// - `GET /orders/{id}`: muestra la orden con cliente, productos y
///   cashback.
/// - `DELETE /orders/{id}`: elimina la orden y el cashback generado.
///
/// La orden se vincula al cliente por su teléfono normalizado
/// (`customer_phone`); la API lo relaciona con el `id` del perfil
/// existente. Si el cliente omitió su número, se omiten ambos campos
/// y la orden queda sin cliente.
class OrdersApiService {
  OrdersApiService({required ApiClient client}) : _client = client;

  final ApiClient _client;

  /// Lista órdenes aplicando [query] (fechas, método de pago, cliente,
  /// paginación). Tolerante a listas directas o envueltas en
  /// `orders`/`data`/`items` con `meta`/`links`.
  Future<OrdersPage> fetchOrders([OrderQuery query = const OrderQuery()]) async {
    final params = query.toQueryParameters();
    final response = await _client.get(
      '/orders?${Uri(queryParameters: params).query}',
    );
    if (!response.isSuccess) {
      throw mapApiError(response, resource: 'consultar las órdenes');
    }

    Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } catch (_) {
      throw ApiException(
        'La API respondió ${response.statusCode} pero el contenido '
        'no es un JSON válido.',
        statusCode: response.statusCode,
      );
    }

    List<dynamic> raw;
    int? total;
    int? currentPage;
    int? lastPage;
    bool hasMore = false;

    if (decoded is List) {
      raw = decoded;
    } else if (decoded is Map) {
      final map = Map<String, dynamic>.from(decoded);
      raw = _firstList(
        map,
        const ['orders', 'data', 'items', 'results'],
      );
      final meta = map['meta'];
      if (meta is Map) {
        total = _asInt(meta['total']);
        currentPage = _asInt(meta['current_page']);
        lastPage = _asInt(meta['last_page']);
      }
      total ??= _asInt(map['total']);
      currentPage ??= _asInt(map['current_page']);
      lastPage ??= _asInt(map['last_page']);
      final links = map['links'];
      if (links is Map && links['next'] != null) {
        hasMore = true;
      }
    } else {
      throw ApiException(
        'La API respondió ${response.statusCode} con un formato '
        'inesperado (se esperaba una lista de órdenes).',
        statusCode: response.statusCode,
      );
    }

    if (lastPage != null && currentPage != null) {
      hasMore = currentPage < lastPage;
    }

    final orders = raw
        .whereType<Map>()
        .map((item) => Order.fromJson(Map<String, dynamic>.from(item)))
        .toList();

    return OrdersPage(
      orders: orders,
      total: total,
      currentPage: currentPage,
      lastPage: lastPage,
      hasMore: hasMore,
    );
  }

  /// Muestra una orden por id con cliente, productos y cashback.
  Future<Order> fetchOrder(String id) async {
    final response = await _client.get('/orders/${_encodeId(id)}');
    if (!response.isSuccess) {
      throw mapApiError(response, resource: 'consultar la orden');
    }
    final json = response.json;
    if (json == null) {
      throw ApiException(
        'La API respondió ${response.statusCode} pero el contenido '
        'no es un JSON válido.',
        statusCode: response.statusCode,
      );
    }
    final nested = json['order'] ?? json['data'];
    final source = nested is Map
        ? Map<String, dynamic>.from(nested)
        : json;
    return Order.fromJson(source);
  }

  /// Registra una orden.
  ///
  /// [products] es la lista de renglones en el formato de la API:
  /// `{"product_id": 1, "quantity": 2}`. Para productos a granel la
  /// cantidad se expresa en la unidad del precio (kg o L), p. ej.
  /// `0.5` para 500 g.
  ///
  /// Si [customerPhone] es null o vacío, la orden se guarda sin
  /// cliente (se omiten `customer_phone` y `customer_name`).
  Future<Order> createOrder({
    required PaymentMethod paymentMethod,
    required List<Map<String, Object>> products,
    String? customerPhone,
    String? customerName,
  }) async {
    if (products.isEmpty) {
      throw const ApiException('Agrega al menos un producto a la orden.');
    }

    final normalizedPhone = customerPhone == null || customerPhone.trim().isEmpty
        ? null
        : normalizePhone(customerPhone);
    final trimmedName = customerName == null || customerName.trim().isEmpty
        ? null
        : customerName.trim();

    final payload = <String, Object>{
      'payment_method': paymentMethod.apiValue,
      'products': products,
      if (normalizedPhone != null && normalizedPhone.isNotEmpty)
        'customer_phone': normalizedPhone,
      if (trimmedName != null && trimmedName.isNotEmpty)
        'customer_name': trimmedName,
    };

    final response = await _client.post('/orders', body: payload);
    if (response.isSuccess) {
      final json = response.json;
      if (json == null) {
        throw ApiException(
          'La API registró la orden pero respondió un contenido '
          'que no es JSON válido.',
          statusCode: response.statusCode,
        );
      }
      final nested = json['order'] ?? json['data'];
      final source = nested is Map
          ? Map<String, dynamic>.from(nested)
          : json;
      return Order.fromJson(source);
    }
    throw mapApiError(response, resource: 'registrar la orden');
  }

  /// Elimina una orden (y el cashback que generó).
  Future<void> deleteOrder(String id) async {
    final response = await _client.delete('/orders/${_encodeId(id)}');
    if (!response.isSuccess) {
      throw mapApiError(response, resource: 'eliminar la orden');
    }
  }

  String _encodeId(String id) => Uri.encodeQueryComponent(id.trim());

  List<dynamic> _firstList(Map<String, dynamic> map, List<String> keys) {
    for (final key in keys) {
      final value = map[key];
      if (value is List) return value;
    }
    return const [];
  }

  int? _asInt(Object? value) {
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value);
    return null;
  }
}
