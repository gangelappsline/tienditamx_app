import 'package:flutter_test/flutter_test.dart';

import 'package:tienditamx_app/core/utils/format.dart';
import 'package:tienditamx_app/features/pos/domain/catalog_models.dart';
import 'package:tienditamx_app/features/pos/domain/measure.dart';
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

  group('Productos a granel (is_by_piece = 0/false)', () {
    const cheese = PosProduct(
      id: '10',
      name: 'Queso panela',
      price: 180,
      isByPiece: false,
    );

    test('la cantidad pesada reemplaza el total anterior, no se suma', () {
      final cart = ShoppingCart();

      expect(
        cart.addMeasured(
          cheese,
          baseAmount: 500,
          family: MeasureFamily.weight,
        ),
        isTrue,
      );
      expect(cart.measuredAmountOf('10'), 500);
      expect(cart.quantityOf('10'), 0);
      // 500 g a $180.00/kg = $90.00; cuenta como un artículo.
      expect(cart.items.single.lineTotal, 90);
      expect(cart.items.single.measuredLabel, '500 g');
      expect(cart.subtotal, 90);
      expect(cart.totalItems, 1);

      // Capturar de nuevo el total: 750 g reemplaza a los 500 g.
      expect(
        cart.addMeasured(
          cheese,
          baseAmount: 750,
          family: MeasureFamily.weight,
        ),
        isTrue,
      );
      expect(cart.measuredAmountOf('10'), 750);
      expect(cart.items.single.lineTotal, 135);
      expect(cart.totalItems, 1);

      // En kilogramos: 1500 g = 1.5 kg.
      expect(
        cart.addMeasured(
          cheese,
          baseAmount: 1500,
          family: MeasureFamily.weight,
        ),
        isTrue,
      );
      expect(cart.items.single.measuredLabel, '1.5 kg');
      expect(cart.items.single.lineTotal, 270);
    });

    test('por volumen: mililitros y litros convierten igual', () {
      const milk = PosProduct(
        id: '11',
        name: 'Leche bronca',
        price: 100,
        isByPiece: false,
      );
      final cart = ShoppingCart();

      expect(
        cart.addMeasured(
          milk,
          baseAmount: 750,
          family: MeasureFamily.volume,
        ),
        isTrue,
      );
      expect(cart.items.single.measuredLabel, '750 ml');
      expect(cart.items.single.lineTotal, 75);

      expect(
        cart.addMeasured(
          milk,
          baseAmount: 1250,
          family: MeasureFamily.volume,
        ),
        isTrue,
      );
      expect(cart.items.single.measuredLabel, '1.25 L');
      expect(cart.items.single.lineTotal, 125);
    });

    test('un renglón a granel no se maneja con +/- ni como pieza', () {
      final cart = ShoppingCart()
        ..addMeasured(
          cheese,
          baseAmount: 500,
          family: MeasureFamily.weight,
        );

      // add() por pieza rechaza los productos a granel.
      expect(cart.add(cheese), isFalse);
      expect(cart.increment('10'), isFalse);

      cart.decrement('10');
      expect(cart.measuredAmountOf('10'), 500);

      cart.remove('10');
      expect(cart.isEmpty, isTrue);
    });

    test('cantidades inválidas o productos por pieza se rechazan', () {
      final cart = ShoppingCart();

      expect(
        cart.addMeasured(
          cheese,
          baseAmount: 0,
          family: MeasureFamily.weight,
        ),
        isFalse,
      );
      expect(
        cart.addMeasured(
          const PosProduct(id: '12', name: 'Huevo', price: 5),
          baseAmount: 100,
          family: MeasureFamily.weight,
        ),
        isFalse,
      );
      expect(cart.isEmpty, isTrue);
    });

    test('totalItems mezcla piezas y renglones a granel', () {
      final cart = ShoppingCart()
        ..add(const PosProduct(id: '1', name: 'Coca-Cola', price: 20))
        ..add(const PosProduct(id: '1', name: 'Coca-Cola', price: 20))
        ..addMeasured(
          cheese,
          baseAmount: 500,
          family: MeasureFamily.weight,
        );

      expect(cart.totalItems, 3);
      expect(cart.subtotal, 130);
    });
  });

  group('Medidas', () {
    test('conversiones entre unidades de la misma familia', () {
      expect(MeasureUnit.kilogram.toBase(1.5), 1500);
      expect(MeasureUnit.liter.toBase(0.25), 250);
      expect(MeasureUnit.gram.fromBase(750), 750);
      expect(MeasureUnit.milliliter.fromBase(1500), 1500);
      expect(MeasureUnit.kilogram.family, MeasureFamily.weight);
      expect(MeasureUnit.liter.family, MeasureFamily.volume);
    });

    test('etiqueta canónica en unidad base o unidad grande', () {
      expect(formatMeasuredAmount(500, MeasureFamily.weight), '500 g');
      expect(formatMeasuredAmount(1000, MeasureFamily.weight), '1 kg');
      expect(formatMeasuredAmount(1500, MeasureFamily.weight), '1.5 kg');
      expect(formatMeasuredAmount(750, MeasureFamily.volume), '750 ml');
      expect(formatMeasuredAmount(1250, MeasureFamily.volume), '1.25 L');
      expect(formatMeasuredAmount(999.5, MeasureFamily.weight), '999.5 g');
    });

    test('parseo de unidades y de lo tecleado por el cajero', () {
      expect(parseMeasureUnit(' KG '), MeasureUnit.kilogram);
      expect(parseMeasureUnit('gramos'), MeasureUnit.gram);
      expect(parseMeasureUnit('L'), MeasureUnit.liter);
      expect(parseMeasureUnit('ml'), MeasureUnit.milliliter);
      expect(parseMeasureUnit('pieza'), isNull);
      expect(parseMeasureFamily('volumen'), MeasureFamily.volume);
      expect(parseMeasureFamily('peso'), MeasureFamily.weight);
      expect(parseMeasureInput('0,5'), 0.5);
      expect(parseMeasureInput('abc'), isNull);
    });

    test('MeasureSelection convierte y calcula el importe', () {
      const selection = MeasureSelection(
        family: MeasureFamily.weight,
        baseAmount: 500,
      );

      expect(selection.amountIn(MeasureUnit.gram), 500);
      expect(selection.amountIn(MeasureUnit.kilogram), 0.5);
      expect(selection.label, '500 g');
      expect(selection.lineTotal(180), 90);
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

    test('formato actual de la API: foto en "photo", presentación y stock', () {
      final product = PosProduct.fromJson(const {
        'id': 1,
        'name': 'Refresco de cola',
        'category_id': 1,
        'supplier_id': 3,
        'presentation': '600 ml',
        'unit': 'botella',
        'price': '25.00',
        'is_bulk': false,
        'is_by_piece': true,
        'rotation_priority': 'alta',
        'stock': 0,
        'photo':
            'http://127.0.0.1:8000/storage/products/1/4b9a7df1-30de-481b-'
            '9b8b-4efb41c5b2ae.webp',
        'category': {'id': 1, 'name': 'Bebidas no alcohólicas'},
        'supplier': {'id': 3, 'name': 'Coca-Cola FEMSA'},
      });

      expect(product.id, '1');
      expect(product.name, 'Refresco de cola');
      expect(product.price, 25.0);
      expect(product.stock, 0);
      expect(product.isByPiece, isTrue);
      expect(product.isOutOfStock, isTrue);
      expect(
        product.imageUrl,
        'http://127.0.0.1:8000/storage/products/1/4b9a7df1-30de-481b-'
        '9b8b-4efb41c5b2ae.webp',
      );
      expect(product.presentation, '600 ml');
      expect(product.categoryId, '1');
    });

    test('producto sin foto ni precio no rompe el parseo', () {
      final product = PosProduct.fromJson(const {
        'id': 2,
        'name': 'Refresco de cola',
        'presentation': '2 L',
        'price': null,
        'photo': null,
        'stock': 0,
      });

      expect(product.imageUrl, isNull);
      expect(product.presentation, '2 L');
      expect(product.price, 0);
      expect(product.stock, 0);
    });

    test('is_by_piece 0/false es a granel; 1/true es por pieza', () {
      PosProduct parse(Object? value, {bool include = true}) {
        return PosProduct.fromJson({
          'id': 20,
          'name': 'Queso',
          'price': 180,
          if (include) 'is_by_piece': value,
        });
      }

      expect(parse(0).isByPiece, isFalse);
      expect(parse(0).isMeasured, isTrue);
      expect(parse(false).isMeasured, isTrue);
      expect(parse('0').isMeasured, isTrue);
      expect(parse('false').isMeasured, isTrue);
      expect(parse(1).isByPiece, isTrue);
      expect(parse(true).isByPiece, isTrue);
      expect(parse('1').isByPiece, isTrue);
      // Sin el campo, el comportamiento anterior se conserva: por pieza.
      expect(parse(null, include: false).isByPiece, isTrue);
    });

    test('unidad reportada por la API define familia y unidad', () {
      final byKilo = PosProduct.fromJson(const {
        'id': 21,
        'name': 'Queso',
        'price': 180,
        'is_by_piece': 0,
        'unit': 'kg',
      });
      expect(byKilo.measureFamily, MeasureFamily.weight);
      expect(byKilo.measureUnit, MeasureUnit.kilogram);

      final byMilliliter = PosProduct.fromJson(const {
        'id': 22,
        'name': 'Crema',
        'price': 60,
        'is_by_piece': false,
        'unidad_medida': 'ml',
      });
      expect(byMilliliter.measureFamily, MeasureFamily.volume);
      expect(byMilliliter.measureUnit, MeasureUnit.milliliter);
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

  group('Canasta → cuerpo de POST /orders', () {
    test('envía piezas como enteros y a granel en kg o L', () {
      const coke = PosProduct(id: '10', name: 'Coca-Cola', price: 18.5);
      const cheese = PosProduct(
        id: '13',
        name: 'Queso panela',
        price: 180,
        isByPiece: false,
      );

      final cart = ShoppingCart()
        ..add(coke)
        ..add(coke)
        ..addMeasured(
          cheese,
          baseAmount: 500,
          family: MeasureFamily.weight,
        );

      expect(cart.toOrderProducts(), [
        {'product_id': 10, 'quantity': 2},
        {'product_id': 13, 'quantity': 0.5},
      ]);
    });
  });
}
