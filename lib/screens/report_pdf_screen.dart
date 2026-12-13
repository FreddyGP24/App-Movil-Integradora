import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';

import '../models/report_catalog.dart';
import '../services/api_client.dart';
import '../services/app_controller.dart';
import '../services/report_pdf_document.dart';
import '../widgets/report_share_button.dart';
import '../widgets/workspace.dart';

class ReportPdfScreen extends StatefulWidget {
  const ReportPdfScreen({
    super.key,
    required this.controller,
    required this.orderId,
    required this.version,
    this.orderFolio,
    this.patientName,
    this.canShare = false,
  });

  final AppController controller;
  final String orderId;
  final ReportVersion version;
  final String? orderFolio;
  final String? patientName;
  final bool canShare;

  @override
  State<ReportPdfScreen> createState() => _ReportPdfScreenState();
}

class _ReportPdfScreenState extends State<ReportPdfScreen> {
  String? _tenant;
  String? _account;
  ReportPdfDocument? _document;
  String? _error;
  int _request = 0;
  bool _loading = true;
  bool _invalidated = false;

  bool get _valid =>
      !_invalidated &&
      _tenant != null &&
      _account != null &&
      widget.controller.authenticated &&
      widget.controller.activeTenantId == _tenant &&
      widget.controller.user?.id == _account;

  @override
  void initState() {
    super.initState();
    _tenant = widget.controller.activeTenantId;
    _account = widget.controller.user?.id;
    widget.controller.addListener(_contextChanged);
    Future.microtask(_load);
  }

  @override
  void dispose() {
    _request++;
    _document = null;
    widget.controller.removeListener(_contextChanged);
    super.dispose();
  }

  void _contextChanged() {
    if (_valid) return;
    _invalidate();
  }

  @override
  void didUpdateWidget(covariant ReportPdfScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_contextChanged);
      widget.controller.addListener(_contextChanged);
    }
    if (oldWidget.controller != widget.controller ||
        oldWidget.orderId != widget.orderId ||
        oldWidget.version.id != widget.version.id ||
        oldWidget.version.number != widget.version.number ||
        oldWidget.version.sha256 != widget.version.sha256) {
      _invalidate();
    }
  }

  void _invalidate() {
    _request++;
    setState(() {
      _invalidated = true;
      _document = null;
      _loading = false;
      _error = null;
    });
  }

  Future<void> _load() async {
    final request = ++_request;
    if (!_valid) return;
    setState(() {
      _document = null;
      _error = null;
      _loading = true;
    });
    try {
      final bytes = await widget.controller.labApi.authorizedReportPdf(
        widget.orderId,
        widget.version,
        laboratoryId: _tenant!,
      );
      if (!mounted || request != _request || !_valid) return;
      setState(() {
        // Keep the reference stable while pdfrx initializes asynchronously.
        // Give each authorized load a fresh key so retries release the old document.
        _document = ReportPdfDocument(
          bytes,
          version: widget.version,
          accessScope: Object(),
        );
        _loading = false;
      });
    } catch (error) {
      if (!mounted || request != _request || !_valid) return;
      setState(() {
        _loading = false;
        _error = error is ApiException
            ? error.message
            : 'No se pudo abrir el PDF. Intenta de nuevo.';
      });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text('Reporte · versión ${widget.version.number}'),
      actions: [
        if (_valid &&
            !_loading &&
            _error == null &&
            _document != null &&
            widget.version.hasElectronicSignature &&
            widget.canShare)
          ReportShareButton(
            controller: widget.controller,
            orderId: widget.orderId,
            orderFolio: widget.orderFolio ?? widget.orderId,
            patientName: widget.patientName,
            version: widget.version,
          ),
      ],
    ),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: WorkspaceNotice(
            message:
                '${widget.orderFolio ?? 'Reporte'} · Versión ${widget.version.number}',
            icon: Icons.picture_as_pdf_outlined,
          ),
        ),
        Expanded(
          child: !_valid
              ? const Center(
                  child: Text(
                    'El laboratorio o la sesión cambió. Vuelve al listado para consultar.',
                    textAlign: TextAlign.center,
                  ),
                )
              : _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
              ? Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        WorkspaceNotice(message: _error!),
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: _load,
                          child: const Text('Solicitar nuevo acceso'),
                        ),
                      ],
                    ),
                  ),
                )
              : PdfViewer(
                  _document!,
                  key: ObjectKey(_document),
                  params: PdfViewerParams(
                    backgroundColor: Theme.of(context).scaffoldBackgroundColor,
                    loadingBannerBuilder: (_, _, _) => const Center(
                      child: CircularProgressIndicator(
                        semanticsLabel: 'Abriendo PDF',
                      ),
                    ),
                    errorBannerBuilder: (_, _, _, _) => Center(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const WorkspaceNotice(
                              message: 'No se pudo mostrar el PDF.',
                            ),
                            const SizedBox(height: 12),
                            FilledButton(
                              onPressed: _load,
                              child: const Text('Reintentar'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
        ),
      ],
    ),
  );
}
