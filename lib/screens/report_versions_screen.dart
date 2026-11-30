import 'package:flutter/material.dart';
import '../widgets/workspace.dart';

import '../models/report_catalog.dart';
import '../services/app_controller.dart';
import '../widgets/laboratory_query.dart';
import 'report_pdf_screen.dart';

class ReportVersionsScreen extends StatelessWidget {
  const ReportVersionsScreen({
    super.key,
    required this.controller,
    required this.orderId,
    required this.orderFolio,
    this.patientName,
  });

  final AppController controller;
  final String orderId;
  final String orderFolio;
  final String? patientName;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Versiones del reporte')),
    body: LaboratoryQuery<ReportCatalog>(
      controller: controller,
      queryId: orderId,
      load: (tenant) =>
          controller.labApi.reportCatalog(orderId, laboratoryId: tenant),
      builder: (context, catalog, reload) => RefreshIndicator(
        onRefresh: reload,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            WorkspaceHeading(
              title: orderFolio,
              subtitle: 'Estado, firma e historial de documentos liberados.',
              icon: Icons.history_outlined,
              eyebrow: 'REPORTES DEL LABORATORIO',
            ),
            const SizedBox(height: 12),
            Card(
              child: ListTile(
                title: const Text('Estado del reporte'),
                subtitle: Text(catalog.status.label),
                leading: const Icon(Icons.description_outlined),
              ),
            ),
            const SizedBox(height: 16),
            const SectionHeading('Historial de versiones'),
            if (catalog.versions.isEmpty)
              const WorkspaceNotice(
                message: 'Todavía no hay versiones PDF liberadas.',
              ),
            for (final version in catalog.versions)
              Card(
                child: ListTile(
                  key: ValueKey('report-version-${version.id}'),
                  title: Text('Versión ${version.number}'),
                  subtitle: Text(
                    'Liberada · ${version.pdfStatus.label} · ${version.createdAt.toLocal()} · '
                    '${version.signatureStatus == 'firmado' ? 'Firmada' : 'Firma autógrafa pendiente'}',
                  ),
                  trailing: Icon(
                    version.canOpen
                        ? Icons.picture_as_pdf_outlined
                        : Icons.hourglass_empty,
                  ),
                  onTap: !version.canOpen
                      ? null
                      : () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => ReportPdfScreen(
                              controller: controller,
                              orderId: orderId,
                              version: version,
                              orderFolio: orderFolio,
                              patientName: patientName,
                              canShare: catalog.canShare,
                            ),
                          ),
                        ),
                ),
              ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: reload,
              icon: const Icon(Icons.refresh),
              label: const Text('Actualizar versiones'),
            ),
          ],
        ),
      ),
    ),
  );
}
