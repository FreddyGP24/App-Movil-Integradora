import 'package:share_plus/share_plus.dart';

import '../models/report_catalog.dart';
import '../models/report_sharing.dart';
import 'api_client.dart';
import 'app_controller.dart';

abstract interface class ReportShareSheet {
  Future<ReportShareAction> open(Uri link);
}

class SystemReportShareSheet implements ReportShareSheet {
  const SystemReportShareSheet();
  @override
  Future<ReportShareAction> open(Uri link) async {
    final result = await SharePlus.instance.share(
      ShareParams(
        subject: 'Reporte de laboratorio',
        text: 'Acceso protegido a tu reporte de laboratorio:\n$link',
      ),
    );
    return switch (result.status) {
      ShareResultStatus.dismissed => ReportShareAction.cancelled,
      ShareResultStatus.success => ReportShareAction.unconfirmed,
      ShareResultStatus.unavailable => ReportShareAction.unavailable,
    };
  }
}

class ReportShareResult {
  const ReportShareResult(this.action, {required this.auditRecorded});
  final ReportShareAction action;
  final bool auditRecorded;
  String get message {
    if (!auditRecorded) {
      return 'No se pudo registrar el resultado del menú. La entrega no está confirmada.';
    }
    return switch (action) {
      ReportShareAction.cancelled =>
        'Compartición cancelada. No se confirmó el envío.',
      ReportShareAction.unconfirmed =>
        'Se abrió el canal seleccionado. La entrega no está confirmada.',
      ReportShareAction.unavailable =>
        'No se pudo abrir el menú de compartir. No se confirmó el envío.',
      ReportShareAction.menuOpened =>
        'Menú de compartir abierto. La entrega no está confirmada.',
    };
  }
}

class ReportSharing {
  const ReportSharing(
    this.controller, {
    this.sheet = const SystemReportShareSheet(),
  });
  final AppController controller;
  final ReportShareSheet sheet;

  Future<ReportShareResult> share(String orderId, ReportVersion version) async {
    final account = controller.user?.id;
    final tenant = controller.activeTenantId;
    var invalidated = false;
    bool valid() =>
        !invalidated &&
        account != null &&
        tenant != null &&
        controller.authenticated &&
        controller.user?.id == account &&
        controller.activeTenantId == tenant;
    void observe() {
      if (!valid()) invalidated = true;
    }

    void guard() {
      if (!valid()) {
        throw ApiException(
          'La sesión o el laboratorio cambió. Vuelve a consultar.',
          statusCode: 409,
          code: 'CONTEXTO_CAMBIADO',
        );
      }
    }

    controller.addListener(observe);
    try {
      guard();
      final grant = await controller.labApi.prepareReportShare(
        orderId,
        version,
        laboratoryId: tenant!,
      );
      guard();
      await controller.labApi.recordReportShare(
        grant,
        ReportShareAction.menuOpened,
      );
      guard();
      if (!grant.expiresAt.isAfter(DateTime.now())) {
        throw ApiException(
          'El acceso al PDF venció. Solicita nuevo acceso.',
          statusCode: 410,
          code: 'ACCESO_VENCIDO',
        );
      }
      ReportShareAction action;
      try {
        action = await sheet.open(grant.uri);
        if (action == ReportShareAction.menuOpened) {
          action = ReportShareAction.unavailable;
        }
      } catch (_) {
        action = ReportShareAction.unavailable;
      }
      guard();
      // Android can return the sheet result while resume validation has the API
      // suspended. Finish that validation before creating the audit request.
      await controller.revalidateSessionOnResume();
      guard();
      try {
        await controller.labApi.recordReportShare(grant, action);
        guard();
        return ReportShareResult(action, auditRecorded: true);
      } on ApiException {
        guard();
        return ReportShareResult(action, auditRecorded: false);
      }
    } finally {
      controller.removeListener(observe);
    }
  }
}
