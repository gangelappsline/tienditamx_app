import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/storage/session_storage.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/brand_widgets.dart';
import '../../pos/presentation/pos_home_screen.dart';
import '../domain/auth_service.dart';
import 'widgets/login_form.dart';
import 'widgets/showcase_carousel.dart';

/// Pantalla de inicio de sesión de tienditaMX.
///
/// Distribución en pantalla completa (split screen):
/// - Izquierda: carrusel con imágenes y textos de lo que la tienda
///   puede hacer con tienditaMX.
/// - Derecha: logo superior + formulario de correo y contraseña.
class LoginScreen extends StatefulWidget {
  const LoginScreen({
    super.key,
    this.authService = const LocalDemoAuthService(),
    this.sessionStorage,
  });

  final AuthService authService;
  final SessionStorage? sessionStorage;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  late final SessionStorage _storage =
      widget.sessionStorage ?? SessionStorage();

  String? _rememberedEmail;

  @override
  void initState() {
    super.initState();
    // Lectura síncrona (archivo diminuto): el correo recordado ya
    // viene precargado en el primer cuadro del formulario.
    _rememberedEmail = _storage.readRememberedEmail();
  }

  Future<void> _handleSignIn(
    String email,
    String password,
    bool remember,
  ) async {
    final user = await widget.authService.signIn(
      email: email,
      password: password,
    );

    if (remember) {
      _storage.saveRememberedEmail(email);
    } else {
      _storage.clearRememberedEmail();
    }

    if (!mounted) return;
    // No se espera el Future de la ruta: se completaría recién al
    // salir del punto de venta. Al cerrar sesión, el POS vuelve a
    // construir un login nuevo (ver PosHomeScreen).
    unawaited(
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (context) => PosHomeScreen(user: user),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: LayoutBuilder(
        builder: (context, constraints) {
          final useSideBySide = constraints.maxWidth >= 900;

          if (useSideBySide) {
            return Row(
              children: [
                const Expanded(
                  flex: 55,
                  child: ShowcaseCarousel(),
                ),
                Expanded(
                  flex: 45,
                  child: _LoginPanel(
                    rememberedEmail: _rememberedEmail,
                    onSignIn: _handleSignIn,
                  ),
                ),
              ],
            );
          }

          // Pantallas angostas: carrusel arriba, formulario abajo.
          return Column(
            children: [
              const Expanded(
                flex: 38,
                child: ShowcaseCarousel(compact: true),
              ),
              Expanded(
                flex: 62,
                child: _LoginPanel(
                  rememberedEmail: _rememberedEmail,
                  onSignIn: _handleSignIn,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Panel derecho (o inferior): logo superior, formulario y pie de página.
class _LoginPanel extends StatelessWidget {
  const _LoginPanel({
    required this.rememberedEmail,
    required this.onSignIn,
  });

  final String? rememberedEmail;
  final Future<void> Function(String, String, bool) onSignIn;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Colors.white,
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(48, 36, 48, 32),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Logo en la parte superior del formulario.
                  const TienditaLogo(width: 215),
                  const SizedBox(height: 36),

                  LoginForm(
                    initialEmail: rememberedEmail,
                    rememberInitially: rememberedEmail != null,
                    onSignIn: onSignIn,
                  ),

                  const SizedBox(height: 36),
                  const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.shield_outlined,
                        size: 15,
                        color: BrandColors.textSecondary,
                      ),
                      SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          'tienditaMX · Tus datos se guardan solo en este equipo',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: BrandColors.textSecondary,
                            fontSize: 12.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
