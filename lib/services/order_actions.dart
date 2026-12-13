import 'dart:async';
import 'package:url_launcher/url_launcher.dart';

import '../core/app_config.dart';
import '../models/order_consultation.dart';
import 'api_client.dart';
import 'app_controller.dart';

enum OrderAction { scan, capture, report }

/// Rechecks the order and current session before invoking any clinical entry.
class OrderActionService {
  OrderActionService({String? apiBaseUrl, Future<bool> Function(Uri)? launch})
    : _apiBaseUrl = apiBaseUrl ?? AppConfig.apiBaseUrl,
      _launch = launch ?? _launchExternal;

  final String _apiBaseUrl;
  final Future<bool> Function(Uri) _launch;

  static Future<bool> _launchExternal(Uri uri) =>
      launchUrl(uri, mode: LaunchMode.externalApplication);

  static ApiException _denied() => ApiException(
    'La sesión o los permisos cambiaron. Actualiza la orden e intenta de nuevo.',
    statusCode: 403,
    code: 'SIN_PERMISO',
  );

  static bool available(
    AppController controller,
    OrderConsultation order,
    OrderAction action, {
    SampleInfo? sample,
    bool hasNativeHandler = false,
  }) {
    if (!controller.authenticated ||
        controller.checkingSession ||
        controller.activeTenantId != order.summary.laboratoryId) {
      return false;
    }
    // The native draft endpoint authorizes its own GET/PUT, including servers
    // which expose HU-17 without HU-15's optional action metadata.
    if (action == OrderAction.capture && hasNativeHandler) {
      return controller.user?.role == 'QUIMICO' &&
          (sample?.current ?? order.samples.any((value) => value.current)) &&
          {'pendiente', 'parcial'}.contains(order.summary.status) &&
          !order.samples.any(
            (value) => value.status == 'rechazada' && value.studies.isNotEmpty,
          ) &&
          (!order.actions.provided ||
              (order.actions.consult && order.actions.capture));
    }
    if (!order.actions.consult) return false;
    if (action == OrderAction.scan) {
      return controller.user?.role == 'QUIMICO' &&
          hasNativeHandler &&
          sample != null &&
          sample.current;
    }
    if (action == OrderAction.report) return order.actions.reports;
    return controller.user?.role == 'QUIMICO' &&
        order.actions.capture &&
        !order.samples.any((value) => value.status == 'rechazada') &&
        {'pendiente', 'parcial'}.contains(order.summary.status) &&
        (sample == null ||
            (sample.current &&
                !{'rechazada', 'cancelada'}.contains(sample.status)));
  }

  Uri webUri(String orderId, OrderAction action) {
    if (action == OrderAction.scan || orderId.isEmpty) throw _denied();
    AppConfig.validateUrl(_apiBaseUrl);
    final api = Uri.parse(AppConfig.normalize(_apiBaseUrl));
    return api.replace(
      pathSegments: [
        'orders',
        orderId,
        action == OrderAction.capture ? 'capture' : 'report',
      ],
      query: null,
      fragment: null,
    );
  }

  Future<void> execute({
    required AppController controller,
    required OrderConsultation shownOrder,
    required OrderAction action,
    String? sampleId,
    FutureOr<void> Function(OrderWorkTarget)? onTarget,
  }) async {
    final accountId = controller.user?.id;
    final navigationVersion = controller.navigationVersion;
    final labId = shownOrder.summary.laboratoryId;
    final shownSample = sampleId == null
        ? null
        : shownOrder.samples
              .where((sample) => sample.id == sampleId)
              .firstOrNull;
    if (accountId == null ||
        !controller.authenticated ||
        controller.activeTenantId != labId ||
        (sampleId != null && shownSample == null) ||
        (onTarget != null && sampleId == null) ||
        (onTarget != null && action == OrderAction.report) ||
        !available(
          controller,
          shownOrder,
          action,
          sample: shownSample,
          hasNativeHandler: onTarget != null,
        )) {
      throw _denied();
    }

    final SampleConsultation? freshSample;
    final OrderConsultation freshOrder;
    if (sampleId == null) {
      freshSample = null;
      freshOrder = await controller.labApi.orderConsultation(
        shownOrder.summary.id,
        laboratoryId: labId,
      );
    } else {
      freshSample = await controller.labApi.sampleConsultation(
        shownOrder.summary.id,
        sampleId,
        laboratoryId: labId,
      );
      freshOrder = freshSample.order;
    }
    if (controller.user?.id != accountId ||
        controller.navigationVersion != navigationVersion ||
        controller.activeTenantId != labId ||
        !controller.authenticated ||
        freshOrder.summary.id != shownOrder.summary.id ||
        freshOrder.summary.patientId != shownOrder.summary.patientId ||
        !available(
          controller,
          freshOrder,
          action,
          sample: freshSample?.sample,
          hasNativeHandler: onTarget != null,
        )) {
      throw _denied();
    }

    if (onTarget != null && freshSample != null) {
      await onTarget(freshSample.target);
      return;
    }
    if (action == OrderAction.scan) throw _denied();
    final uri = webUri(freshOrder.summary.id, action);
    try {
      if (!await _launch(uri)) {
        throw ApiException('No se pudo abrir la página del laboratorio.');
      }
    } on ApiException {
      rethrow;
    } catch (_) {
      throw ApiException('No se pudo abrir la página del laboratorio.');
    }
  }
}
