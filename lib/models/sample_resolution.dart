import 'order_consultation.dart';

/// Identity returned by the same resolver used for PC labels (HU-12).
class SampleResolution {
  SampleResolution(Map<String, dynamic> response, String requestedCode) {
    final data = response['data'];
    if (data is! Map<String, dynamic>) throw const FormatException();
    sampleId = _text(data, 'id');
    code = _text(data, 'codigo');
    status = _text(data, 'estado');
    // The resolver maps a compact label to the original code used in the
    // order and draft. Match that original code when checking the sample.
    final compactLabel =
        requestedCode.length == 12 &&
        RegExp(r'^[0-9]+$').hasMatch(requestedCode);
    if (!validCode(code) ||
        (code != requestedCode && !compactLabel) ||
        data['vigente'] is! bool) {
      throw const FormatException();
    }
    current = data['vigente'] as bool;
    final order = data['orden'];
    final patient = data['paciente'];
    if (order is! Map || patient is! Map || data['estudios'] is! List) {
      throw const FormatException();
    }
    orderId = _text(order, 'id');
    orderFolio = _text(order, 'folio');
    patientId = _text(patient, 'id');
    patientName = _text(patient, 'nombre_completo');
    patientFolio = _text(patient, 'folio');
    studies = {};
    for (final study in data['estudios'] as List) {
      if (study is! Map) throw const FormatException();
      final detail = _text(study, 'detalle_id');
      if (studies.containsKey(detail)) throw const FormatException();
      studies[detail] = (_text(study, 'estudio_id'), _text(study, 'nombre'));
    }
    if (current && studies.isEmpty) throw const FormatException();
  }

  late final String sampleId, code, status, orderId, orderFolio;
  late final String patientId, patientName, patientFolio;
  late final bool current;
  late final Map<String, (String, String)> studies;

  static bool validCode(String code) =>
      code.isNotEmpty &&
      code.length <= 50 &&
      code.codeUnits.every((unit) => unit >= 0x21 && unit <= 0x7e);

  static String _text(Map data, String field) {
    final value = data[field];
    if (value is! String || value.trim().isEmpty) {
      throw const FormatException();
    }
    return value;
  }

  bool matches(SampleConsultation result) {
    final order = result.order;
    final sample = result.sample;
    return order.summary.id == orderId &&
        order.summary.folio == orderFolio &&
        order.summary.patientId == patientId &&
        order.summary.patientName == patientName &&
        order.patientFolio == patientFolio &&
        sample.id == sampleId &&
        sample.code == code &&
        sample.current == current &&
        sample.status == status &&
        sample.studies.length == studies.length &&
        sample.studies.every(
          (study) => studies[study.detailId] == (study.studyId, study.name),
        );
  }

  static bool sameIdentity(SampleConsultation a, SampleConsultation b) {
    final studies = {
      for (final s in a.sample.studies) s.detailId: (s.studyId, s.name),
    };
    return a.order.summary.laboratoryId == b.order.summary.laboratoryId &&
        a.order.summary.id == b.order.summary.id &&
        a.order.summary.folio == b.order.summary.folio &&
        a.order.summary.patientId == b.order.summary.patientId &&
        a.order.summary.patientName == b.order.summary.patientName &&
        a.order.patientFolio == b.order.patientFolio &&
        a.sample.id == b.sample.id &&
        a.sample.code == b.sample.code &&
        a.sample.status == b.sample.status &&
        a.sample.current == b.sample.current &&
        a.sample.container == b.sample.container &&
        a.sample.type == b.sample.type &&
        a.sample.additive == b.sample.additive &&
        a.sample.studies.length == b.sample.studies.length &&
        b.sample.studies.every(
          (s) => studies[s.detailId] == (s.studyId, s.name),
        );
  }
}
