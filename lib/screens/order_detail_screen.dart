import 'package:flutter/material.dart';
import '../models/order_consultation.dart';
import '../services/app_controller.dart';
import '../widgets/common.dart';
import '../widgets/laboratory_query.dart';
import 'sample_detail_screen.dart';

class OrderDetailScreen extends StatelessWidget {
  const OrderDetailScreen({
    super.key,
    required this.controller,
    required this.orderId,
    this.onScan,
    this.onCapture,
  });
  final AppController controller;
  final String orderId;
  final ValueChanged<OrderWorkTarget>? onScan;
  final ValueChanged<OrderWorkTarget>? onCapture;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Detalle de la orden')),
    body: LaboratoryQuery<OrderConsultation>(
      controller: controller,
      queryId: orderId,
      load: (tenant) =>
          controller.labApi.orderConsultation(orderId, laboratoryId: tenant),
      builder: (context, order, reload) => RefreshIndicator(
        onRefresh: reload,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    order.summary.folio,
                    key: const Key('order-folio'),
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                ),
                StatusChip(status: order.summary.status),
              ],
            ),
            Text(order.summary.createdAt.toLocal().toString().substring(0, 16)),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      order.summary.patientName,
                      key: const Key('order-patient'),
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    if (order.patientFolio != null)
                      Text('Paciente ${order.patientFolio}'),
                    Text(
                      'Nacimiento: ${order.patientBirthDate} · ${order.patientGender}',
                    ),
                    Text(
                      'Médico referente: ${order.doctor ?? 'Sin registrar'}',
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text('Estudios', style: Theme.of(context).textTheme.titleLarge),
            if (order.studies.isEmpty)
              const Padding(
                padding: EdgeInsets.all(12),
                child: Text('La orden no tiene estudios registrados.'),
              ),
            for (final study in order.studies)
              Card(
                child: ListTile(
                  key: ValueKey('study-${study.detailId}'),
                  title: Text(study.name),
                  subtitle: study.code == null ? null : Text(study.code!),
                ),
              ),
            const SizedBox(height: 16),
            Text('Recipientes', style: Theme.of(context).textTheme.titleLarge),
            if (order.samples.isEmpty)
              const Padding(
                padding: EdgeInsets.all(12),
                child: Text('Aún no hay recipientes registrados.'),
              ),
            for (final sample in order.samples)
              Card(
                child: ListTile(
                  key: ValueKey('sample-${sample.id}'),
                  title: Text(sample.code),
                  subtitle: Text(
                    '${sample.type ?? 'Tipo sin registrar'} · ${sample.container ?? 'Recipiente sin registrar'}',
                  ),
                  trailing: StatusChip(status: sample.status),
                  onTap: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => SampleDetailScreen(
                          controller: controller,
                          orderId: orderId,
                          sampleId: sample.id,
                          onScan: onScan,
                          onCapture: onCapture,
                        ),
                      ),
                    );
                    if (context.mounted) await reload();
                  },
                ),
              ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: reload,
              icon: const Icon(Icons.refresh),
              label: const Text('Actualizar orden'),
            ),
          ],
        ),
      ),
    ),
  );
}
