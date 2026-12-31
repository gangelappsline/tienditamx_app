import 'package:flutter_test/flutter_test.dart';

import 'package:tienditamx_app/core/utils/format.dart';
import 'package:tienditamx_app/features/pos/domain/catalog_models.dart';
import 'package:tienditamx_app/features/pos/domain/shopping_cart.dart';

void main() {
  group('ShoppingCart', () {
    const product = PosProduct(
      id: '1',
      name: 'Coca-Cola 600ml',
      price: 100,
      stock: 5,
    );

    test('agrega, suma cantidades y calcula totales con IVA', () {
      final cart = ShoppingCart();

      expect(cart.add(product), isTrue);
      expect(cart.add(product), isTrue);

      expect(cart.quantityOf('1'), 2);
      expect(cart.totalItems, 2);
      expect(cart.subtotal, 200);
      expect(cart.tax, 32);
      expect(cart.total, 232);
    });

    test('decrementar hasta cero quita el renglón', () {
      final cart = ShoppingCart()..add(product);

      cart.decrement('1');

      expect(cart.isEmpty, isTrue);
      expect(cart.quantityOf('1'), 0);
    });

    test('respeta el stock conocido', () {
      const scarce = PosProduct(id: '2', name: 'Chicle', price: 5, stock: 2);
      final cart = ShoppingCart();

      expect(cart.add(scarce), isTrue);
      expect(cart.add(scarce), isTrue);
      expect(cart.add(scarce), isFalse);
      expect(cart.increment('2'), isFalse);
      expect(cart.quantityOf('2'), 2);
    });

    test('un producto agotado no se puede agregar', () {
      const gone = PosProduct(id: '3', name: 'Agua', price: 12, stock: 0);
      final cart = ShoppingCart();

      expect(cart.add(gone), isFalse);
      expect(cart.isEmpty, isTrue);
    });

    test('vaciar y quitar por id', () {
      final cart = ShoppingCart()
        ..add(product)
        ..add(const PosProduct(id: '9', name: 'Otro', price: 10));

      cart.remove('1');
      expect(cart.items.map((i) => i.product.id), ['9']);

      cart.clear();
      expect(cart.isEmpty, isTrue);
    });
  });

  group('formatMoney', () {
    test('formatea montos en pesos con comas y centavos', () {
      expect(formatMoney(0), '\$0.00');
      expect(formatMoney(18.5), '\$18.50');
      expect(formatMoney(1234.5), '\$1,234.50');
      expect(formatMoney(1000000), '\$1,000,000.00');
    });
  });

  group('Parseo tolerante de la API', () {
    test('producto con precio en texto y categoría anidada', () {
      final product = PosProduct.fromJson(const {
        'id': 42,
        'nombre': 'Papas',
        'precio': '22.50',
        'stock': 8,
        'category': {'id': 3, 'name': 'Snacks'},
        'image_url': '/uploads/papas.png',
      });

      expect(product.id, '42');
      expect(product.name, 'Papas');
      expect(product.price, 22.5);
      expect(product.stock, 8);
      expect(product.categoryId, '3');
      expect(product.imageUrl, '/uploads/papas.png');
    });

    test('categoría con id numérico', () {
      final category = ProductCategory.fromJson(const {
        'id': 7,
        'nombre': 'Bebidas',
      });

      expect(category.id, '7');
      expect(category.name, 'Bebidas');
    });
  });
}
