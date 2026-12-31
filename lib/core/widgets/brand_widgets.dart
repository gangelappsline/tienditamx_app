import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Tira superior estilo toldo de tiendita: franjas rosas y naranjas
/// con el borde inferior redondeado, como el toldo del logotipo.
class AwningStripes extends StatelessWidget {
  const AwningStripes({super.key, this.height = 26});

  final double height;

  static const List<Color> _colors = [
    BrandColors.pink,
    BrandColors.amber,
    BrandColors.pink,
    BrandColors.orange,
    BrandColors.pink,
    BrandColors.amber,
    BrandColors.pink,
  ];

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final color in _colors)
            Expanded(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: const BorderRadius.only(
                    bottomLeft: Radius.circular(999),
                    bottomRight: Radius.circular(999),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Logotipo completo de tienditaMX (imagen suministrada por el negocio,
/// con fondo transparente) a un ancho dado.
class TienditaLogo extends StatelessWidget {
  const TienditaLogo({super.key, this.width = 220, this.alignment = Alignment.centerLeft});

  final double width;
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: alignment,
      child: Image.asset(
        'assets/images/logo_full.png',
        width: width,
        fit: BoxFit.contain,
        semanticLabel: 'tienditaMX',
      ),
    );
  }
}

/// Solo el ícono de la tiendita (sin texto), ideal para barras y atajos.
class TienditaLogoIcon extends StatelessWidget {
  const TienditaLogoIcon({super.key, this.size = 40});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      'assets/images/logo_icon.png',
      width: size,
      height: size,
      fit: BoxFit.contain,
      semanticLabel: 'tienditaMX',
    );
  }
}
