import 'package:flutter/material.dart';
import '../widgets/workspace.dart';
import '../models/order_consultation.dart';
import '../services/app_controller.dart';
import '../services/order_actions.dart';
import '../widgets/common.dart';
import '../widgets/laboratory_query.dart';
import '../widgets/order_action_button.dart';
import 'sample_scanner_screen.dart';
import 'capture_results_screen.dart';

class SampleDetailScreen extends StatelessWidget {
  const SampleDetailScreen({
    super.key,
    required this.controller,
    required this.orderId,
    required this.sampleId,
    this.onScan,
    this.onCapture,
    this.actionService,
  });
  final AppController controller;
  final String orderId;
  final String sampleId;
  final ValueChanged<OrderWorkTarget>? onScan;
  final ValueChanged<OrderWorkTarget>? onCapture;
  final OrderActionService? actionService;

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
        return RefreshIndicator(
          onRefresh: reload,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            children: [
              WorkspaceHeading(
                title: sample.code,
                titleKey: const Key('sample-code'),
                subtitle: 'Identificación, trazabilidad y estudios asociados.',
                icon: Icons.inventory_2_outlined,
                eyebrow: 'FICHA DE LA MUESTRA',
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
              if (data.order.samples.any(
                (value) => value.status == 'rechazada',
              ))
                const Text(
                  'La orden contiene una muestra rechazada. La captura está bloqueada.',
                ),
              const SectionHeading('Paciente y orden'),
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
              const SectionHeading('Estudios asociados'),
              if (sample.studies.isEmpty)
                const Text('Sin estudios asociados a este recipiente.'),
              for (final study in sample.studies)
                Card(
                  child: ListTile(
                    key: ValueKey('sample-study-${study.detailId}'),
                    title: Text(study.name),
                  ),
                ),
              if (OrderActionService.available(
                controller,
                data.order,
                OrderAction.scan,
                sample: sample,
                hasNativeHandler: true,
              ))
                OrderActionButton(
                  key: const Key('sample-scan'),
                  controller: controller,
                  order: data.order,
                  sample: sample,
                  action: OrderAction.scan,
                  onTarget:
                      onScan ??
                      (target) async {
                        await Navigator.of(context).push<void>(
                          MaterialPageRoute(
                            builder: (_) => SampleScannerScreen(
                              controller: controller,
                              expectedTarget: target,
                            ),
                          ),
                        );
                        if (context.mounted) await reload();
                      },
                  icon: Icons.qr_code_scanner,
                  label: 'Escanear etiqueta',
                  service: actionService,
                ),
              if (OrderActionService.available(
                controller,
                data.order,
                OrderAction.capture,
                sample: sample,
                hasNativeHandler: true,
              ))
                OrderActionButton(
                  key: const Key('sample-capture'),
                  controller: controller,
                  order: data.order,
                  sample: sample,
                  action: OrderAction.capture,
                  onTarget:
                      onCapture ??
                      (target) async {
                        await Navigator.of(context).push<void>(
                          MaterialPageRoute(
                            builder: (_) => CaptureResultsScreen(
                              controller: controller,
                              target: target,
                            ),
                          ),
                        );
                        if (context.mounted) await reload();
                      },
                  icon: Icons.edit_note,
                  label: 'Capturar resultados',
                  service: actionService,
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
