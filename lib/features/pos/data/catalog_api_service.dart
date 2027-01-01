import 'dart:convert';

import '../../../core/api/api_client.dart';
import '../domain/catalog_models.dart';
import 'package:logger/logger.dart';
import 'dart:developer' as developer;
import 'package:flutter/foundation.dart';

/// Servicio del catálogo del punto de venta contra la API:
///
/// - Categorías: `GET /categories`
/// - Productos por categoría: `GET /products?category=<category_id>`
/// - Búsqueda: `GET /products?query=<search>`
///
/// El debounce de 2 segundos al buscar lo maneja la pantalla
/// (espera a que el usuario deje de teclear), no este servicio.
class CatalogApiService {
  CatalogApiService({required ApiClient client}) : _client = client;

  final ApiClient _client;

  var logger = Logger();

  /// URL base de la API (para resolver imágenes relativas).
  String get baseUrl => _client.baseUrl;

  Future<List<ProductCategory>> fetchCategories() async {
    final response = await _client.get('/categories');
    final list = _extractList(response, const ['categories', 'data', 'items']);
    return list
        .whereType<Map>()
        .map(
          (item) => ProductCategory.fromJson(Map<String, dynamic>.from(item)),
        )
        .toList();
  }

  /// Productos de una categoría, o todos si [categoryId] es null.
  Future<List<PosProduct>> fetchProducts({String? categoryId}) async {
    final path = categoryId == null
        ? '/products'
        : '/products?category=${Uri.encodeQueryComponent(categoryId)}';
    final response = await _client.get(path);
    return _parseProducts(response);
  }

  /// Búsqueda libre por nombre (endpoint `/products?query=<search>`).
  Future<List<PosProduct>> searchProducts(String query) async {
    debugPrint('Searching products with query: $query');
    logger.d('Buscando productos con query: $query');
    final path = '/products?query=${Uri.encodeQueryComponent(query.trim())}';
    final response = await _client.get(path);
    return _parseProducts(response);
  }

  List<PosProduct> _parseProducts(ApiResponse response) {
    final list = _extractList(response, const ['products', 'data', 'items']);
    return list
        .whereType<Map>()
        .map((item) => PosProduct.fromJson(Map<String, dynamic>.from(item)))
        .toList();
  }

  /// Valida el código HTTP y extrae la lista de una respuesta que
  /// puede venir como lista directa o envuelta en una llave
  /// (`products`, `categories`, `data`, `items`).
  List<dynamic> _extractList(ApiResponse response, List<String> keys) {
    if (!response.isSuccess) {
      throw _mapError(response);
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

    if (decoded is List) return decoded;
    if (decoded is Map) {
      for (final key in keys) {
        final value = decoded[key];
        if (value is List) return value;
      }
    }

    throw ApiException(
      'La API respondió ${response.statusCode} con un formato '
      'inesperado (se esperaba una lista de elementos).',
      statusCode: response.statusCode,
    );
  }

  ApiException _mapError(ApiResponse response) {
    final detail = _detailMessage(response);
    final code = response.statusCode;

    if (code == 401 || code == 403) {
      return const ApiException(
        'Tu sesión expiró o no tienes permiso para ver el catálogo. '
        'Vuelve a iniciar sesión.',
        statusCode: 401,
      );
    }
    if (code == 404) {
      return ApiException(
        'La API no encontró el recurso solicitado (404) en '
        '${_client.baseUrl}. Revisa que los endpoints del catálogo '
        'estén disponibles.',
        statusCode: code,
      );
    }
    return ApiException(
      detail ??
          'La API respondió con el código $code al pedir el catálogo. '
              'Inténtalo de nuevo.',
      statusCode: code,
    );
  }

  static String? _detailMessage(ApiResponse response) {
    final json = response.json;
    if (json == null) return null;
    final detail = json['detail'] ?? json['message'] ?? json['error'];

    if (detail is String && detail.trim().isNotEmpty) return detail.trim();
    if (detail is List) {
      final messages = <String>[];
      for (final item in detail) {
        if (item is Map && item['msg'] != null) {
          messages.add(item['msg'].toString());
        } else if (item != null) {
          messages.add(item.toString());
        }
      }
      if (messages.isNotEmpty) return messages.join(' · ');
    }
    return null;
  }
}
