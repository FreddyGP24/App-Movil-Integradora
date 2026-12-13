class OrderListEntry {
  const OrderListEntry({
    required this.id,
    required this.folio,
    required this.status,
    required this.patientId,
    required this.patientName,
    required this.laboratoryId,
    required this.createdAt,
    this.studyNames = const [],
    this.pendingWork,
  });
  final String id;
  final String folio;
  final String status;
  final String patientId;
  final String patientName;
  final String laboratoryId;
  final DateTime createdAt;
  final List<String> studyNames;
  final String? pendingWork;
  static const statuses = ['pendiente', 'parcial', 'completado', 'cancelado'];
  static const pendingStatuses = ['pendiente', 'parcial'];

  factory OrderListEntry.fromJson(
    Map<String, dynamic> json, {
    required String laboratoryId,
  }) {
    final laboratory = json['laboratorio'];
    final patient = json['paciente'];
    if (laboratory is! Map ||
        laboratory['id'] != laboratoryId ||
        patient is! Map ||
        !statuses.contains(json['estatus'])) {
      throw const FormatException('Contexto de orden inválido.');
    }
    final date = _text(json, 'fecha_creacion');
    if (!RegExp(r'(Z|[+-]\d{2}:\d{2})$').hasMatch(date)) {
      throw const FormatException('Fecha de orden inválida.');
    }
    final pendingWork = _optionalText(json, 'pendiente_quimico');
    return OrderListEntry(
      id: _text(json, 'id'),
      folio: _text(json, 'folio'),
      status: json['estatus'] as String,
      patientId: _text(patient, 'id'),
      patientName: _text(patient, 'nombre_completo'),
      laboratoryId: laboratoryId,
      createdAt: DateTime.parse(date),
      pendingWork: pendingWork,
      studyNames: pendingWork == null
          ? const []
          : List.unmodifiable(
              _list(
                json['estudios'],
              ).map((study) => _optionalText(_map(study), 'nombre')).nonNulls,
            ),
    );
  }
}

String _text(Map json, String key) {
  final value = json[key];
  if (value is! String || value.trim().isEmpty) {
    throw const FormatException('Dato de orden inválido.');
  }
  return value;
}

class OrderPage {
  const OrderPage({
    required this.items,
    required this.page,
    required this.perPage,
    required this.total,
  });
  final List<OrderListEntry> items;
  final int page;
  final int perPage;
  final int total;
  int get lastPage => total == 0 ? 1 : (total + perPage - 1) ~/ perPage;
  bool get hasNext => page < lastPage;

  factory OrderPage.fromJson(
    Map<String, dynamic> json, {
    required String laboratoryId,
    required int requestedPage,
  }) {
    final meta = json['meta'];
    final data = json['data'];
    if (data is! List ||
        meta is! Map ||
        meta['pagina'] != requestedPage ||
        requestedPage < 1 ||
        meta['por_pagina'] is! int ||
        (meta['por_pagina'] as int) < 1 ||
        (meta['por_pagina'] as int) > 100 ||
        meta['total'] is! int ||
        (meta['total'] as int) < 0 ||
        data.length > (meta['por_pagina'] as int)) {
      throw const FormatException('Paginación de órdenes inválida.');
    }
    final items = data.map((item) {
      if (item is! Map<String, dynamic>) {
        throw const FormatException('Orden inválida.');
      }
      return OrderListEntry.fromJson(item, laboratoryId: laboratoryId);
    }).toList();
    if (items.map((order) => order.id).toSet().length != items.length ||
        items.length > (meta['total'] as int)) {
      throw const FormatException('Listado de órdenes inválido.');
    }
    return OrderPage(
      items: List.unmodifiable(items),
      page: requestedPage,
      perPage: meta['por_pagina'] as int,
      total: meta['total'] as int,
    );
  }
}

Map<String, dynamic> _map(Object? value) {
  if (value is! Map<String, dynamic>) {
    throw const FormatException('Objeto inválido.');
  }
  return value;
}

List<dynamic> _list(Object? value) {
  if (value is! List) {
    throw const FormatException('Lista inválida.');
  }
  return value;
}

String? _optionalText(Map json, String key) {
  final value = json[key];
  if (value == null) return null;
  if (value is! String) {
    throw const FormatException('Texto inválido.');
  }
  return value.trim().isEmpty ? null : value;
}

class ConsultationStudy {
  const ConsultationStudy({
    required this.detailId,
    required this.studyId,
    required this.name,
    this.code,
  });
  final String detailId;
  final String studyId;
  final String name;
  final String? code;
}

class SampleStudy {
  const SampleStudy({
    required this.detailId,
    required this.studyId,
    required this.name,
  });
  final String detailId;
  final String studyId;
  final String name;
}

class SampleInfo {
  const SampleInfo({
    required this.id,
    required this.code,
    required this.status,
    required this.current,
    required this.studies,
    this.type,
    this.container,
    this.additive,
    this.collectedAt,
  });
  final String id;
  final String code;
  final String status;
  final bool current;
  final List<SampleStudy> studies;
  final String? type;
  final String? container;
  final String? additive;
  final DateTime? collectedAt;
}

/// Identifiers passed to the scan/capture modules after the server query.
class OrderWorkTarget {
  const OrderWorkTarget({
    required this.laboratoryId,
    required this.orderId,
    required this.patientId,
    required this.sampleId,
    required this.sampleCode,
    required this.detailIds,
  });
  final String laboratoryId;
  final String orderId;
  final String patientId;
  final String sampleId;
  final String sampleCode;
  final List<String> detailIds;
}

class SampleConsultation {
  const SampleConsultation({required this.order, required this.sample});
  final OrderConsultation order;
  final SampleInfo sample;
  OrderWorkTarget get target => OrderWorkTarget(
    laboratoryId: order.summary.laboratoryId,
    orderId: order.summary.id,
    patientId: order.summary.patientId,
    sampleId: sample.id,
    sampleCode: sample.code,
    detailIds: List.unmodifiable(sample.studies.map((study) => study.detailId)),
  );
}

class OrderActions {
  const OrderActions({
    this.provided = false,
    this.consult = false,
    this.capture = false,
    this.reports = false,
  });
  final bool consult;
  final bool provided;
  final bool capture;
  final bool reports;

  factory OrderActions.fromResponse(Map<String, dynamic> response) {
    final meta = response['meta'];
    if (meta == null) return const OrderActions();
    if (meta is! Map) throw const FormatException('Acciones inválidas.');
    final actions = meta['acciones'];
    if (actions == null) return const OrderActions();
    if (actions is! Map ||
        actions['consultar'] is! bool ||
        actions['capturar'] is! bool ||
        actions['reportes'] is! bool) {
      throw const FormatException('Acciones inválidas.');
    }
    return OrderActions(
      provided: true,
      consult: actions['consultar'] as bool,
      capture: actions['capturar'] as bool,
      reports: actions['reportes'] as bool,
    );
  }
}

class OrderConsultation {
  const OrderConsultation({
    required this.summary,
    required this.patientBirthDate,
    required this.patientGender,
    required this.studies,
    required this.samples,
    this.actions = const OrderActions(),
    this.patientFolio,
    this.doctor,
  });
  final OrderListEntry summary;
  final String patientBirthDate;
  final String patientGender;
  final String? patientFolio;
  final String? doctor;
  final List<ConsultationStudy> studies;
  final List<SampleInfo> samples;
  final OrderActions actions;

  factory OrderConsultation.fromResponses(
    Map<String, dynamic> orderResponse,
    Map<String, dynamic> samplesResponse, {
    required String laboratoryId,
    required String orderId,
  }) {
    final order = _map(orderResponse['data']);
    final summary = OrderListEntry.fromJson(order, laboratoryId: laboratoryId);
    if (summary.id != orderId) {
      throw const FormatException('Orden diferente.');
    }
    final patient = _map(order['paciente']);
    final samplesData = _map(samplesResponse['data']);
    final sampleOrder = _map(samplesData['orden']);
    final samplePatient = _map(sampleOrder['paciente']);
    if (sampleOrder['id'] != orderId ||
        sampleOrder['folio'] != summary.folio ||
        sampleOrder['estado'] != summary.status ||
        _map(sampleOrder['laboratorio'])['id'] != laboratoryId ||
        samplePatient['id'] != summary.patientId ||
        samplePatient['nombre_completo'] != summary.patientName) {
      throw const FormatException('El contexto de las muestras no coincide.');
    }
    final studies = _list(order['estudios']).map((value) {
      final study = _map(value);
      return ConsultationStudy(
        detailId: _text(study, 'detalle_id'),
        studyId: _text(study, 'id'),
        name: _text(study, 'nombre'),
        code: _optionalText(study, 'codigo'),
      );
    }).toList();
    final details = {for (final study in studies) study.detailId: study};
    if (details.length != studies.length) {
      throw const FormatException('Estudios duplicados.');
    }
    final assignedRequirements = <String, Set<int?>>{};
    final samples = _list(samplesData['muestras']).map((value) {
      final sample = _map(value);
      final reference = _map(sample['orden']);
      if (reference['id'] != orderId ||
          reference['folio'] != summary.folio ||
          _map(sample['paciente'])['id'] != summary.patientId ||
          sample['vigente'] is! bool) {
        throw const FormatException('Muestra ajena a la orden.');
      }
      final associated = <String, SampleStudy>{};
      for (final value in _list(sample['estudios'])) {
        final study = _map(value);
        final detailId = _text(study, 'detalle_id');
        final studyId = _text(study, 'estudio_id');
        final requirement = study['requisito_indice'];
        if (details[detailId]?.studyId != studyId ||
            (requirement != null && (requirement is! int || requirement < 0))) {
          throw const FormatException('Asociación de muestra inválida.');
        }
        final indexes = assignedRequirements.putIfAbsent(
          detailId,
          () => <int?>{},
        );
        if ((requirement == null && indexes.isNotEmpty) ||
            indexes.contains(null) ||
            !indexes.add(requirement as int?)) {
          throw const FormatException('Toma de muestra duplicada.');
        }
        associated[detailId] = SampleStudy(
          detailId: detailId,
          studyId: studyId,
          name: _text(study, 'nombre'),
        );
      }
      if (sample['vigente'] == true && associated.isEmpty) {
        throw const FormatException('Muestra sin estudios.');
      }
      final date = _optionalText(sample, 'fecha_recoleccion');
      if (date != null && !RegExp(r'(Z|[+-]\d{2}:\d{2})$').hasMatch(date)) {
        throw const FormatException('Fecha de muestra inválida.');
      }
      return SampleInfo(
        id: _text(sample, 'id'),
        code: _text(sample, 'codigo'),
        status: _text(sample, 'estado'),
        current: sample['vigente'] as bool,
        studies: List.unmodifiable(associated.values),
        type: _optionalText(sample, 'tipo_muestra'),
        container: _optionalText(sample, 'recipiente'),
        additive: _optionalText(sample, 'aditivo'),
        collectedAt: date == null ? null : DateTime.parse(date),
      );
    }).toList();
    if (samples.map((sample) => sample.id).toSet().length != samples.length ||
        samples.map((sample) => sample.code).toSet().length != samples.length) {
      throw const FormatException('Recipientes duplicados.');
    }
    final birthday = _text(patient, 'fecha_nacimiento');
    DateTime.parse(birthday);
    return OrderConsultation(
      summary: summary,
      actions: OrderActions.fromResponse(orderResponse),
      patientBirthDate: birthday,
      patientGender: _text(patient, 'genero'),
      patientFolio: _optionalText(patient, 'folio'),
      doctor: _optionalText(order, 'medico_referente'),
      studies: List.unmodifiable(studies),
      samples: List.unmodifiable(samples),
    );
  }
}
