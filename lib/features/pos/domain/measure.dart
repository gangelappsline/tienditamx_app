/// Unidades de medida para productos que no se venden por pieza
/// (`is_by_piece = 0/false` en el catálogo): se venden por peso
/// (gramos/kilogramos) o por volumen (mililitros/litros).
///
/// Convención de precios: el `price` de un producto a granel se
/// interpreta como el precio de la unidad grande (1 kg o 1 L).
/// Así, 500 g de un producto de $180.00/kg cuestan $90.00, igual
/// que 0.5 kg o 0.750 L de uno de $180.00/L.
///
/// Las cantidades siempre se guardan normalizadas en la unidad
/// base de su familia (gramos o mililitros) para poder sumarlas,
/// compararlas y mostrarlas sin importar qué unidad tecleó el cajero.
library;

/// Familia de medida de un producto a granel.
enum MeasureFamily {
  /// Peso: gramos y kilogramos.
  weight,

  /// Volumen: mililitros y litros.
  volume,
}

/// Unidad concreta que el cajero puede elegir al capturar la cantidad.
enum MeasureUnit {
  gram,
  kilogram,
  milliliter,
  liter,
}

extension MeasureFamilyX on MeasureFamily {
  /// Unidad base de la familia (g o ml): en ella se guardan las cantidades.
  MeasureUnit get baseUnit => switch (this) {
        MeasureFamily.weight => MeasureUnit.gram,
        MeasureFamily.volume => MeasureUnit.milliliter,
      };

  /// Unidad grande de la familia (kg o L): la unidad del precio.
  MeasureUnit get largeUnit => switch (this) {
        MeasureFamily.weight => MeasureUnit.kilogram,
        MeasureFamily.volume => MeasureUnit.liter,
      };

  /// Etiqueta visible en el selector de familia.
  String get label => switch (this) {
        MeasureFamily.weight => 'Peso',
        MeasureFamily.volume => 'Volumen',
      };

  /// Unidades elegibles de la familia, de la menor a la mayor.
  List<MeasureUnit> get units => [baseUnit, largeUnit];
}

extension MeasureUnitX on MeasureUnit {
  MeasureFamily get family => switch (this) {
        MeasureUnit.gram || MeasureUnit.kilogram => MeasureFamily.weight,
        MeasureUnit.milliliter || MeasureUnit.liter => MeasureFamily.volume,
      };

  /// Cuántas unidades base (g/ml) hay en una unidad de esta clase.
  double get factorToBase => switch (this) {
        MeasureUnit.gram || MeasureUnit.milliliter => 1,
        MeasureUnit.kilogram || MeasureUnit.liter => 1000,
      };

  bool get isLargeUnit =>
      this == MeasureUnit.kilogram || this == MeasureUnit.liter;

  /// Etiqueta corta: `g`, `kg`, `ml`, `L`.
  String get shortLabel => switch (this) {
        MeasureUnit.gram => 'g',
        MeasureUnit.kilogram => 'kg',
        MeasureUnit.milliliter => 'ml',
        MeasureUnit.liter => 'L',
      };

  /// Etiqueta larga para el selector: `Gramos`, `Kilogramos`, etc.
  String get longLabel => switch (this) {
        MeasureUnit.gram => 'Gramos',
        MeasureUnit.kilogram => 'Kilogramos',
        MeasureUnit.milliliter => 'Mililitros',
        MeasureUnit.liter => 'Litros',
      };

  /// Convierte una cantidad expresada en esta unidad a unidades base (g/ml).
  double toBase(double value) => value * factorToBase;

  /// Convierte una cantidad en unidades base (g/ml) a esta unidad.
  /// Solo tiene sentido dentro de la misma familia.
  double fromBase(double baseAmount) => baseAmount / factorToBase;
}

/// Interpreta textos de unidad de la API (`g`, `kg`, `ml`, `L`,
/// `gramos`, `litros`, …). Regresa null si no reconoce el texto.
MeasureUnit? parseMeasureUnit(Object? value) {
  if (value == null) return null;
  final key = value
      .toString()
      .trim()
      .toLowerCase()
      .replaceAll('.', '')
      .replaceAll(' ', '');
  return switch (key) {
    'g' || 'gr' || 'gramo' || 'gramos' => MeasureUnit.gram,
    'kg' || 'kilo' || 'kilos' || 'kilogramo' || 'kilogramos' =>
      MeasureUnit.kilogram,
    'ml' || 'mililitro' || 'mililitros' => MeasureUnit.milliliter,
    'l' || 'lt' || 'litro' || 'litros' => MeasureUnit.liter,
    _ => null,
  };
}

/// Interpreta la familia de un texto de la API: acepta tanto una
/// unidad concreta (`kg`, `ml`) como el nombre de la familia
/// (`peso`, `volumen`). Regresa null si no lo reconoce.
MeasureFamily? parseMeasureFamily(Object? value) {
  final unit = parseMeasureUnit(value);
  if (unit != null) return unit.family;
  if (value == null) return null;
  final key = value.toString().trim().toLowerCase().replaceAll(' ', '');
  return switch (key) {
    'peso' || 'weight' => MeasureFamily.weight,
    'volumen' || 'volume' || 'líquido' || 'liquido' => MeasureFamily.volume,
    _ => null,
  };
}

/// Parsea lo tecleado por el cajero aceptando coma o punto decimal
/// (`500`, `0.5`, `0,5`). Regresa null si no es un número válido.
double? parseMeasureInput(String text) {
  final normalized = text.trim().replaceAll(' ', '').replaceAll(',', '.');
  if (normalized.isEmpty) return null;
  return double.tryParse(normalized);
}

/// Formatea un número de medida sin ceros sobrantes:
/// `2.0 → "2"`, `0.50 → "0.5"`, `1.25 → "1.25"`.
String formatMeasureValue(double value) {
  if (!value.isFinite) return '0';
  if (value == value.roundToDouble()) return value.round().toString();
  var text = value.toStringAsFixed(6);
  while (text.endsWith('0')) {
    text = text.substring(0, text.length - 1);
  }
  if (text.endsWith('.')) {
    text = text.substring(0, text.length - 1);
  }
  return text;
}

/// Etiqueta canónica de una cantidad en unidades base (g/ml):
/// por debajo de 1000 se muestra en la unidad base (`500 g`,
/// `750 ml`) y desde 1000 en la unidad grande (`1 kg`, `1.5 kg`,
/// `1.25 L`).
String formatMeasuredAmount(double baseAmount, MeasureFamily family) {
  if (baseAmount.abs() >= 1000) {
    return '${formatMeasureValue(family.largeUnit.fromBase(baseAmount))} '
        '${family.largeUnit.shortLabel}';
  }
  return '${formatMeasureValue(baseAmount)} ${family.baseUnit.shortLabel}';
}

/// Cantidad total pesada/medida elegida por el cajero en el diálogo
/// de productos a granel, ya normalizada a unidades base (g/ml).
class MeasureSelection {
  const MeasureSelection({
    required this.family,
    required this.baseAmount,
  });

  final MeasureFamily family;

  /// Cantidad total en gramos (peso) o mililitros (volumen).
  final double baseAmount;

  /// La misma cantidad expresada en [unit] (debe ser de la misma familia).
  double amountIn(MeasureUnit unit) => unit.fromBase(baseAmount);

  /// `500 g`, `1.5 kg`, `750 ml`, `1.25 L`, según la cantidad.
  String get label => formatMeasuredAmount(baseAmount, family);

  /// Importe del renglón si el precio del producto es por kg/L.
  double lineTotal(double pricePerLargeUnit) =>
      pricePerLargeUnit * baseAmount / 1000;
}
