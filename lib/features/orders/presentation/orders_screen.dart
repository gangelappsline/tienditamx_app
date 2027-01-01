import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../../../core/api/api_client.dart';
import '../../../core/config/api_config.dart';
import '../../../core/storage/session_storage.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/format.dart';
import '../data/orders_api_service.dart';
import '../data/orders_pdf_exporter.dart';
import '../domain/order_models.dart';
import 'widgets/order_detail_dialog.dart';

/// Consulta administrativa de órdenes: historial de ventas, filtros
/// por fecha y método de pago, detalle/eliminación y exportación a PDF.
///
/// Usa `GET /orders`, `GET /orders/{id}`, `DELETE /orders/{id}` y
/// genera el PDF localmente sin dependencias ni internet.
class OrdersScreen extends StatefulWidget {
  const OrdersScreen({
    super.key,
    this.ordersService,
    this.pdfDirectory,
  });

  /// Permite inyectar un servicio con transporte falso en pruebas.
  final OrdersApiService? ordersService;

  /// Carpeta opcional donde guardar los PDF (por defecto Documentos/tienditaMX).
  final Directory? pdfDirectory;

  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  late final OrdersApiService _service =
      widget.ordersService ??
      OrdersApiService(
        client: ApiClient(
          baseUrl: ApiConfig.apiUrl,
          tokenProvider: SessionStorage().readToken,
        ),
      );

  DateTime? _from;
  DateTime? _to;
  PaymentMethod? _paymentMethod;
  bool _withoutCustomer = false;

  List<Order> _orders = const [];
  bool _loading = true;
  bool _loadingMore = false;
  bool _exporting = false;
  String? _error;
  bool _hasMore = false;
  int _page = 1;
  int _loadSeq = 0;

  @override
  void initState() {
    super.initState();
    _loadOrders();
  }

  OrderQuery _currentQuery({int? page}) => OrderQuery(
        from: _from,
        to: _to,
        paymentMethod: _paymentMethod,
        withoutCustomer: _withoutCustomer,
        page: page,
      );

  Future<void> _loadOrders({int? page}) async {
    final seq = ++_loadSeq;
    final isMore = page != null && page > 1;
    setState(() {
      if (isMore) {
        _loadingMore = true;
      } else {
        _loading = true;
        _error = null;
      }
    });

    try {
      final result = await _service.fetchOrders(_currentQuery(page: page));
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _orders = isMore ? [..._orders, ...result.orders] : result.orders;
        _hasMore = result.hasMore;
        _page = result.currentPage ?? page ?? 1;
        _loading = false;
        _loadingMore = false;
        _error = null;
      });
    } on ApiException catch (e) {
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _error = e.message;
        _loading = false;
        _loadingMore = false;
      });
    } catch (_) {
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _error = 'No se pudieron cargar las órdenes. Inténtalo de nuevo.';
        _loading = false;
        _loadingMore = false;
      });
    }
  }

  void _applyFilters() => _loadOrders();

  void _clearFilters() {
    setState(() {
      _from = null;
      _to = null;
      _paymentMethod = null;
      _withoutCustomer = false;
    });
    _applyFilters();
  }

  Future<void> _pickDate({required bool isFrom}) async {
    final now = DateTime.now();
    final initial = (isFrom ? _from : _to) ?? now;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 1),
      helpText: isFrom ? 'Fecha desde' : 'Fecha hasta',
      confirmText: 'Aceptar',
      cancelText: 'Cancelar',
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (isFrom) {
        _from = DateTime(picked.year, picked.month, picked.day);
      } else {
        _to = DateTime(picked.year, picked.month, picked.day);
      }
    });
    _applyFilters();
  }

  void _applyPreset(String preset) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    setState(() {
      switch (preset) {
        case 'hoy':
          _from = today;
          _to = today;
        case '7dias':
          _from = today.subtract(const Duration(days: 6));
          _to = today;
        case 'mes':
          _from = DateTime(now.year, now.month, 1);
          _to = today;
        default:
          _from = null;
          _to = null;
      }
    });
    _applyFilters();
  }

  Future<void> _openDetail(String id) async {
    final deleted = await showOrderDetailDialog(
      context,
      orderId: id,
      ordersService: _service,
    );
    if (deleted == true && mounted) {
      _showMessage('Orden eliminada.');
      _loadOrders();
    }
  }

  Future<void> _exportPdf() async {
    if (_orders.isEmpty || _exporting) return;
    setState(() => _exporting = true);
    try {
      final path = await OrdersPdfExporter.savePdf(
        orders: _orders,
        from: _from,
        to: _to,
        paymentMethod: _paymentMethod,
        withoutCustomer: _withoutCustomer,
        directory: widget.pdfDirectory,
      );
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.picture_as_pdf, color: BrandColors.pink),
              SizedBox(width: 10),
              Text('PDF exportado'),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Se guardaron ${_orders.length} ${_orders.length == 1 ? 'orden' : 'órdenes'} en:',
              ),
              const SizedBox(height: 8),
              SelectableText(
                path,
                style: const TextStyle(
                  fontSize: 12,
                  color: BrandColors.navyPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cerrar'),
            ),
            if (Platform.isWindows)
              FilledButton.icon(
                onPressed: () {
                  unawaited(
                    Process.run('explorer', [Directory(path).parent.path]),
                  );
                  Navigator.of(context).pop();
                },
                style: FilledButton.styleFrom(
                  backgroundColor: BrandColors.navyPrimary,
                  foregroundColor: Colors.white,
                ),
                icon: const Icon(Icons.folder_open, size: 18),
                label: const Text('Abrir carpeta'),
              ),
          ],
        ),
      );
    } catch (_) {
      if (mounted) {
        _showMessage('No se pudo guardar el PDF. Inténtalo de nuevo.');
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sales = _orders.fold<double>(0, (sum, order) => sum + order.total);
    final withoutCustomerCount =
        _orders.where((order) => !order.hasCustomer).length;

    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FC),
      appBar: AppBar(
        backgroundColor: BrandColors.navy,
        foregroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          tooltip: 'Volver',
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.receipt_long, size: 22),
            SizedBox(width: 10),
            Text('Órdenes y reportes'),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Actualizar',
            icon: const Icon(Icons.refresh),
            onPressed: _loading ? null : () => _loadOrders(),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        children: [
          _buildFilters(),
          const Divider(height: 1, color: BrandColors.outline),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
            child: Row(
              children: [
                _SummaryCard(
                  label: 'Órdenes cargadas',
                  value: '${_orders.length}',
                  icon: Icons.receipt_outlined,
                ),
                const SizedBox(width: 12),
                _SummaryCard(
                  label: 'Ventas (cargadas)',
                  value: formatMoney(sales),
                  icon: Icons.payments_outlined,
                ),
                const SizedBox(width: 12),
                _SummaryCard(
                  label: 'Sin cliente',
                  value: '$withoutCustomerCount',
                  icon: Icons.person_off_outlined,
                ),
                const Spacer(),
                FilledButton.icon(
                  onPressed: _orders.isEmpty || _exporting ? null : _exportPdf,
                  style: FilledButton.styleFrom(
                    backgroundColor: BrandColors.pink,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 14,
                    ),
                  ),
                  icon: _exporting
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.picture_as_pdf, size: 19),
                  label: Text(_exporting ? 'Generando PDF…' : 'Exportar PDF'),
                ),
              ],
            ),
          ),
          Expanded(child: _buildOrdersArea()),
        ],
      ),
    );
  }

  Widget _buildFilters() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(24, 14, 24, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _FilterDateButton(
                label: _from == null
                    ? 'Desde'
                    : 'Desde ${formatDateKey(_from!)}',
                selected: _from != null,
                onTap: () => _pickDate(isFrom: true),
                onClear: _from == null
                    ? null
                    : () {
                        setState(() => _from = null);
                        _applyFilters();
                      },
              ),
              _FilterDateButton(
                label: _to == null ? 'Hasta' : 'Hasta ${formatDateKey(_to!)}',
                selected: _to != null,
                onTap: () => _pickDate(isFrom: false),
                onClear: _to == null
                    ? null
                    : () {
                        setState(() => _to = null);
                        _applyFilters();
                      },
              ),
              SizedBox(
                width: 170,
                child: InputDecorator(
                  decoration: const InputDecoration(
                    labelText: 'Método de pago',
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<PaymentMethod?>(
                      value: _paymentMethod,
                      isDense: true,
                      items: [
                        const DropdownMenuItem<PaymentMethod?>(
                          value: null,
                          child: Text('Todos'),
                        ),
                        for (final method in PaymentMethod.values)
                          DropdownMenuItem<PaymentMethod?>(
                            value: method,
                            child: Text(method.label),
                          ),
                      ],
                      onChanged: (value) {
                        setState(() => _paymentMethod = value);
                        _applyFilters();
                      },
                    ),
                  ),
                ),
              ),
              FilterChip(
                label: const Text('Solo sin cliente'),
                selected: _withoutCustomer,
                onSelected: (value) {
                  setState(() => _withoutCustomer = value);
                  _applyFilters();
                },
              ),
              if (_currentQuery().hasFilters)
                TextButton.icon(
                  onPressed: _clearFilters,
                  icon: const Icon(Icons.filter_alt_off_outlined, size: 17),
                  label: const Text('Limpiar filtros'),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            children: [
              const Text(
                'Rápido:',
                style: TextStyle(
                  fontSize: 12.5,
                  color: BrandColors.textSecondary,
                ),
              ),
              for (final preset in const [
                ('hoy', 'Hoy'),
                ('7dias', 'Últimos 7 días'),
                ('mes', 'Este mes'),
                ('todos', 'Todos'),
              ])
                ActionChip(
                  label: Text(preset.$2),
                  onPressed: () => _applyPreset(preset.$1),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildOrdersArea() {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(color: BrandColors.navyPrimary),
      );
    }
    if (_error != null && _orders.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.cloud_off_outlined,
                size: 56,
                color: BrandColors.pink,
              ),
              const SizedBox(height: 12),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: BrandColors.textSecondary),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => _loadOrders(),
                style: FilledButton.styleFrom(
                  backgroundColor: BrandColors.navyPrimary,
                  foregroundColor: Colors.white,
                ),
                child: const Text('Reintentar'),
              ),
            ],
          ),
        ),
      );
    }
    if (_orders.isEmpty) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.receipt_long_outlined,
              size: 64,
              color: Color(0xFFB9C2D6),
            ),
            SizedBox(height: 12),
            Text(
              'No hay órdenes en este rango de fechas',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: Color(0xFF111A33),
              ),
            ),
            SizedBox(height: 6),
            Text(
              'Cambia los filtros o registra una venta en el punto de venta.',
              style: TextStyle(color: BrandColors.textSecondary),
            ),
          ],
        ),
      );
    }

    return Column(
      children: [
        Expanded(
          child: Scrollbar(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 4, 24, 8),
              child: DataTable(
                columnSpacing: 20,
                horizontalMargin: 14,
                headingRowColor: WidgetStateProperty.all(BrandColors.navySoft),
                columns: const [
                  DataColumn(label: Text('Folio')),
                  DataColumn(label: Text('Fecha')),
                  DataColumn(label: Text('Cliente')),
                  DataColumn(label: Text('Pago')),
                  DataColumn(
                    label: Text('Artículos'),
                    numeric: true,
                  ),
                  DataColumn(label: Text('Total', textAlign: TextAlign.right)),
                  DataColumn(label: Text('Acciones')),
                ],
                rows: [
                  for (final order in _orders)
                    DataRow(
                      cells: [
                        DataCell(
                          Text(
                            '#${order.id}',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                        DataCell(Text(_formatDate(order.createdAt))),
                        DataCell(
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 260),
                            child: Text(
                              order.customerDisplay,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                        DataCell(Text(order.paymentMethod.label)),
                        DataCell(Text('${order.itemCount}')),
                        DataCell(
                          Text(
                            formatMoney(order.total),
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                        DataCell(
                          IconButton(
                            tooltip: 'Ver detalle',
                            icon: const Icon(
                              Icons.visibility_outlined,
                              size: 20,
                            ),
                            color: BrandColors.navyPrimary,
                            onPressed: () => _openDetail(order.id),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
        if (_hasMore)
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 4, 0, 16),
            child: OutlinedButton.icon(
              onPressed: _loadingMore
                  ? null
                  : () => _loadOrders(page: _page + 1),
              icon: _loadingMore
                  ? const SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.expand_more),
              label: Text(_loadingMore ? 'Cargando…' : 'Cargar más órdenes'),
            ),
          ),
      ],
    );
  }

  static String _formatDate(DateTime? date) {
    if (date == null) return '—';
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    return '$day/$month/${date.year} '
        '${date.hour.toString().padLeft(2, '0')}:'
        '${date.minute.toString().padLeft(2, '0')}';
  }
}

class _FilterDateButton extends StatelessWidget {
  const _FilterDateButton({
    required this.label,
    required this.selected,
    required this.onTap,
    this.onClear,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    return InputChip(
      avatar: const Icon(Icons.calendar_today_outlined, size: 16),
      label: Text(label),
      selected: selected,
      onPressed: onTap,
      deleteIcon: onClear == null ? null : const Icon(Icons.close, size: 15),
      onDeleted: onClear,
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: BrandColors.outline),
      ),
      child: Row(
        children: [
          Icon(icon, color: BrandColors.navyPrimary, size: 20),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 11.5,
                  color: BrandColors.textSecondary,
                ),
              ),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF111A33),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
