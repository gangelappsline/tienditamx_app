import 'package:flutter_test/flutter_test.dart';

import 'package:tienditamx_app/features/pos/domain/catalog_models.dart';
import 'package:tienditamx_app/features/pos/domain/measure.dart';
import 'package:tienditamx_app/features/products/domain/product_input.dart';

void main() {
  group('ProductInput.toJson', () {
    test('producto por pieza completo: categoría numérica e is_by_piece 1',
        () {
      const input = ProductInput(
        name: '  Coca-Cola 600 ml  ',
        price: 15.5,
        categoryId: '3',
        stock: 24,
        barcode: ' 7501234567890 ',
      );

      expect(input.toJson(), {
        'name': 'Coca-Cola 600 ml',
        'price': 15.5,
        'category_id': 3,
        'stock': 24,
        'barcode': '7501234567890',
        'is_by_piece': 1,
      });
    });

    test('omite categoría, stock y código vacíos', () {
      const input = ProductInput(name: 'Agua', price: 12, categoryId: ' ');

      final json = input.toJson();
      expect(json, {'name': 'Agua', 'price': 12.0, 'is_by_piece': 1});
      expect(json.containsKey('category_id'), isFalse);
      expect(json.containsKey('stock'), isFalse);
      expect(json.containsKey('barcode'), isFalse);
    });

    test('categoría no numérica se manda como texto', () {
      const input = ProductInput(
        name: 'Tacos',
        price: 25,
        categoryId: 'comida',
      );

      expect(input.toJson()['category_id'], 'comida');
    });

    test('a granel: is_by_piece 0 y unidad del precio', () {
      const input = ProductInput(
        name: 'Queso panela',
        price: 180,
        isByPiece: false,
        measureUnit: MeasureUnit.kilogram,
      );

      expect(input.toJson(), {
        'name': 'Queso panela',
        'price': 180.0,
        'is_by_piece': 0,
        'unit': 'kg',
      });
    });

    test('por pieza nunca manda unidad aunque venga una', () {
      const input = ProductInput(
        name: 'Leche',
        price: 32,
        measureUnit: MeasureUnit.liter,
      );

      expect(input.toJson().containsKey('unit'), isFalse);
    });

    test('fromProduct precarga todos los campos', () {
      const product = PosProduct(
        id: '9',
        name: 'Jugo de naranja',
        price: 28,
        categoryId: '4',
        stock: 8,
        barcode: '12345',
        isByPiece: false,
        measureFamily: MeasureFamily.volume,
        measureUnit: MeasureUnit.liter,
      );

      final input = ProductInput.fromProduct(product);

      expect(input.name, 'Jugo de naranja');
      expect(input.price, 28);
      expect(input.categoryId, '4');
      expect(input.stock, 8);
      expect(input.barcode, '12345');
      expect(input.isByPiece, isFalse);
      expect(input.measureUnit, MeasureUnit.liter);
      expect(input.toJson()['unit'], 'L');
    });
  });

  group('parseProductPrice', () {
    test('acepta formatos habituales', () {
      expect(parseProductPrice('120'), 120);
      expect(parseProductPrice('120.5'), 120.5);
      expect(parseProductPrice('120,50'), 120.5);
      expect(parseProductPrice(r'$1,234.50'), 1234.5);
      expect(parseProductPrice(' 15 '), 15);
    });

    test('regresa null si no es un número', () {
      expect(parseProductPrice(''), isNull);
      expect(parseProductPrice('   '), isNull);
      expect(parseProductPrice('abc'), isNull);
      expect(parseProductPrice(r'$'), isNull);
    });
  });

  group('parseProductStock', () {
    test('vacío es null (sin stock conocido)', () {
      expect(parseProductStock(''), isNull);
      expect(parseProductStock('  '), isNull);
    });

    test('entero válido y rechazos', () {
      expect(parseProductStock('12'), 12);
      expect(parseProductStock(' 0 '), 0);
      expect(parseProductStock('1.5'), isNull);
      expect(parseProductStock('abc'), isNull);
    });
  });
}
