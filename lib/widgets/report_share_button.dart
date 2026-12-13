import 'package:flutter/material.dart';

import '../models/report_catalog.dart';
import '../services/api_client.dart';
import '../services/app_controller.dart';
import '../services/report_sharing.dart';

class ReportShareButton extends StatefulWidget {
  const ReportShareButton({
    super.key,
    required this.controller,
    required this.orderId,
    required this.orderFolio,
    required this.version,
    this.patientName,
    this.service,
  });
  final AppController controller;
  final String orderId;
  final String orderFolio;
  final String? patientName;
  final ReportVersion version;
  final ReportSharing? service;
  @override
  State<ReportShareButton> createState() => _ReportShareButtonState();
}

class _ReportShareButtonState extends State<ReportShareButton> {
  bool _busy = false;
  bool _requesting = false;

  Future<void> _share() async {
    if (_busy) return;
    final controller = widget.controller;
    final orderId = widget.orderId;
    final folio = widget.orderFolio;
    final patient = widget.patientName;
    final version = widget.version;
    final service = widget.service ?? ReportSharing(controller);
    final account = controller.user?.id;
    final tenant = controller.activeTenantId;
    var invalidated = false;
    bool valid() =>
        !invalidated &&
        controller.authenticated &&
        account == controller.user?.id &&
        tenant == controller.activeTenantId;
    void observe() {
      if (!valid()) invalidated = true;
    }

    controller.addListener(observe);
    setState(() => _busy = true);
    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AnimatedBuilder(
          animation: controller,
          builder: (context, _) => !valid()
              ? AlertDialog(
                  title: const Text('La sesión o el laboratorio cambió'),
                  content: const Text(
                    'Cierra esta ventana y vuelve a consultar el reporte.',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(dialogContext, false),
                      child: const Text('Cerrar'),
                    ),
                  ],
                )
              : AlertDialog(
                  title: const Text('Compartir reporte'),
                  content: Text(
                    'Orden: $folio\n${patient == null ? '' : 'Paciente: $patient\n'}Versión: ${version.number}\n\nSe abrirá el menú de Android con un enlace protegido que vence en cinco minutos.',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(dialogContext, false),
                      child: const Text('Cancelar'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(dialogContext, true),
                      child: const Text('Abrir menú de compartir'),
                    ),
                  ],
                ),
        ),
      );
      if (!mounted || confirmed != true || !valid()) return;
      setState(() => _requesting = true);
      final result = await service.share(orderId, version);
      if (!mounted || !valid()) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(result.message)));
    } catch (error) {
      if (!mounted || !valid()) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error is ApiException
                ? error.message
                : 'No se pudo compartir el reporte. No se confirmó el envío.',
          ),
        ),
      );
    } finally {
      controller.removeListener(observe);
      if (mounted) {
        setState(() {
          _busy = false;
          _requesting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.version.hasElectronicSignature) return const SizedBox.shrink();

    return IconButton(
      tooltip: 'Compartir reporte',
      onPressed: _busy || !widget.controller.authenticated ? null : _share,
      icon: _requesting
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.share_outlined),
    );
  }
}
