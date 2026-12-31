import 'package:flutter/material.dart';

import '../../../../core/api/api_client.dart';
import '../../../../core/theme/app_theme.dart';
import '../../domain/auth_service.dart';

/// Formulario de inicio de sesión (correo + contraseña).
///
/// Recibe `onSignIn` desde la pantalla de login, que se encarga de
/// validar las credenciales, recordar el correo si aplica y navegar
/// al punto de venta al entrar correctamente.
class LoginForm extends StatefulWidget {
  const LoginForm({
    super.key,
    required this.onSignIn,
    this.initialEmail,
    this.rememberInitially = false,
  });

  /// Intenta iniciar sesión. Debe lanzar [InvalidCredentialsException]
  /// si las credenciales no son válidas.
  final Future<void> Function(
    String email,
    String password,
    bool remember,
  ) onSignIn;

  final String? initialEmail;
  final bool rememberInitially;

  @override
  State<LoginForm> createState() => _LoginFormState();
}

class _LoginFormState extends State<LoginForm> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final FocusNode _passwordFocus = FocusNode();

  bool _obscurePassword = true;
  bool _remember = false;
  bool _loading = false;
  String? _errorTitle;
  String? _errorMessage;

  static final RegExp _emailRegex = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

  @override
  void initState() {
    super.initState();
    _emailController.text = widget.initialEmail ?? '';
    _remember = widget.rememberInitially;
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  String? _validateEmail(String? value) {
    final email = value?.trim() ?? '';
    if (email.isEmpty) return 'Escribe tu correo electrónico.';
    if (!_emailRegex.hasMatch(email)) {
      return 'Ingresa un correo válido, por ejemplo: caja@tunegocio.mx';
    }
    return null;
  }

  String? _validatePassword(String? value) {
    if (value == null || value.isEmpty) return 'Escribe tu contraseña.';
    if (value.length < 6) {
      return 'Tu contraseña debe tener al menos 6 caracteres.';
    }
    return null;
  }

  Future<void> _submit() async {
    if (_loading) return;
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _loading = true;
      _errorTitle = null;
      _errorMessage = null;
    });

    try {
      await widget.onSignIn(
        _emailController.text.trim(),
        _passwordController.text,
        _remember,
      );
    } on InvalidCredentialsException catch (e) {
      if (!mounted) return;
      setState(() {
        _errorTitle = e.title;
        _errorMessage = e.message;
      });
    } on ApiException catch (e) {
      // Errores de la API ya redactados (sin conexión, 422, 404, 5xx…).
      if (!mounted) return;
      setState(() {
        _errorTitle = 'No pudimos iniciar sesión';
        _errorMessage = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorTitle = 'Algo salió mal';
        _errorMessage =
            'No se pudo completar el inicio de sesión. '
            'Inténtalo de nuevo en unos segundos.';
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _showForgotPasswordHelp() {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Recuperar mi contraseña'),
        content: const Text(
          'Por seguridad, la contraseña la restablece el administrador '
          'de tu tienda desde Configuración → Empleados.\n\n'
          'Si eres el administrador y perdiste el acceso, conserva la '
          'carpeta .tienditamx de este equipo: ahí viven tus datos.',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            style: FilledButton.styleFrom(
              backgroundColor: BrandColors.navyPrimary,
              foregroundColor: Colors.white,
            ),
            child: const Text('Entendido'),
          ),
        ],
      ),
    );
  }

  InputDecoration _decoration({
    required String label,
    required String hint,
    required IconData icon,
    Widget? suffixIcon,
  }) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: BrandColors.outline),
    );
    return InputDecoration(
      labelText: label,
      hintText: hint,
      hintStyle: const TextStyle(color: Color(0xFF9AA5B8)),
      prefixIcon: Icon(icon, color: BrandColors.navyPrimary),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: const Color(0xFFF8FAFF),
      border: border,
      enabledBorder: border,
      focusedBorder: border.copyWith(
        borderSide: const BorderSide(color: BrandColors.pink, width: 2),
      ),
      errorBorder: border.copyWith(
        borderSide: const BorderSide(color: BrandColors.error, width: 1.5),
      ),
      focusedErrorBorder: border.copyWith(
        borderSide: const BorderSide(color: BrandColors.error, width: 2),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    );
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Inicia sesión', style: textTheme.headlineMedium),
          const SizedBox(height: 8),
          Text(
            'Administra ventas, inventario y reportes de tu negocio '
            'desde un solo lugar.',
            style: textTheme.bodyMedium?.copyWith(
              color: BrandColors.textSecondary,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 28),

          if (_errorMessage != null) ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: BrandColors.errorContainer,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: BrandColors.error.withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.error_outline,
                    color: BrandColors.error,
                    size: 22,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _errorTitle ?? 'No pudimos iniciar sesión',
                          style: const TextStyle(
                            color: BrandColors.error,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _errorMessage!,
                          style: const TextStyle(color: BrandColors.error),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
          ],

          TextFormField(
            controller: _emailController,
            autofocus: true,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            autocorrect: false,
            enableSuggestions: false,
            decoration: _decoration(
              label: 'Correo electrónico',
              hint: 'caja@tunegocio.mx',
              icon: Icons.mail_outline,
            ),
            validator: _validateEmail,
            onFieldSubmitted: (_) => _passwordFocus.requestFocus(),
          ),
          const SizedBox(height: 18),

          TextFormField(
            controller: _passwordController,
            focusNode: _passwordFocus,
            obscureText: _obscurePassword,
            textInputAction: TextInputAction.done,
            autocorrect: false,
            enableSuggestions: false,
            decoration: _decoration(
              label: 'Contraseña',
              hint: 'Tu contraseña',
              icon: Icons.lock_outline,
              suffixIcon: IconButton(
                tooltip: _obscurePassword
                    ? 'Mostrar contraseña'
                    : 'Ocultar contraseña',
                icon: Icon(
                  _obscurePassword
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  color: BrandColors.textSecondary,
                ),
                onPressed: () =>
                    setState(() => _obscurePassword = !_obscurePassword),
              ),
            ),
            validator: _validatePassword,
            onFieldSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 6),

          Row(
            children: [
              Checkbox(
                value: _remember,
                activeColor: BrandColors.navyPrimary,
                side: const BorderSide(color: BrandColors.outline),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6),
                ),
                onChanged: (value) =>
                    setState(() => _remember = value ?? false),
              ),
              const Flexible(
                child: Text(
                  'Recuérdame en este equipo',
                  style: TextStyle(color: BrandColors.textSecondary),
                ),
              ),
              const Spacer(),
              TextButton(
                onPressed: _loading ? null : _showForgotPasswordHelp,
                child: const Text(
                  '¿Olvidaste tu contraseña?',
                  style: TextStyle(
                    color: BrandColors.pink,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          _GradientButton(
            loading: _loading,
            onPressed: _loading ? null : _submit,
          ),

          const SizedBox(height: 20),

          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: BrandColors.navySoft,
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.bolt,
                  color: BrandColors.navyPrimary,
                  size: 20,
                ),
                SizedBox(width: 10),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      style: TextStyle(color: BrandColors.navy, height: 1.4),
                      children: [
                        TextSpan(
                          text: 'Acceso demo  ·  ',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        TextSpan(
                          text:
                              'admin@tienditamx.mx / admin123\n'
                              'Caja: caja@tienditamx.mx / caja123',
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _GradientButton extends StatelessWidget {
  const _GradientButton({required this.loading, required this.onPressed});

  final bool loading;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return Opacity(
      opacity: enabled ? 1 : 0.75,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: BrandColors.brandGradient,
          borderRadius: BorderRadius.circular(16),
          boxShadow: enabled
              ? [
                  BoxShadow(
                    color: BrandColors.pink.withValues(alpha: 0.35),
                    blurRadius: 18,
                    offset: const Offset(0, 8),
                  ),
                ]
              : const [],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onPressed,
            child: SizedBox(
              height: 56,
              child: Center(
                child: loading
                    ? const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2.5,
                            ),
                          ),
                          SizedBox(width: 12),
                          Text(
                            'Ingresando…',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      )
                    : const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Iniciar sesión',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          SizedBox(width: 10),
                          Icon(
                            Icons.arrow_forward,
                            color: Colors.white,
                            size: 20,
                          ),
                        ],
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
