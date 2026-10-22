import 'package:flutter/material.dart';
import '../models/order_consultation.dart';
import '../services/api_client.dart';
import '../services/app_controller.dart';
import '../widgets/common.dart';
import '../widgets/laboratory_query.dart';

class SampleDetailScreen extends StatelessWidget {
  const SampleDetailScreen({
    super.key,
    required this.controller,
    required this.orderId,
    required this.sampleId,
    this.onScan,
    this.onCapture,
  });
  final AppController controller;
  final String orderId;
  final String sampleId;
  final ValueChanged<OrderWorkTarget>? onScan;
  final ValueChanged<OrderWorkTarget>? onCapture;

  void _dispatch(
    BuildContext context,
    SampleConsultation data,
    ValueChanged<OrderWorkTarget> action, {
    bool clinical = false,
  }) {
    if (!controller.authenticated ||
        controller.activeTenantId != data.order.summary.laboratoryId ||
        (clinical &&
            (!{'DUENO', 'QUIMICO'}.contains(controller.user?.role) ||
                !data.sample.current ||
                !{
                  'pendiente',
                  'parcial',
                }.contains(data.order.summary.status)))) {
      showApiError(
        context,
        ApiException(
          'La sesión o los permisos cambiaron. Vuelve a consultar la orden.',
        ),
      );
      return;
    }
    action(data.target);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Detalle de la muestra')),
    body: LaboratoryQuery<SampleConsultation>(
      controller: controller,
      queryId: '$orderId:$sampleId',
      load: (tenant) => controller.labApi.sampleConsultation(
        orderId,
        sampleId,
        laboratoryId: tenant,
      ),
      builder: (context, data, reload) {
        final sample = data.sample;
        final canCapture =
            {'DUENO', 'QUIMICO'}.contains(controller.user?.role) &&
            sample.current &&
            {'pendiente', 'parcial'}.contains(data.order.summary.status);
        return RefreshIndicator(
          onRefresh: reload,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                sample.code,
                key: const Key('sample-code'),
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: StatusChip(status: sample.status),
              ),
              if (!sample.current)
                const Text(
                  'Recipiente no vigente',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        data.order.summary.patientName,
                        key: const Key('sample-patient'),
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      Text('Orden ${data.order.summary.folio}'),
                      Text(
                        'Nacimiento: ${data.order.patientBirthDate} · ${data.order.patientGender}',
                      ),
                    ],
                  ),
                ),
              ),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Tipo de muestra: ${sample.type ?? 'Sin registrar'}',
                      ),
                      Text(
                        'Recipiente: ${sample.container ?? 'Sin registrar'}',
                      ),
                      Text('Aditivo: ${sample.additive ?? 'Sin registrar'}'),
                      Text(
                        sample.collectedAt == null
                            ? 'Sin toma registrada'
                            : 'Toma: ${sample.collectedAt!.toLocal().toString().substring(0, 16)}',
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Estudios asociados',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              if (sample.studies.isEmpty)
                const Text('Sin estudios asociados a este recipiente.'),
              for (final study in sample.studies)
                Card(
                  child: ListTile(
                    key: ValueKey('sample-study-${study.detailId}'),
                    title: Text(study.name),
                  ),
                ),
              if (onScan != null)
                OutlinedButton.icon(
                  key: const Key('sample-scan'),
                  onPressed: () => _dispatch(context, data, onScan!),
                  icon: const Icon(Icons.qr_code_scanner),
                  label: const Text('Escanear etiqueta'),
                ),
              if (onCapture != null && canCapture)
                FilledButton.icon(
                  key: const Key('sample-capture'),
                  onPressed: () =>
                      _dispatch(context, data, onCapture!, clinical: true),
                  icon: const Icon(Icons.edit_note),
                  label: const Text('Capturar resultados'),
                ),
              OutlinedButton.icon(
                onPressed: reload,
                icon: const Icon(Icons.refresh),
                label: const Text('Actualizar muestra'),
              ),
            ],
          ),
        );
      },
    ),
  );
}
