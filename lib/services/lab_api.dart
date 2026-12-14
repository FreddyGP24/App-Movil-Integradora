import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:share_plus/share_plus.dart';

import '../core/access_profile.dart';
import '../models/agenda.dart';
import '../models/models.dart';
import '../models/order_consultation.dart';
import '../models/report_catalog.dart';
import '../models/report_sharing.dart';
import '../models/sample_resolution.dart';
import '../models/result_draft.dart';
import '../models/result_release.dart';
import 'api_client.dart';

class LabApi {
  const LabApi(this._client);
  final ApiClient _client;
  String get _agendaPath =>
      _client.profile == AccessProfile.owner ? '/dueno/agenda' : '/agenda';
  String get _ordersPath =>
      _client.profile == AccessProfile.owner ? '/dueno/ordenes' : '/ordenes';

  Future<AgendaPage> agenda({
    required String laboratoryId,
    required int page,
    String? from,
    String? to,
  }) async {
    final response = await _client.get(
      _agendaPath,
      query: {'pagina': page, 'desde': ?from, 'hasta': ?to},
    );
    try {
      return AgendaPage.fromResponse(
        response,
        laboratoryId: laboratoryId,
        requestedPage: page,
        from: from,
        to: to,
      );
    } on FormatException {
      throw ApiException('La agenda devuelta no coincide con la consulta.');
    } on TypeError {
      throw ApiException('El servidor devolvió una agenda inválida.');
    }
  }

  Future<AgendaOptions> agendaOptions({required String laboratoryId}) async {
    final response = await _client.get(
      '$_agendaPath/opciones',
      query: {'tenant_id': laboratoryId},
    );
    try {
      return AgendaOptions.fromResponse(response, laboratoryId: laboratoryId);
    } on FormatException {
      throw ApiException(
        'Las opciones de Agenda no coinciden con el laboratorio.',
      );
    } on TypeError {
      throw ApiException('El servidor devolvió opciones de Agenda inválidas.');
    }
  }

  Future<DateTime> createAgendaActivity({
    required String laboratoryId,
    required String type,
    required String reference,
    required String responsibleId,
    String? equipmentId,
    required DateTime start,
    required DateTime end,
  }) async {
    String civilTime(DateTime value) =>
        value.toIso8601String().substring(0, 16);

    final response = await _client.post(
      _agendaPath,
      expectedStatus: 201,
      data: {
        'tenant_id': laboratoryId,
        'tipo': type,
        if (type == 'cita')
          'folio_paciente': reference
        else
          'titulo': reference,
        'responsable_id': responsibleId,
        'inicio': civilTime(start),
        'fin': civilTime(end),
        'equipo_id': ?equipmentId,
      },
    );
    final data = response['data'];
    final date = data is Map && data['fecha'] is String
        ? DateTime.tryParse(data['fecha'] as String)
        : null;
    if (data is! Map ||
        data['tenant_id'] != laboratoryId ||
        data['id'] is! String ||
        date == null) {
      throw ApiException('No se pudo confirmar el registro. Revisa la Agenda.');
    }
    return date;
  }

  Future<List<AgendaReminder>> agendaReminders({
    required String laboratoryId,
  }) async {
    final response = await _client.get('$_agendaPath/avisos');
    try {
      final meta = response['meta'] as Map<String, dynamic>;
      if (meta['tenant_id'] != laboratoryId) {
        throw ApiException('Los avisos no corresponden al laboratorio activo.');
      }
      return (response['data'] as List<dynamic>)
          .map((item) => AgendaReminder.fromJson(item as Map<String, dynamic>))
          .toList(growable: false);
    } on TypeError {
      throw ApiException('El servidor devolvió avisos inválidos.');
    }
  }

  Future<List<Patient>> patients({String query = ''}) async {
    return (await _collection(
      '/pacientes',
      query: query.trim().isEmpty ? null : {'q': query.trim()},
    )).map(Patient.fromJson).toList();
  }

  Future<(Patient, List<OrderSummary>)> patient(String id) async {
    final json = await _client.get('/pacientes/$id');
    final patient = Patient.fromJson(
      Map<String, dynamic>.from(json['data'] as Map),
    );
    final orderItems = await _collection(
      '/ordenes',
      query: {'paciente_id': id},
    );
    final orders = orderItems
        .map(
          (item) => OrderSummary.fromJson(
            Map<String, dynamic>.from(item as Map),
            patientId: patient.id,
            patientName: patient.fullName,
          ),
        )
        .toList();
    return (patient, orders);
  }

  Future<List<OrderSummary>> orders() async {
    return (await _collection('/ordenes')).map(OrderSummary.fromJson).toList();
  }

  Future<OrderPage> ordersPage({
    required String laboratoryId,
    int page = 1,
    String search = '',
    String? status,
    bool pendingChemistWork = false,
  }) async {
    if (laboratoryId.isEmpty ||
        page < 1 ||
        search.trim().length > 150 ||
        (status != null && !OrderListEntry.statuses.contains(status))) {
      throw ApiException('Revisa los filtros de órdenes.');
    }
    final response = await _client.get(
      _ordersPath,
      query: {
        'pagina': page,
        'por_pagina': 10,
        if (pendingChemistWork) 'pendientes_quimico': 1,
        if (search.trim().isNotEmpty) 'q': search.trim(),
        'estatus': ?status,
      },
    );
    if (pendingChemistWork &&
        (response['meta'] is! Map ||
            response['meta']['pendientes_quimico'] != true)) {
      throw ApiException(
        'El servidor aún no ofrece la lista de pendientes del químico.',
        code: 'RESPUESTA_INVALIDA',
      );
    }
    try {
      final result = OrderPage.fromJson(
        response,
        laboratoryId: laboratoryId,
        requestedPage: page,
      );
      if (pendingChemistWork &&
          result.items.any(
            (order) => !OrderListEntry.pendingStatuses.contains(order.status),
          )) {
        throw const FormatException('La lista contiene órdenes terminadas.');
      }
      return result;
    } on FormatException {
      throw ApiException(
        'El servidor devolvió un listado de órdenes inválido.',
        code: 'RESPUESTA_INVALIDA',
      );
    }
  }

  Future<OrderConsultation> orderConsultation(
    String id, {
    required String laboratoryId,
  }) async {
    if (id.isEmpty || laboratoryId.isEmpty) {
      throw ApiException('Selecciona una orden del laboratorio.');
    }
    final path = '$_ordersPath/${Uri.encodeComponent(id)}';
    final responses = await Future.wait([
      _client.get(path),
      _client.get('$path/muestras'),
    ]);
    try {
      return OrderConsultation.fromResponses(
        responses[0],
        responses[1],
        laboratoryId: laboratoryId,
        orderId: id,
      );
    } on FormatException {
      throw ApiException(
        'La información de la orden no coincide. Actualiza e intenta de nuevo.',
        code: 'RESPUESTA_INVALIDA',
      );
    }
  }

  Future<ReportCatalog> reportCatalog(
    String orderId, {
    required String laboratoryId,
  }) async {
    if (orderId.isEmpty || laboratoryId.isEmpty) {
      throw ApiException('Selecciona una orden del laboratorio.');
    }
    final response = await _client.get(
      '/ordenes/${Uri.encodeComponent(orderId)}/reportes',
    );
    try {
      return ReportCatalog.fromResponse(
        response,
        orderId: orderId,
        tenantId: laboratoryId,
      );
    } on FormatException {
      throw ApiException(
        'El servidor devolvió versiones de reporte incoherentes.',
        code: 'RESPUESTA_INVALIDA',
      );
    }
  }

  Future<ReportCatalog> _authorizedReportCatalog(
    String orderId,
    ReportVersion shown, {
    required String laboratoryId,
  }) async {
    if (!shown.canOpen) {
      throw ApiException(
        'El PDF todavía no está disponible. Actualiza las versiones.',
        statusCode: 409,
        code: 'PDF_NO_DISPONIBLE',
      );
    }
    final fresh = await reportCatalog(orderId, laboratoryId: laboratoryId);
    final current = fresh.versions.where((version) => version.id == shown.id);
    if (current.length != 1 ||
        !current.single.canOpen ||
        current.single.number != shown.number ||
        current.single.sha256 != shown.sha256 ||
        current.single.pdfPath != shown.pdfPath) {
      throw ApiException(
        'La versión cambió o ya no está disponible. Actualiza el listado.',
        statusCode: 409,
        code: 'VERSION_CAMBIADA',
      );
    }
    return fresh;
  }

  Future<Uint8List> authorizedReportPdf(
    String orderId,
    ReportVersion shown, {
    required String laboratoryId,
  }) async {
    await _authorizedReportCatalog(orderId, shown, laboratoryId: laboratoryId);
    final Uint8List bytes;
    try {
      bytes = await _client.pdfBytes(
        shown.pdfPath!.replaceFirst('/api/v1', ''),
      );
    } on ApiException catch (error) {
      if (error.statusCode == 410) {
        throw ApiException(
          'El acceso al PDF venció. Solicita nuevo acceso.',
          statusCode: 410,
          code: 'ACCESO_VENCIDO',
        );
      }
      rethrow;
    }
    if (sha256.convert(bytes).toString() != shown.sha256) {
      throw ApiException(
        'El PDF no coincide con la versión autorizada.',
        code: 'RESPUESTA_INVALIDA',
      );
    }
    return bytes;
  }

  Future<ReportShareGrant> prepareReportShare(
    String orderId,
    ReportVersion shown, {
    required String laboratoryId,
  }) async {
    final catalog = await _authorizedReportCatalog(
      orderId,
      shown,
      laboratoryId: laboratoryId,
    );
    if (!catalog.canShare) {
      throw ApiException(
        'No tienes permiso para compartir este reporte.',
        statusCode: 403,
        code: 'SIN_PERMISO',
      );
    }
    final current = catalog.versions.singleWhere(
      (version) => version.id == shown.id,
    );
    if (!current.hasElectronicSignature) {
      throw ApiException(
        'El reporte necesita firma electrónica para poder compartirlo.',
        statusCode: 409,
        code: 'FIRMA_ELECTRONICA_REQUERIDA',
      );
    }
    final response = await _client.post(
      '/reportes/${shown.id}/compartir',
      data: {'canal': 'sistema', 'sha256': shown.sha256},
    );
    try {
      return ReportShareGrant.fromResponse(
        response,
        version: shown,
        laboratoryId: laboratoryId,
        apiBaseUrl: _client.baseUrl,
      );
    } on FormatException {
      throw ApiException(
        'El servidor no devolvió un enlace protegido válido.',
        code: 'RESPUESTA_INVALIDA',
      );
    }
  }

  Future<void> recordReportShare(
    ReportShareGrant grant,
    ReportShareAction action,
  ) async {
    final response = await _client.post(
      '/reportes/${grant.versionId}/compartir/${grant.id}',
      data: {'accion': action.value},
    );
    final data = response['data'];
    if (data is! Map ||
        data['intento_id'] != grant.id ||
        data['version_id'] != grant.versionId ||
        data['estado'] != action.value ||
        data['entrega_confirmada'] != false) {
      throw ApiException(
        'No se pudo verificar el registro de la compartición.',
        code: 'RESPUESTA_INVALIDA',
      );
    }
  }

  Future<SampleConsultation> sampleConsultation(
    String orderId,
    String sampleId, {
    required String laboratoryId,
  }) async {
    final order = await orderConsultation(orderId, laboratoryId: laboratoryId);
    final matches = order.samples
        .where((sample) => sample.id == sampleId)
        .toList();
    if (matches.length != 1) {
      throw ApiException(
        'No se encontró la muestra en esta orden.',
        statusCode: 404,
        code: 'NO_ENCONTRADO',
      );
    }
    return SampleConsultation(order: order, sample: matches.single);
  }

  Future<SampleConsultation> resolveSample(
    String code, {
    required String laboratoryId,
  }) async {
    if (!SampleResolution.validCode(code) || laboratoryId.isEmpty) {
      throw ApiException(
        'Escribe el código completo, sin espacios (máximo 50 caracteres).',
        statusCode: 422,
        code: 'CODIGO_INVALIDO',
      );
    }
    final response = await _client.get(
      '/muestras/resolver',
      query: {'codigo': code},
    );
    try {
      final identity = SampleResolution(response, code);
      if (!identity.current ||
          !{
            'preparada',
            'recolectada',
            'recibida',
            'procesada',
          }.contains(identity.status)) {
        throw ApiException(
          'La muestra está rechazada, cancelada o no está vigente. Revisa otra etiqueta.',
          statusCode: 422,
          code: 'MUESTRA_NO_VIGENTE',
        );
      }
      final result = await sampleConsultation(
        identity.orderId,
        identity.sampleId,
        laboratoryId: laboratoryId,
      );
      if (!identity.matches(result)) throw const FormatException();
      return result;
    } on FormatException {
      throw ApiException(
        'La identidad de la etiqueta no coincide con la muestra. Reintenta la consulta.',
        code: 'RESPUESTA_INVALIDA',
      );
    }
  }

  Future<List<Map<String, dynamic>>> _collection(
    String path, {
    Map<String, dynamic>? query,
  }) async {
    final items = <Map<String, dynamic>>[];
    var page = 1;
    while (true) {
      final response = await _client.get(
        path,
        query: {...?query, 'pagina': page, 'por_pagina': 100},
      );
      final batch = (response['data'] as List<dynamic>)
          .map((v) => Map<String, dynamic>.from(v as Map))
          .toList();
      items.addAll(batch);
      final total =
          (response['meta']?['total'] as num?)?.toInt() ?? items.length;
      if (items.length >= total || batch.isEmpty) return items;
      page++;
    }
  }

  Future<CaptureOrder> captureOrder(String id) async {
    final json = await _client.get('/orders/$id/capture');
    return CaptureOrder.fromJson(
      Map<String, dynamic>.from(json['order'] as Map),
    );
  }

  Future<ResultDraft> resultsDraft(OrderWorkTarget target) async {
    final response = await _client.get(
      '/ordenes/${Uri.encodeComponent(target.orderId)}/borrador',
    );
    return _draftResponse(response, target);
  }

  Future<ResultDraft> saveResultsDraft(DraftSaveAttempt attempt) async {
    if (!attempt.draft.canEdit ||
        attempt.draft.token == null ||
        attempt.values.isEmpty ||
        !RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
        ).hasMatch(attempt.requestId)) {
      throw ApiException(
        'Revisa el borrador y confirma la identidad antes de guardar.',
      );
    }
    final allowed = {
      for (final field in attempt.draft.fields) field.key: field,
    };
    final keys = <String>{};
    if (attempt.values.any(
      (row) =>
          !identical(allowed[row.field.key], row.field) ||
          !keys.add(row.field.key),
    )) {
      throw ApiException('Los parámetros no corresponden a la muestra.');
    }
    final response = await _client.put(
      '/ordenes/${Uri.encodeComponent(attempt.draft.target.orderId)}/borrador',
      data: attempt.toJson(),
      idempotencyKey: attempt.requestId,
    );
    final result = _draftResponse(response, attempt.draft.target);
    if (result.revision != attempt.draft.revision + 1 ||
        result.savedAt == null ||
        attempt.values.any(
          (row) =>
              row.field.normalize(result.values[row.field.key]) !=
              row.field.normalize(row.value),
        )) {
      throw ApiException(
        'No se pudo confirmar el contenido guardado. Reintenta el mismo envío.',
        code: 'RESPUESTA_INVALIDA',
      );
    }
    return result;
  }

  ResultDraft _draftResponse(
    Map<String, dynamic> response,
    OrderWorkTarget target,
  ) {
    try {
      return ResultDraft.fromResponse(response, target);
    } on FormatException {
      throw ApiException(
        'La identidad o los parámetros del borrador no coinciden con la muestra.',
        code: 'RESPUESTA_INVALIDA',
      );
    }
  }

  Future<NarrativeDraft> interpretNarrative({
    required String patientId,
    required String transcript,
    String? orderId,
    String? detailId,
  }) async {
    final json = await _client.post(
      '/narratives/interpret',
      data: {
        'patient_id': patientId,
        'order_id': orderId,
        'detail_id': detailId,
        'transcript': transcript,
      },
    );
    final draft = Map<String, dynamic>.from(json['draft'] as Map);
    return NarrativeDraft(
      patientId: draft['patient_id'] as String,
      orderId: draft['order_id'] as String?,
      detailId: draft['detail_id'] as String?,
      transcript: draft['transcript'] as String,
      interpretation: Map<String, dynamic>.from(draft['interpretation'] as Map),
      reviewToken: json['review_token'] as String,
    );
  }

  Future<void> saveNarrative(NarrativeDraft draft) async {
    await _client.post(
      '/narratives/validate',
      data: {
        'patient_id': draft.patientId,
        'order_id': draft.orderId,
        'detail_id': draft.detailId,
        'transcript': draft.transcript,
        'interpretation': draft.interpretation,
        'review_token': draft.reviewToken,
        'chemist_confirmed': true,
      },
    );
  }

  Future<ResultReleaseReview> reviewSavedResults({
    required String orderId,
    required String laboratoryId,
    required String patientId,
  }) async {
    try {
      final response = await _client.get(
        '/ordenes/${Uri.encodeComponent(orderId)}/liberacion',
      );
      return ResultReleaseReview.fromResponse(
        response,
        orderId: orderId,
        laboratoryId: laboratoryId,
        patientId: patientId,
      );
    } on FormatException {
      throw ApiException(
        'La revisión no corresponde al paciente o a la orden.',
      );
    } on TypeError {
      throw ApiException('El servidor no devolvió una revisión válida.');
    }
  }

  Future<int> releaseResults(
    ResultReleaseReview review, {
    required ReleaseSignature signature,
    required bool confirmWarnings,
  }) async {
    final token = review.token;
    if (token == null ||
        !review.signatures.contains(signature) ||
        (review.hasWarnings && !confirmWarnings)) {
      throw ApiException('Confirma los datos de la revisión antes de firmar.');
    }
    final response = await _client.post(
      '/ordenes/${Uri.encodeComponent(review.orderId)}/liberacion',
      data: {
        'identidad_token': token,
        'confirmar_identidad': true,
        'tipo_firma': signature.apiValue,
        if (confirmWarnings) 'confirmar_advertencias': true,
      },
    );
    final data = response['data'];
    if (data is Map &&
        data['orden_clinica_id'] == review.orderId &&
        data['tenant_id'] == review.laboratoryId) {
      final version = data['version'];
      if (version is int && version > 0) return version;
    }
    throw ApiException('No se pudo confirmar la versión liberada.');
  }

  Future<void> emailReport(String orderId, String email) async {
    await _client.post('/orders/$orderId/email', data: {'email': email.trim()});
  }

  Future<void> shareReport(String orderId) async {
    final bytes = await _client.bytes('/orders/$orderId/report');
    final file = XFile.fromData(bytes, mimeType: 'application/pdf');
    await SharePlus.instance.share(
      ShareParams(
        subject: 'Resultados de laboratorio',
        text: 'Reporte generado por LIDIA LabFlow.',
        files: [file],
        fileNameOverrides: ['Resultados_LabFlow_$orderId.pdf'],
      ),
    );
  }
}
