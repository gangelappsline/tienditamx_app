import 'package:flutter/material.dart';

import '../../../core/api/api_client.dart';
import '../../../core/config/api_config.dart';
import '../../../core/storage/session_storage.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/brand_widgets.dart';
import '../../auth/domain/auth_service.dart';
import '../../auth/presentation/login_screen.dart';
import '../../orders/data/orders_api_service.dart';
import '../../orders/presentation/orders_screen.dart';
import '../../products/data/products_api_service.dart';
import '../../products/presentation/product_management_screen.dart';
import '../data/catalog_api_service.dart';
import 'pos_screen.dart';

/// Pantalla inicial del punto de venta tras iniciar sesión.
///
/// Es la cáscara (shell) sobre la que se construirán los módulos:
/// ventas, inventario, reportes y configuración. Muestra el acceso
/// a cada módulo y permite cerrar sesión.
class PosHomeScreen extends StatelessWidget {
  const PosHomeScreen({
    super.key,
    required this.user,
    this.ordersService,
    this.catalogService,
    this.productsService,
  });

  final AuthUser user;

  /// Servicio de órdenes inyectable (pruebas).
  final OrdersApiService? ordersService;

  /// Servicios del catálogo y de productos inyectables (pruebas);
  /// se usan en la administración de productos del administrador.
  final CatalogApiService? catalogService;
  final ProductsApiService? productsService;

  OrdersApiService _resolveOrdersService() =>
      ordersService ??
      OrdersApiService(
        client: ApiClient(
          baseUrl: ApiConfig.apiUrl,
          tokenProvider: SessionStorage().readToken,
        ),
      );

  void _openPos(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const PosScreen()),
    );
  }

  void _openOrders(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => OrdersScreen(ordersService: _resolveOrdersService()),
      ),
    );
  }

  /// Administración de productos: solo se muestra al administrador.
  /// Catálogo y productos comparten un solo cliente de API.
  void _openProducts(BuildContext context) {
    final client = ApiClient(
      baseUrl: ApiConfig.apiUrl,
      tokenProvider: SessionStorage().readToken,
    );
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ProductManagementScreen(
          catalogService:
              catalogService ?? CatalogApiService(client: client),
          productsService:
              productsService ?? ProductsApiService(client: client),
        ),
      ),
    );
  }

  void _comingSoon(BuildContext context, String module) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$module: módulo en construcción. ¡Próximamente!'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _signOut(BuildContext context) {
    // Borra el token y los datos del usuario guardados (el correo
    // recordado se conserva para precargar el formulario).
    SessionStorage().clearSession();
    // El login se reemplazó al entrar, así que se construye uno nuevo
    // y se limpia todo el historial de navegación.
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final modules =
        <({IconData icon, String title, String subtitle, Color color, VoidCallback action})>[
      (
        icon: Icons.point_of_sale,
        title: 'Punto de venta',
        subtitle: 'Categorías, productos y canasta de compra',
        color: BrandColors.navyPrimary,
        action: () => _openPos(context),
      ),
      // Alta y modificación de productos: solo el administrador.
      if (user.isAdmin)
        (
          icon: Icons.inventory_2_outlined,
          title: 'Productos',
          subtitle: 'Agrega y modifica productos, precios y fotos',
          color: BrandColors.pink,
          action: () => _openProducts(context),
        ),
      (
        icon: Icons.inventory_2,
        title: 'Inventario',
        subtitle: 'Existencias, precios y alertas de stock',
        color: BrandColors.pink,
        action: () => _comingSoon(context, 'Inventario'),
      ),
      (
        icon: Icons.bar_chart,
        title: 'Órdenes y reportes',
        subtitle: 'Historial de ventas, filtros por fecha y exportación a PDF',
        color: BrandColors.orange,
        action: () => _openOrders(context),
      ),
      (
        icon: Icons.settings,
        title: 'Configuración',
        subtitle: 'Logo, impresora, impuestos y empleados',
        color: BrandColors.navy,
        action: () => _comingSoon(context, 'Configuración'),
      ),
    ];

    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FC),
      appBar: AppBar(
        backgroundColor: BrandColors.navy,
        foregroundColor: Colors.white,
        elevation: 0,
        titleSpacing: 24,
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            TienditaLogoIcon(size: 36),
            SizedBox(width: 12),
            Text(
              'tienditaMX',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 20),
            ),
          ],
        ),
        actions: [
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 8),
            child: Chip(
              avatar: Icon(
                Icons.wifi_off,
                size: 16,
                color: BrandColors.navyPrimary,
              ),
              label: Text('Modo local'),
              backgroundColor: Colors.white,
              side: BorderSide.none,
            ),
          ),
          TextButton.icon(
            onPressed: () => _signOut(context),
            icon: const Icon(Icons.logout, color: Colors.white),
            label: const Text(
              'Cerrar sesión',
              style: TextStyle(color: Colors.white),
            ),
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(40, 36, 40, 40),
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 30,
                backgroundColor: BrandColors.pink,
                child: Text(
                  user.initials,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 18),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Hola, ${user.name}',
                    style: const TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF111A33),
                    ),
                  ),
                  Text(
                    '${user.email}  ·  ${user.role}',
                    style: const TextStyle(color: BrandColors.textSecondary),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Text(
            'Tu punto de venta está listo. Elige un módulo para empezar a trabajar:',
            style: TextStyle(color: BrandColors.textSecondary, fontSize: 15),
          ),
          const SizedBox(height: 28),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: modules.length,
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 380,
              mainAxisExtent: 176,
              crossAxisSpacing: 20,
              mainAxisSpacing: 20,
            ),
            itemBuilder: (context, index) {
              final module = modules[index];
              return Card(
                color: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                  side: const BorderSide(color: BrandColors.outline),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: module.action,
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: module.color.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Icon(module.icon, color: module.color, size: 28),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          module.title,
                          style: const TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF111A33),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          module.subtitle,
                          style: const TextStyle(
                            color: BrandColors.textSecondary,
                            height: 1.3,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
