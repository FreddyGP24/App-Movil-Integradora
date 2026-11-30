import 'package:flutter/material.dart';
import '../widgets/workspace.dart';

import '../models/models.dart';
import '../services/app_controller.dart';
import '../widgets/common.dart';
import 'narrative_screen.dart';
import 'order_detail_screen.dart';

class PatientDetailScreen extends StatefulWidget {
  const PatientDetailScreen({
    super.key,
    required this.controller,
    required this.patientId,
  });
  final AppController controller;
  final String patientId;
  @override
  State<PatientDetailScreen> createState() => _PatientDetailScreenState();
}

class _PatientDetailScreenState extends State<PatientDetailScreen> {
  Patient? _patient;
  List<OrderSummary> _orders = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final result = await widget.controller.labApi.patient(widget.patientId);
      if (mounted) {
        setState(() {
          _patient = result.$1;
          _orders = result.$2;
        });
      }
    } catch (error) {
      if (mounted) showApiError(context, error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Expediente del paciente')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _patient == null
          ? const EmptyState(
              icon: Icons.error_outline,
              title: 'No disponible',
              message: 'No se pudo cargar el paciente.',
            )
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const WorkspaceHeading(
                    title: 'Resumen del paciente',
                    subtitle:
                        'Información del paciente y seguimiento de sus estudios.',
                    icon: Icons.folder_shared_outlined,
                    eyebrow: 'EXPEDIENTE CLÍNICO',
                  ),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _patient!.fullName,
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '${_patient!.age} años · ${_patient!.gender} · Nacimiento ${_patient!.birthDate}',
                          ),
                          if (_patient!.email != null) Text(_patient!.email!),
                          if (_patient!.phone != null) Text(_patient!.phone!),
                          const SizedBox(height: 16),
                          if (widget.controller.user?.role == 'QUIMICO')
                            FilledButton.icon(
                              onPressed: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => NarrativeScreen(
                                    controller: widget.controller,
                                    patient: _patient!,
                                  ),
                                ),
                              ),
                              icon: const Icon(Icons.mic_none),
                              label: const Text('Nueva narración microscópica'),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  const SectionHeading(
                    'Órdenes y reportes',
                    subtitle:
                        'Consulta el seguimiento y los documentos de cada orden.',
                  ),
                  const SizedBox(height: 8),
                  if (_orders.isEmpty)
                    const Card(
                      child: Padding(
                        padding: EdgeInsets.all(20),
                        child: Text('Este paciente todavía no tiene órdenes.'),
                      ),
                    ),
                  for (final order in _orders)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    order.folio.isEmpty ? 'Orden' : order.folio,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                StatusChip(status: order.status),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              order.createdAt,
                              style: const TextStyle(color: Color(0xFF64748B)),
                            ),
                            TextButton.icon(
                              onPressed: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => OrderDetailScreen(
                                    controller: widget.controller,
                                    orderId: order.id,
                                  ),
                                ),
                              ),
                              icon: const Icon(Icons.receipt_long_outlined),
                              label: const Text('Ver detalle de la orden'),
                            ),
                            if (order.reportAvailable)
                              const Padding(
                                padding: EdgeInsets.only(top: 12),
                                child: Text(
                                  'Abre el detalle para consultar el reporte disponible.',
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}
