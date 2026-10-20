import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/app_controller.dart';
import '../widgets/common.dart';
import 'capture_results_screen.dart';

class OrdersScreen extends StatefulWidget {
  const OrdersScreen({super.key, required this.controller});
  final AppController controller;
  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  List<OrderSummary> _orders = [];
  bool _loading = true;
  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final data = await widget.controller.labApi.orders();
      if (mounted) setState(() => _orders = data);
    } catch (error) { if (mounted) showApiError(context, error); }
    finally { if (mounted) setState(() => _loading = false); }
  }

  @override
  Widget build(BuildContext context) => SafeArea(child: Column(children: [
    Padding(padding: const EdgeInsets.fromLTRB(20, 20, 20, 12), child: Row(children: [
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Análisis móviles', style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w900)),
        const Text('Solo se muestran estudios habilitados por el laboratorio.', style: TextStyle(color: Color(0xFF64748B))),
      ])),
      IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
    ])),
    Expanded(child: _loading ? const Center(child: CircularProgressIndicator()) : _orders.isEmpty
        ? const EmptyState(icon: Icons.science_outlined, title: 'Sin análisis habilitados', message: 'Activa “disponible_movil” en los estudios que deseas capturar desde la app.')
        : RefreshIndicator(onRefresh: _load, child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            itemCount: _orders.length,
            itemBuilder: (context, index) {
              final order = _orders[index];
              return Card(child: ListTile(
                leading: const CircleAvatar(child: Icon(Icons.biotech_outlined)),
                title: Text(order.patientName, style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text('Orden ${order.id.substring(0, 8).toUpperCase()}\n${order.createdAt}'),
                isThreeLine: true,
                trailing: StatusChip(status: order.status),
                onTap: () async {
                  await Navigator.push(context, MaterialPageRoute(builder: (_) => CaptureResultsScreen(controller: widget.controller, orderId: order.id)));
                  _load();
                },
              ));
            },
          ))),
  ]));
}
