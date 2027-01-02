import 'package:flutter/material.dart';

import '../../../../core/api/api_client.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/format.dart';
import '../../data/customers_api_service.dart';
import '../../domain/customer_models.dart';

/// Sección opcional del cobro para identificar al cliente por teléfono.
///
/// - Si se escribe un teléfono y se busca, consulta
///   `GET /customers/search?phone=...` y muestra el perfil encontrado
///   (nombre, teléfono y saldo de beneficios si la API lo reporta).
/// - Si no existe, ofrece registrarlo con `POST /customers`
///   (`name` y `phone` obligatorios) y vincula la orden al nuevo id.
/// - Si el cliente no quiere dar su número, basta con omitir el paso:
///   se notifica `null` y la orden se guarda sin cliente.
class CustomerSelector extends StatefulWidget {
  const CustomerSelector({
    super.key,
    required this.customersService,
    required this.onCustomerChanged,
  });

  final CustomersApiService customersService;
  final ValueChanged<Customer?> onCustomerChanged;

  @override
  State<CustomerSelector> createState() => _CustomerSelectorState();
}

class _CustomerSelectorState extends State<CustomerSelector> {
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _nameController = TextEditingController();

  Customer? _customer;
  bool _searching = false;
  bool _creating = false;
  bool _showRegister = false;
  String? _message;
  String? _error;

  @override
  void dispose() {
    _phoneController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  void _emit(Customer? customer) {
    setState(() => _customer = customer);
    widget.onCustomerChanged(customer);
  }

  Future<void> _search() async {
    final raw = _phoneController.text;
    final normalized = normalizePhone(raw);
    if (!isValidPhone(normalized)) {
      setState(() {
        _error = 'Ingresa un teléfono válido de 10 a 15 dígitos.';
        _message = null;
      });
      return;
    }

    setState(() {
      _searching = true;
      _error = null;
      _message = null;
      _showRegister = false;
    });
    try {
      final found = await widget.customersService.searchByPhone(normalized);
      if (!mounted) return;
      if (found != null) {
        _emit(found);
        _loadBenefits(found);
      } else {
        setState(() {
          _showRegister = true;
          _message =
              'No encontramos un cliente con ese teléfono. Regístralo para '
              'vincular la orden o continúa sin cliente.';
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'No se pudo buscar el cliente. Inténtalo de nuevo.');
      }
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _loadBenefits(Customer customer) async {
    if (customer.id.isEmpty) return;
    try {
      final benefits =
          await widget.customersService.fetchBenefits(customer.id);
      if (!mounted || _customer?.id != customer.id) return;
      _emit(
        Customer(
          id: customer.id,
          name: customer.name,
          phone: customer.phone,
          email: customer.email,
          benefits: benefits,
        ),
      );
    } catch (_) {
      // Los beneficios son informativos: si el endpoint falla, el
      // perfil ya quedó vinculado y la venta puede continuar.
    }
  }

  Future<void> _register() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Escribe el nombre del cliente.');
      return;
    }
    final phone = _phoneController.text;
    setState(() {
      _creating = true;
      _error = null;
      _message = null;
    });
    try {
      final created = await widget.customersService.create(
        name: name,
        phone: phone,
      );
      if (!mounted) return;
      _emit(created);
      _loadBenefits(created);
    } on ApiException catch (e) {
      // Un 409 significa que el teléfono ya está registrado: se
      // recupera ese perfil para no perder la vinculación.
      if (e.statusCode == 409) {
        try {
          final existing =
              await widget.customersService.searchByPhone(phone);
          if (!mounted) return;
          if (existing != null) {
            _emit(existing);
            _loadBenefits(existing);
            return;
          }
        } catch (_) {
          // Se muestra el error original si no se puede recuperar.
        }
      }
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'No se pudo registrar el cliente. Inténtalo de nuevo.');
      }
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  void _skip() {
    _phoneController.clear();
    _nameController.clear();
    _emit(null);
    setState(() {
      _showRegister = false;
      _error = null;
      _message = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Icon(
              Icons.person_search_outlined,
              color: BrandColors.navyPrimary,
              size: 20,
            ),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'Cliente (opcional)',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF111A33),
                ),
              ),
            ),
            if (_customer != null)
              TextButton.icon(
                onPressed: _skip,
                icon: const Icon(Icons.close, size: 16),
                label: const Text('Quitar cliente'),
              ),
          ],
        ),
        const SizedBox(height: 6),
        const Text(
          'Si el cliente comparte su teléfono, la orden queda vinculada '
          'a su perfil. Si prefiere no darlo, simplemente omite este paso.',
          style: TextStyle(
            fontSize: 12.5,
            color: BrandColors.textSecondary,
            height: 1.35,
          ),
        ),
        const SizedBox(height: 12),
        if (_customer != null) ...[
          _buildCustomerCard(_customer!),
          ..._buildFeedback(),
        ] else ...[
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _phoneController,
                  keyboardType: TextInputType.phone,
                  textInputAction: TextInputAction.search,
                  onEditingComplete: _search,
                  //onFieldSubmitted: (_) => _search(),
                  onChanged: (_) {
                    if (_error != null) setState(() => _error = null);
                  },
                  decoration: InputDecoration(
                    labelText: 'Teléfono del cliente',
                    hintText: '55 1234 5678',
                    prefixIcon: const Icon(
                      Icons.phone_outlined,
                      color: BrandColors.navyPrimary,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 14,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              FilledButton.icon(
                onPressed: _searching ? null : _search,
                style: FilledButton.styleFrom(
                  backgroundColor: BrandColors.navyPrimary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 18,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: _searching
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.search, size: 18),
                label: Text(_searching ? 'Buscando…' : 'Buscar'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              TextButton(
                onPressed: _skip,
                child: const Text('Omitir teléfono / Sin cliente'),
              ),
              const Spacer(),
              if (_phoneController.text.trim().isNotEmpty && !_showRegister)
                const Text(
                  'Enter para buscar',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: BrandColors.textSecondary,
                  ),
                ),
            ],
          ),
          ..._buildFeedback(),
          if (_showRegister) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: BrandColors.navySoft,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: BrandColors.outline),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Registrar nuevo cliente',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF111A33),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _nameController,
                    textInputAction: TextInputAction.done,
                    onEditingComplete: _register,
                    //onFieldSubmitted: (_) => _register(),
                    decoration: InputDecoration(
                      labelText: 'Nombre completo',
                      hintText: 'Ej. María López',
                      prefixIcon: const Icon(Icons.badge_outlined),
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      OutlinedButton(
                        onPressed: _creating ? null : _skip,
                        child: const Text('Continuar sin cliente'),
                      ),
                      const SizedBox(width: 10),
                      const Spacer(),
                      FilledButton.icon(
                        onPressed: _creating ? null : _register,
                        style: FilledButton.styleFrom(
                          backgroundColor: BrandColors.pink,
                          foregroundColor: Colors.white,
                        ),
                        icon: _creating
                            ? const SizedBox(
                                width: 15,
                                height: 15,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.person_add_alt_1, size: 17),
                        label: Text(
                          _creating ? 'Registrando…' : 'Registrar y vincular',
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      ],
    );
  }

  Widget _buildCustomerCard(Customer customer) {
    final balance = customer.benefits?.balance ?? 0;
    final subtitle = customer.id.isNotEmpty
        ? '${customer.phone.isNotEmpty ? '${customer.phone}  ·  ' : ''}Cliente #${customer.id}'
        : customer.phone;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: BrandColors.success.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: BrandColors.success.withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor: BrandColors.success,
            child: Text(
              customer.initials,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  customer.name,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                    color: Color(0xFF111A33),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: BrandColors.textSecondary,
                  ),
                ),
                if (customer.benefits != null) ...[
                  const SizedBox(height: 6),
                  Chip(
                    avatar: const Icon(
                      Icons.card_giftcard,
                      size: 15,
                      color: BrandColors.orange,
                    ),
                    label: Text(
                      'Beneficios: ${formatMoney(balance)}',
                      style: const TextStyle(fontSize: 12),
                    ),
                    backgroundColor: Colors.white,
                    side: BorderSide.none,
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ],
            ),
          ),
          const Icon(
            Icons.check_circle,
            color: BrandColors.success,
            size: 22,
          ),
        ],
      ),
    );
  }

  List<Widget> _buildFeedback() {
    if (_error != null) {
      return [
        const SizedBox(height: 8),
        Row(
          children: [
            const Icon(Icons.error_outline, size: 16, color: BrandColors.error),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                _error!,
                style: const TextStyle(
                  color: BrandColors.error,
                  fontSize: 12.5,
                ),
              ),
            ),
          ],
        ),
      ];
    }
    if (_message != null) {
      return [
        const SizedBox(height: 8),
        Text(
          _message!,
          style: const TextStyle(
            fontSize: 12.5,
            color: BrandColors.navyPrimary,
          ),
        ),
      ];
    }
    return const [];
  }
}
