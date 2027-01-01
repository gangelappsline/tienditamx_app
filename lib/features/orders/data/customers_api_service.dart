import 'dart:convert';

import '../../../core/api/api_client.dart';
import '../../../core/api/api_errors.dart';
import '../domain/customer_models.dart';

/// Servicio de clientes contra la API de tienditaMX:
///
/// - `GET /customers/search?phone=<teléfono>`: búsqueda para punto de
///   venta. Ignora espacios y guiones en el teléfono.
/// - `GET /customers?phone=…&search=…&per_page=…`: listado.
/// - `POST /customers`: registra un cliente (`name` y `phone` obligatorios).
/// - `GET /customers/{id}`: muestra un cliente.
/// - `GET /customers/{id}/benefits`: saldo, totales e historial.
///
/// Un teléfono duplicado responde 409; ese caso se traduce a un
/// [ApiException] con el mensaje de la API para poder recuperar el
/// cliente existente con [searchByPhone].
class CustomersApiService {
  CustomersApiService({required ApiClient client}) : _client = client;

  final ApiClient _client;

  /// Busca un cliente por teléfono. Regresa null si la API no lo
  /// encuentra (404, cuerpo vacío o lista vacía).
  Future<Customer?> searchByPhone(String phone) async {
    final normalized = normalizePhone(phone);
    if (normalized.isEmpty) return null;

    final response = await _client.get(
      '/customers/search?phone=${Uri.encodeQueryComponent(normalized)}',
    );

    if (response.statusCode == 404) return null;
    if (!response.isSuccess) {
      throw mapApiError(response, resource: 'buscar clientes');
    }

    final customer = _parseCustomerResponse(response.body);
    if (customer == null || customer.id.isEmpty) return null;
    return customer;
  }

  /// Lista clientes (filtros opcionales `phone`, `search`, `per_page`).
  Future<List<Customer>> fetchCustomers({
    String? phone,
    String? search,
    int? perPage,
  }) async {
    final params = <String, String>{};
    if (phone != null && phone.trim().isNotEmpty) {
      params['phone'] = normalizePhone(phone);
    }
    if (search != null && search.trim().isNotEmpty) {
      params['search'] = search.trim();
    }
    if (perPage != null) params['per_page'] = '$perPage';
    final path = params.isEmpty
        ? '/customers'
        : '/customers?${Uri(queryParameters: params).query}';

    final response = await _client.get(path);
    if (!response.isSuccess) {
      throw mapApiError(response, resource: 'listar clientes');
    }
    return _parseCustomerList(response.body);
  }

  /// Muestra un cliente por id.
  Future<Customer> fetchCustomer(String id) async {
    final response = await _client.get('/customers/${_encodeId(id)}');
    if (!response.isSuccess) {
      throw mapApiError(response, resource: 'consultar el cliente');
    }
    final customer = _parseCustomerResponse(response.body);
    if (customer == null) {
      throw ApiException(
        'La API no devolvió los datos del cliente.',
        statusCode: response.statusCode,
      );
    }
    return customer;
  }

  /// Registra un cliente nuevo (`name` y `phone` obligatorios).
  Future<Customer> create({
    required String name,
    required String phone,
  }) async {
    final trimmedName = name.trim();
    final normalized = normalizePhone(phone);
    if (trimmedName.isEmpty) {
      throw const ApiException('Escribe el nombre del cliente.');
    }
    if (!isValidPhone(normalized)) {
      throw const ApiException(
        'Ingresa un teléfono válido de 10 a 15 dígitos.',
      );
    }

    final response = await _client.post(
      '/customers',
      body: {'name': trimmedName, 'phone': normalized},
    );

    if (response.isSuccess) {
      final customer = _parseCustomerResponse(response.body);
      if (customer != null) return customer;
      return Customer(id: '', name: trimmedName, phone: normalized);
    }
    if (response.statusCode == 409) {
      throw ApiException(
        apiErrorMessage(response.json) ??
            'Ya existe un cliente registrado con ese teléfono.',
        statusCode: 409,
      );
    }
    throw mapApiError(response, resource: 'registrar el cliente');
  }

  /// Saldo, totales e historial de beneficios de un cliente.
  Future<CustomerBenefits> fetchBenefits(String customerId) async {
    final response = await _client.get(
      '/customers/${_encodeId(customerId)}/benefits',
    );
    if (!response.isSuccess) {
      throw mapApiError(response, resource: 'consultar los beneficios');
    }
    final json = response.json;
    if (json == null) {
      throw ApiException(
        'La API respondió ${response.statusCode} pero el contenido '
        'no es un JSON válido.',
        statusCode: response.statusCode,
      );
    }
    // Puede venir plano o envuelto en `benefits`/`data`/`customer`.
    final nested = json['benefits'] ?? json['beneficios'] ?? json['data'];
    if (nested is Map) {
      return CustomerBenefits.fromJson(Map<String, dynamic>.from(nested));
    }
    return CustomerBenefits.fromJson(json);
  }

  String _encodeId(String id) => Uri.encodeQueryComponent(id.trim());

  /// Parsea respuestas directas (`{id, name, phone}`) o envueltas en
  /// `customer`, `data` o una lista de un solo elemento.
  Customer? _parseCustomerResponse(String body) {
    Object? decoded;
    try {
      decoded = jsonDecode(body);
    } catch (_) {
      return null;
    }
    if (decoded is Map) {
      final map = Map<String, dynamic>.from(decoded);
      if (map['customer'] is Map || map['cliente'] is Map) {
        return Customer.fromJson(map);
      }
      if (map.containsKey('id') ||
          map.containsKey('customer_id') ||
          map.containsKey('name') ||
          map.containsKey('nombre') ||
          map.containsKey('phone') ||
          map.containsKey('telefono')) {
        return Customer.fromJson(map);
      }
      final list = _firstList(map, const ['customers', 'data', 'items', 'results']);
      if (list.isNotEmpty && list.first is Map) {
        return Customer.fromJson(Map<String, dynamic>.from(list.first));
      }
      return null;
    }
    if (decoded is List && decoded.isNotEmpty && decoded.first is Map) {
      return Customer.fromJson(Map<String, dynamic>.from(decoded.first));
    }
    return null;
  }

  List<Customer> _parseCustomerList(String body) {
    Object? decoded;
    try {
      decoded = jsonDecode(body);
    } catch (_) {
      throw const ApiException(
        'La API devolvió una respuesta que no es JSON válido.',
      );
    }
    final list = decoded is List
        ? decoded
        : decoded is Map
            ? _firstList(
                Map<String, dynamic>.from(decoded),
                const ['customers', 'data', 'items', 'results'],
              )
            : const [];
    return list
        .whereType<Map>()
        .map((item) => Customer.fromJson(Map<String, dynamic>.from(item)))
        .toList();
  }

  List<dynamic> _firstList(Map<String, dynamic> map, List<String> keys) {
    for (final key in keys) {
      final value = map[key];
      if (value is List) return value;
    }
    return const [];
  }
}
