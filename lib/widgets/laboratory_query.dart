import 'package:flutter/material.dart';
import '../services/api_client.dart';
import '../services/app_controller.dart';

/// A clinical query stays bound to the laboratory in which its route was opened.
class LaboratoryQuery<T extends Object> extends StatefulWidget {
  const LaboratoryQuery({
    super.key,
    required this.controller,
    required this.queryId,
    required this.load,
    required this.builder,
  });
  final AppController controller;
  final String queryId;
  final Future<T> Function(String tenantId) load;
  final Widget Function(
    BuildContext context,
    T data,
    Future<void> Function() reload,
  )
  builder;
  @override
  State<LaboratoryQuery<T>> createState() => _LaboratoryQueryState<T>();
}

class _LaboratoryQueryState<T extends Object>
    extends State<LaboratoryQuery<T>> {
  String? _tenant;
  String? _account;
  T? _data;
  String? _error;
  bool _loading = true;
  bool _suspended = false;
  int _request = 0;
  bool get _valid =>
      widget.controller.authenticated &&
      !widget.controller.checkingSession &&
      _tenant != null &&
      _account != null &&
      widget.controller.user?.id == _account &&
      widget.controller.activeTenantId == _tenant;

  @override
  void initState() {
    super.initState();
    _tenant = widget.controller.activeTenantId;
    _account = widget.controller.user?.id;
    widget.controller.addListener(_contextChanged);
    _load();
  }

  @override
  void didUpdateWidget(covariant LaboratoryQuery<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller ||
        oldWidget.queryId != widget.queryId) {
      oldWidget.controller.removeListener(_contextChanged);
      widget.controller.addListener(_contextChanged);
      _tenant = widget.controller.activeTenantId;
      _account = widget.controller.user?.id;
      _suspended = false;
      _load();
    }
  }

  @override
  void dispose() {
    _request++;
    widget.controller.removeListener(_contextChanged);
    super.dispose();
  }

  void _contextChanged() {
    if (_valid) {
      if (_suspended) {
        _suspended = false;
        _load();
      }
      return;
    }
    _request++;
    _suspended = true;
    setState(() {
      _data = null;
      _loading = false;
      _error = null;
    });
  }

  Future<void> _load() async {
    final request = ++_request;
    if (!_valid) {
      setState(() {
        _data = null;
        _loading = false;
      });
      return;
    }
    setState(() {
      _data = null;
      _loading = true;
      _error = null;
    });
    try {
      final data = await widget.load(_tenant!);
      if (!mounted || request != _request || !_valid) return;
      setState(() {
        _data = data;
        _loading = false;
      });
    } catch (error) {
      if (!mounted || request != _request || !_valid) return;
      setState(() {
        _loading = false;
        _error = error is ApiException
            ? error.message
            : 'No se pudo consultar la información. Intenta de nuevo.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_valid) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'El laboratorio o la sesión cambió. Vuelve al listado para consultar.',
          ),
        ),
      );
    }
    if (_loading) {
      return Center(
        child: Semantics(
          label: 'Cargando información',
          child: const CircularProgressIndicator(),
        ),
      );
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.info_outline),
              const SizedBox(height: 12),
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton(onPressed: _load, child: const Text('Reintentar')),
            ],
          ),
        ),
      );
    }
    return widget.builder(context, _data as T, _load);
  }
}
