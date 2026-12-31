import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/brand_widgets.dart';

/// Una lámina del carrusel de bienvenida: imagen + texto que muestra
/// al cliente todo lo que puede hacer con tienditaMX.
class ShowcaseSlide {
  const ShowcaseSlide({
    required this.image,
    required this.icon,
    required this.badge,
    required this.title,
    required this.description,
  });

  final String image;
  final IconData icon;
  final String badge;
  final String title;
  final String description;
}

const List<ShowcaseSlide> kShowcaseSlides = [
  ShowcaseSlide(
    image: 'assets/images/carousel_pos.jpg',
    icon: Icons.point_of_sale,
    badge: 'Punto de venta',
    title: 'Cobra en segundos,\nsin filas en tu negocio',
    description:
        'Escanea productos, cobra en efectivo, tarjeta o transferencia '
        'y entrega el ticket al instante. Todo pensado para vender rápido.',
  ),
  ShowcaseSlide(
    image: 'assets/images/carousel_inventario.jpg',
    icon: Icons.inventory_2,
    badge: 'Inventario inteligente',
    title: 'Tu inventario,\nsiempre bajo control',
    description:
        'Recibe mercancía, ajusta precios y entérate antes de quedarte '
        'sin producto, con alertas de stock bajo y código de barras.',
  ),
  ShowcaseSlide(
    image: 'assets/images/carousel_reportes.jpg',
    icon: Icons.bar_chart,
    badge: 'Reportes y corte de caja',
    title: 'Corte de caja\nsin errores',
    description:
        'Ventas del día, ganancias y reportes claros al cierre. '
        'Sabrás exactamente cuánto ganó tu tiendita, sin cuentas a mano.',
  ),
  ShowcaseSlide(
    image: 'assets/images/carousel_tienda.jpg',
    icon: Icons.storefront,
    badge: 'Autosustentable',
    title: 'Hecho para tu tiendita,\ntrabaje o no el internet',
    description:
        'Tus datos viven en tu computadora y tu tienda se configura '
        'en minutos: logo, impresora, cajón de dinero e impuestos.',
  ),
];

/// Carrusel automático del lado izquierdo del login.
/// Avanza cada pocos segundos, se pausa al pasar el mouse por
/// encima y permite navegar con flechas o con los indicadores.
class ShowcaseCarousel extends StatefulWidget {
  const ShowcaseCarousel({super.key, this.compact = false});

  /// Versión reducida para pantallas angostas: títulos más chicos
  /// y sin descripción, para que el texto no se corte.
  final bool compact;

  @override
  State<ShowcaseCarousel> createState() => _ShowcaseCarouselState();
}

class _ShowcaseCarouselState extends State<ShowcaseCarousel> {
  final PageController _pageController = PageController();
  Timer? _timer;
  bool _hovering = false;
  int _index = 0;

  static const Duration _interval = Duration(seconds: 5);

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(_interval, (_) {
      if (!mounted || _hovering) return;
      final next = (_index + 1) % kShowcaseSlides.length;
      _goToPage(next);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  void _goToPage(int page) {
    if (!_pageController.hasClients) return;
    _pageController.animateToPage(
      page,
      duration: const Duration(milliseconds: 650),
      curve: Curves.easeInOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => _hovering = true,
      onExit: (_) => _hovering = false,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Imágenes a pantalla completa del panel.
          PageView.builder(
            controller: _pageController,
            itemCount: kShowcaseSlides.length,
            onPageChanged: (page) {
              if (mounted) setState(() => _index = page);
            },
            itemBuilder: (context, index) {
              final slide = kShowcaseSlides[index];
              return Image.asset(
                slide.image,
                fit: BoxFit.cover,
                semanticLabel: slide.badge,
              );
            },
          ),

          // Velo degradado azul marino para que el texto se lea bien.
          const DecoratedBox(
            decoration: BoxDecoration(gradient: BrandColors.navyGradient),
          ),

          // Toldo de marca en la parte superior.
          const Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: AwningStripes(),
          ),

          // Texto de la lámina activa.
          Positioned(
            left: widget.compact ? 24 : 48,
            right: widget.compact ? 24 : 48,
            bottom: widget.compact ? 56 : 96,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 450),
              switchInCurve: Curves.easeOut,
              switchOutCurve: Curves.easeIn,
              transitionBuilder: (child, animation) {
                return FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position: Tween<Offset>(
                      begin: const Offset(0, 0.08),
                      end: Offset.zero,
                    ).animate(animation),
                    child: child,
                  ),
                );
              },
              child: _SlideText(
                key: ValueKey<int>(_index),
                slide: kShowcaseSlides[_index],
                compact: widget.compact,
              ),
            ),
          ),

          // Flecha anterior.
          Positioned(
            left: 20,
            top: 0,
            bottom: 0,
            child: Center(
              child: _CarouselArrow(
                icon: Icons.chevron_left,
                tooltip: 'Anterior',
                onPressed: () => _goToPage(
                  (_index - 1 + kShowcaseSlides.length) %
                      kShowcaseSlides.length,
                ),
              ),
            ),
          ),

          // Flecha siguiente.
          Positioned(
            right: 20,
            top: 0,
            bottom: 0,
            child: Center(
              child: _CarouselArrow(
                icon: Icons.chevron_right,
                tooltip: 'Siguiente',
                onPressed: () =>
                    _goToPage((_index + 1) % kShowcaseSlides.length),
              ),
            ),
          ),

          // Indicadores (puntos) clicables.
          Positioned(
            left: widget.compact ? 24 : 48,
            bottom: widget.compact ? 20 : 40,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < kShowcaseSlides.length; i++)
                  _Dot(
                    active: i == _index,
                    onTap: () => _goToPage(i),
                  ),
              ],
            ),
          ),

          // Contador de láminas.
          Positioned(
            right: widget.compact ? 24 : 48,
            bottom: widget.compact ? 16 : 36,
            child: Text(
              '${_index + 1} / ${kShowcaseSlides.length}',
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 13,
                fontWeight: FontWeight.w600,
                letterSpacing: 1.2,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SlideText extends StatelessWidget {
  const _SlideText({
    super.key,
    required this.slide,
    required this.compact,
  });

  final ShowcaseSlide slide;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: BrandColors.pink,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(slide.icon, color: Colors.white, size: 16),
                const SizedBox(width: 8),
                Text(
                  slide.badge.toUpperCase(),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.1,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        Text(
          slide.title,
          style: TextStyle(
            color: Colors.white,
            fontSize: compact ? 26 : 38,
            fontWeight: FontWeight.w800,
            height: 1.12,
            shadows: const [
              Shadow(color: Color(0x66000000), blurRadius: 12),
            ],
          ),
        ),
        if (!compact) ...[
          const SizedBox(height: 14),
          Text(
            slide.description,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16.5,
              height: 1.45,
              shadows: [
                Shadow(color: Color(0x55000000), blurRadius: 8),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _CarouselArrow extends StatelessWidget {
  const _CarouselArrow({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.14),
      shape: const CircleBorder(),
      child: IconButton(
        icon: Icon(icon, color: Colors.white, size: 28),
        tooltip: tooltip,
        onPressed: onPressed,
        padding: const EdgeInsets.all(10),
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.active, required this.onTap});

  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
        width: active ? 30 : 10,
        height: 10,
        margin: const EdgeInsets.only(right: 8),
        decoration: BoxDecoration(
          color: active
              ? BrandColors.amber
              : Colors.white.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(999),
        ),
      ),
    );
  }
}
