import 'package:flutter/material.dart';
import '../widgets/workspace.dart';
import '../models/order_consultation.dart';
import '../services/app_controller.dart';
import '../services/order_actions.dart';
import '../widgets/common.dart';
import '../widgets/laboratory_query.dart';
import '../widgets/order_action_button.dart';
import 'capture_results_screen.dart';
import 'sample_detail_screen.dart';
import 'report_versions_screen.dart';

class OrderDetailScreen extends StatelessWidget {
  const OrderDetailScreen({
    super.key,
    required this.controller,
    required this.orderId,
    this.onScan,
    this.onCapture,
    this.actionService,
  });
  final AppController controller;
  final String orderId;
  final ValueChanged<OrderWorkTarget>? onScan;
  final ValueChanged<OrderWorkTarget>? onCapture;
  final OrderActionService? actionService;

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
            WorkspaceHeading(
              title: order.summary.folio,
              titleKey: const Key('order-folio'),
              subtitle: order.summary.createdAt.toLocal().toString().substring(
                0,
                16,
              ),
              icon: Icons.receipt_long_outlined,
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: StatusChip(status: order.summary.status),
            ),
            const SectionHeading(
              'Paciente',
              subtitle: 'Verifica la identidad antes de continuar.',
            ),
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
            const SectionHeading(
              'Estudios',
              subtitle: 'Pruebas solicitadas para esta orden.',
            ),
            if (order.studies.isEmpty)
              const Padding(
                padding: EdgeInsets.all(12),
                child: Text('La orden no tiene estudios registrados.'),
              ),
            for (final study in order.studies)
              Card(
                child: ListTile(
                  key: ValueKey('study-${study.detailId}'),
                  leading: const WorkspaceIcon(icon: Icons.science_outlined),
                  title: Text(study.name),
                  subtitle: study.code == null ? null : Text(study.code!),
                ),
              ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Recipientes',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  key: const Key('refresh-samples'),
                  tooltip: 'Actualizar recipientes',
                  onPressed: reload,
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
            if (order.samples.isEmpty)
              const Padding(
                padding: EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Aún no hay recipientes registrados.'),
                    SizedBox(height: 8),
                    Text(
                      'Los requisitos del catálogo se registran para cada orden desde «Preparar recipientes» en la web. Después actualiza esta sección.',
                    ),
                  ],
                ),
              ),
            for (final sample in order.samples)
              Card(
                child: ListTile(
                  key: ValueKey('sample-${sample.id}'),
                  leading: const WorkspaceIcon(
                    icon: Icons.inventory_2_outlined,
                  ),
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
                          actionService: actionService,
                        ),
                      ),
                    );
                    if (context.mounted) await reload();
                  },
                ),
              ),
            if (OrderActionService.available(
                  controller,
                  order,
                  OrderAction.capture,
                  hasNativeHandler: true,
                ) ||
                OrderActionService.available(
                  controller,
                  order,
                  OrderAction.report,
                )) ...[
              const SizedBox(height: 16),
              const SectionHeading(
                'Acciones',
                subtitle:
                    'Herramientas disponibles según el estado de la orden.',
              ),
            ],
            if (OrderActionService.available(
              controller,
              order,
              OrderAction.capture,
              hasNativeHandler: true,
            ))
              OrderActionButton(
                key: const Key('order-capture'),
                controller: controller,
                order: order,
                action: OrderAction.capture,
                label: 'Capturar resultados',
                icon: Icons.edit_note,
                service: actionService,
                onTarget:
                    onCapture ??
                    (target) async {
                      if (!context.mounted) return;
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
              ),
            if (OrderActionService.available(
              controller,
              order,
              OrderAction.report,
            )) ...[
              const Text('Abrir reporte te lleva a la web del laboratorio.'),
              OrderActionButton(
                key: const Key('order-report'),
                controller: controller,
                order: order,
                action: OrderAction.report,
                label: 'Abrir reporte',
                icon: Icons.picture_as_pdf_outlined,
                service: actionService,
              ),
            ],
            if (!controller.ownerAdministration &&
                controller.authenticated &&
                controller.activeTenantId == order.summary.laboratoryId &&
                (!order.actions.provided || order.actions.consult))
              OutlinedButton.icon(
                key: const Key('order-report-versions'),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => ReportVersionsScreen(
                      controller: controller,
                      orderId: order.summary.id,
                      orderFolio: order.summary.folio,
                      patientName: order.summary.patientName,
                    ),
                  ),
                ),
                icon: const Icon(Icons.history),
                label: const Text('Ver estado y versiones del reporte'),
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
