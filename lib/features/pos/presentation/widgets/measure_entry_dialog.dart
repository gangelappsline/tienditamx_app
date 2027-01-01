import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/format.dart';
import '../../domain/catalog_models.dart';
import '../../domain/measure.dart';

/// Muestra el diálogo para capturar la cantidad total de un producto
/// a granel (`is_by_piece = 0/false`): se elige la familia (peso o
/// volumen), la unidad (gramos/kilogramos o mililitros/litros) y se
/// teclea el total pesado/medido.
///
/// Regresa la [MeasureSelection] elegida, o null si se cancela.
/// Si [initialBaseAmount] viene dado (el producto ya está en la
/// canasta), el diálogo se abre con esa cantidad precargada y
/// confirmar reemplaza el total anterior.
Future<MeasureSelection?> showMeasureEntryDialog(
  BuildContext context, {
  required PosProduct product,
  double? initialBaseAmount,
  MeasureFamily? initialFamily,
}) {
  return showDialog<MeasureSelection>(
    context: context,
    builder: (context) => MeasureEntryDialog(
      product: product,
      initialBaseAmount: initialBaseAmount,
      initialFamily: initialFamily,
    ),
  );
}

/// Diálogo de captura de cantidad para productos a granel.
/// Ver [showMeasureEntryDialog].
class MeasureEntryDialog extends StatefulWidget {
  const MeasureEntryDialog({
    super.key,
    required this.product,
    this.initialBaseAmount,
    this.initialFamily,
  });

  final PosProduct product;

  /// Cantidad ya capturada en unidades base (g/ml), si el producto
  /// ya está en la canasta.
  final double? initialBaseAmount;

  /// Familia de la cantidad ya capturada, si la hay.
  final MeasureFamily? initialFamily;

  @override
  State<MeasureEntryDialog> createState() => _MeasureEntryDialogState();
}

class _MeasureEntryDialogState extends State<MeasureEntryDialog> {
  late MeasureFamily _family;
  late MeasureUnit _unit;
  late final TextEditingController _controller;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _family = widget.initialFamily ??
        widget.product.measureFamily ??
        widget.product.measureUnit?.family ??
        MeasureFamily.weight;
    final preferredUnit = widget.product.measureUnit;
    _unit = (preferredUnit != null && preferredUnit.family == _family)
        ? preferredUnit
        : _family.baseUnit;
    _controller = TextEditingController(
      text: widget.initialBaseAmount == null
          ? ''
          : formatMeasureValue(_unit.fromBase(widget.initialBaseAmount!)),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Cantidad tecleada, ya convertida a unidades base (g/ml).
  double? get _enteredBaseAmount {
    final parsed = parseMeasureInput(_controller.text);
    return parsed == null ? null : _unit.toBase(parsed);
  }

  bool get _isEditing => widget.initialBaseAmount != null;

  void _onFamilyChanged(Set<MeasureFamily> selection) {
    if (selection.isEmpty || selection.first == _family) return;
    // La cantidad tecleada se conserva: gramos y mililitros son
    // ambas unidades base, así que el número pasa tal cual.
    final baseAmount = _enteredBaseAmount;
    setState(() {
      _family = selection.first;
      _unit = _family.baseUnit;
      _errorText = null;
      if (baseAmount != null) {
        _controller.text = formatMeasureValue(_unit.fromBase(baseAmount));
      }
    });
  }

  void _onUnitChanged(Set<MeasureUnit> selection) {
    if (selection.isEmpty || selection.first == _unit) return;
    // Al cambiar de unidad se convierte lo tecleado para que la
    // cantidad total capturada no cambie (500 g = 0.5 kg).
    final baseAmount = _enteredBaseAmount;
    setState(() {
      _unit = selection.first;
      _errorText = null;
      if (baseAmount != null) {
        _controller.text = formatMeasureValue(_unit.fromBase(baseAmount));
      }
    });
  }

  void _applyPreset(double valueInCurrentUnit) {
    setState(() {
      _controller.text = formatMeasureValue(valueInCurrentUnit);
      _errorText = null;
    });
  }

  void _confirm() {
    final baseAmount = _enteredBaseAmount;
    if (baseAmount == null || baseAmount <= 0) {
      setState(() => _errorText = 'Ingresa una cantidad mayor que cero.');
      return;
    }
    Navigator.of(context).pop(
      MeasureSelection(family: _family, baseAmount: baseAmount),
    );
  }

  /// Cantidades rápidas según la unidad elegida (en esa unidad).
  List<double> get _presets => _unit.isLargeUnit
      ? const [0.25, 0.5, 1, 2, 5]
      : const [100, 250, 500, 1000];

  @override
  Widget build(BuildContext context) {
    final product = widget.product;
    final enteredBase = _enteredBaseAmount;
    final isValid = enteredBase != null && enteredBase > 0;
    final preview = isValid
        ? '${formatMeasuredAmount(enteredBase, _family)} · '
            '${formatMoney(product.price * enteredBase / 1000)}'
        : 'Precio: ${formatMoney(product.price)} por '
            '${_family.largeUnit.shortLabel}';

    return AlertDialog(
      icon: const Icon(Icons.scale_outlined, color: BrandColors.navyPrimary),
      // El título usa el nombre completo del producto, sin recortar.
      title: Text(product.name),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Este producto se vende a granel. Elige cómo lo '
              'pesaste o mediste e ingresa la cantidad total.',
              style: TextStyle(color: BrandColors.textSecondary),
            ),
            const SizedBox(height: 16),
            const _FieldLabel('Tipo de medida'),
            SegmentedButton<MeasureFamily>(
              showSelectedIcon: false,
              segments: [
                for (final family in MeasureFamily.values)
                  ButtonSegment<MeasureFamily>(
                    value: family,
                    label: Text(family.label),
                  ),
              ],
              selected: {_family},
              onSelectionChanged: _onFamilyChanged,
            ),
            const SizedBox(height: 12),
            const _FieldLabel('Unidad'),
            SegmentedButton<MeasureUnit>(
              showSelectedIcon: false,
              segments: [
                for (final unit in _family.units)
                  ButtonSegment<MeasureUnit>(
                    value: unit,
                    label: Text(unit.longLabel),
                  ),
              ],
              selected: {_unit},
              onSelectionChanged: _onUnitChanged,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _controller,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
              ],
              decoration: InputDecoration(
                labelText: 'Cantidad total pesada',
                hintText: _unit.isLargeUnit ? 'Ej. 1.5' : 'Ej. 500',
                suffixText: _unit.shortLabel,
                errorText: _errorText,
                border: const OutlineInputBorder(),
              ),
              onChanged: (_) => setState(() => _errorText = null),
              onSubmitted: (_) => _confirm(),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final preset in _presets)
                  ActionChip(
                    label: Text(
                      '${formatMeasureValue(preset)} ${_unit.shortLabel}',
                    ),
                    onPressed: () => _applyPreset(preset),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            DecoratedBox(
              decoration: BoxDecoration(
                color: BrandColors.navySoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.scale_outlined,
                      size: 18,
                      color: BrandColors.navyPrimary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        preview,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: BrandColors.navy,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _confirm,
          style: FilledButton.styleFrom(
            backgroundColor: BrandColors.navyPrimary,
            foregroundColor: Colors.white,
          ),
          child: Text(_isEditing ? 'Guardar cambios' : 'Agregar a la canasta'),
        ),
      ],
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: const TextStyle(
          fontWeight: FontWeight.w700,
          color: Color(0xFF111A33),
        ),
      ),
    );
  }
}
