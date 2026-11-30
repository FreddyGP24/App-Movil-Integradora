import 'dart:async';
import 'package:flutter/material.dart';
import '../widgets/workspace.dart';
import 'package:flutter/services.dart';

import '../models/order_consultation.dart';
import '../services/api_client.dart';
import '../services/app_controller.dart';
import '../widgets/common.dart';
import 'order_detail_screen.dart';
import 'sample_scanner_screen.dart';

class OrdersScreen extends StatefulWidget {
  const OrdersScreen({super.key, required this.controller, this.onOpenOrder});
  final AppController controller;
  final ValueChanged<String>? onOpenOrder;
  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  final _search = TextEditingController();
  Timer? _debounce;
  OrderPage? _result;
  String? _tenant;
  String? _account;
  String? _status;
  String? _error;
  int _page = 1;
  int _request = 0;
  bool _loading = true;
  bool _suspended = false;

  @override
  void initState() {
    super.initState();
    _tenant = widget.controller.activeTenantId;
    _account = widget.controller.user?.id;
    widget.controller.addListener(_contextChanged);
    _load();
  }

  @override
  void didUpdateWidget(covariant OrdersScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_contextChanged);
      widget.controller.addListener(_contextChanged);
      _tenant = widget.controller.activeTenantId;
      _account = widget.controller.user?.id;
      _suspended = false;
      _search.clear();
      _status = null;
      _page = 1;
      _load();
    }
  }

  @override
  void dispose() {
    _request++;
    widget.controller.removeListener(_contextChanged);
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _contextChanged() {
    final next = widget.controller.activeTenantId;
    final account = widget.controller.user?.id;
    if (next == _tenant && account == _account) {
      if (widget.controller.authenticated) {
        if (_suspended) {
          _suspended = false;
          _load();
        }
        return;
      }
      _request++;
      _debounce?.cancel();
      _suspended = true;
      setState(() {
        _result = null;
        _loading = false;
        _error = null;
      });
      return;
    }
    _request++;
    _debounce?.cancel();
    _search.clear();
    setState(() {
      _tenant = next;
      _account = account;
      _suspended = false;
      _result = null;
      _status = null;
      _page = 1;
      _error = null;
      _loading = widget.controller.authenticated;
    });
    if (widget.controller.authenticated) _load();
  }

  Future<void> _load({int? page}) async {
    final controller = widget.controller;
    final tenant = controller.activeTenantId;
    final request = ++_request;
    _debounce?.cancel();
    if (!controller.authenticated || tenant == null) {
      if (mounted) {
        setState(() {
          _result = null;
          _loading = false;
        });
      }
      return;
    }
    setState(() {
      _page = page ?? _page;
      _loading = true;
      _result = null;
      _error = null;
    });
    try {
      final result = await controller.labApi.ordersPage(
        laboratoryId: tenant,
        page: _page,
        search: _search.text,
        status: _status,
      );
      if (!mounted ||
          request != _request ||
          controller.activeTenantId != tenant ||
          !controller.authenticated) {
        return;
      }
      setState(() {
        _result = result;
        _loading = false;
      });
    } catch (error) {
      if (!mounted ||
          request != _request ||
          controller.activeTenantId != tenant ||
          !controller.authenticated) {
        return;
      }
      setState(() {
        _loading = false;
        _error = error is ApiException
            ? error.message
            : 'No se pudo consultar el listado. Intenta de nuevo.';
      });
    }
  }

  void _searchChanged(String _) {
    _debounce?.cancel();
    _request++;
    setState(() {
      _result = null;
      _loading = true;
      _error = null;
      _page = 1;
    });
    _debounce = Timer(const Duration(milliseconds: 400), _load);
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Column(
      children: [
        Expanded(
          child: NestedScrollView(
            headerSliverBuilder: (context, innerBoxIsScrolled) => [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
                  child: Column(
                    children: [
                      WorkspaceHeading(
                        title: 'Órdenes',
                        subtitle: widget.controller.user?.laboratory ?? '',
                        icon: Icons.science_outlined,
                        eyebrow: 'GESTIÓN CLÍNICA',
                        action: IconButton(
                          tooltip: 'Actualizar órdenes',
                          onPressed: _loading ? null : () => _load(page: 1),
                          icon: const Icon(Icons.refresh),
                        ),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          key: const Key('open-sample-scanner'),
                          onPressed: widget.controller.authenticated
                              ? () => Navigator.of(context).push<void>(
                                  MaterialPageRoute(
                                    builder: (_) => SampleScannerScreen(
                                      controller: widget.controller,
                                    ),
                                  ),
                                )
                              : null,
                          icon: const Icon(Icons.qr_code_scanner),
                          label: const Text('Escanear muestra'),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        key: const Key('orders-search'),
                        controller: _search,
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(150),
                        ],
                        onChanged: _searchChanged,
                        onSubmitted: (_) => _load(page: 1),
                        decoration: const InputDecoration(
                          labelText: 'Folio o paciente',
                          prefixIcon: Icon(Icons.search),
                        ),
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        key: ValueKey(
                          'orders-status-${_tenant ?? ''}-${_status ?? ''}',
                        ),
                        initialValue: _status ?? '',
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Estado'),
                        items: const [
                          DropdownMenuItem(
                            value: '',
                            child: Text('Todos los estados'),
                          ),
                          DropdownMenuItem(
                            value: 'pendiente',
                            child: Text('Pendiente'),
                          ),
                          DropdownMenuItem(
                            value: 'parcial',
                            child: Text('Parcial'),
                          ),
                          DropdownMenuItem(
                            value: 'completado',
                            child: Text('Completado'),
                          ),
                          DropdownMenuItem(
                            value: 'cancelado',
                            child: Text('Cancelado'),
                          ),
                        ],
                        onChanged: (value) {
                          _status = value == '' ? null : value;
                          _load(page: 1);
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ],
            body: _body(),
          ),
        ),
        if (_result != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Column(
              children: [
                Text(
                  'Página $_page · ${_result!.total} ${_result!.total == 1 ? 'orden' : 'órdenes'}',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    TextButton(
                      onPressed: _page > 1
                          ? () => _load(page: _page - 1)
                          : null,
                      child: const Text('Anterior'),
                    ),
                    TextButton(
                      onPressed: _result!.hasNext
                          ? () => _load(page: _page + 1)
                          : null,
                      child: const Text('Siguiente'),
                    ),
                  ],
                ),
              ],
            ),
          ),
      ],
    ),
  );

  Widget _body() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton(onPressed: _load, child: const Text('Reintentar')),
            ],
          ),
        ),
      );
    }
    if (_result == null) return const SizedBox.shrink();
    return RefreshIndicator(
      onRefresh: () => _load(page: 1),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          if (_result!.items.isEmpty)
            const EmptyState(
              icon: Icons.receipt_long_outlined,
              title: 'Sin órdenes',
              message: 'No se encontraron órdenes con estos filtros.',
            ),
          for (final order in _result!.items)
            WorkspaceRecord(
              key: ValueKey('order-${order.id}'),
              icon: Icons.receipt_long_outlined,
              title: Text(
                order.patientName,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle:
                  '${order.folio}\n${order.createdAt.toLocal().toString().substring(0, 16)}',
              badge: StatusChip(status: order.status),
              onTap: () {
                if (widget.onOpenOrder != null) {
                  widget.onOpenOrder!(order.id);
                } else {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => OrderDetailScreen(
                        controller: widget.controller,
                        orderId: order.id,
                      ),
                    ),
                  );
                }
              },
            ),
        ],
      ),
    );
  }
}
