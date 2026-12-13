import 'dart:math';

import 'order_consultation.dart';

class DraftField {
  const DraftField({
    required this.detailId,
    required this.id,
    required this.name,
    required this.type,
    required this.required,
    required this.options,
    required this.references,
    this.unit,
  });
  final String detailId, id, name, type;
  final bool required;
  final String? unit;
  final List<String> options;
  final List<String> references;
  String get key => '$detailId:$id';
  String? normalize(String? value) {
    final text = value?.trim() ?? '';
    return text.isEmpty
        ? null
        : type == 'numero'
        ? text.replaceAll(',', '.')
        : text;
  }
}

class DraftStudy {
  const DraftStudy({
    required this.id,
    required this.name,
    required this.fields,
    required this.primarySample,
  });
  final String id, name;
  final List<DraftField> fields;
  final bool primarySample;
  Iterable<DraftField> get numericFields =>
      fields.where((field) => field.type == 'numero');
}

class ResultDraft {
  ResultDraft._({
    required this.target,
    required this.patientName,
    required this.patientFolio,
    required this.orderFolio,
    required this.sampleStatus,
    required this.container,
    required this.editable,
    required this.revision,
    required this.studies,
    required this.values,
    required this.warnings,
    this.token,
    this.block,
    this.savedAt,
  });
  final OrderWorkTarget target;
  final String patientName, patientFolio, orderFolio, sampleStatus;
  final String? container, token, block;
  final bool editable;
  final int revision;
  final DateTime? savedAt;
  final List<DraftStudy> studies;
  final Map<String, String?> values;
  final Map<String, String> warnings;
  Iterable<DraftField> get fields => studies.expand((s) => s.fields);
  Iterable<DraftStudy> get aiStudies => studies.where(
    (study) => study.primarySample && study.numericFields.isNotEmpty,
  );
  bool get canEdit => editable && sampleStatus == 'recibida';
  String? get reason =>
      block ??
      (sampleStatus != 'recibida'
          ? 'La muestra debe figurar como recibida antes de guardar resultados.'
          : null);

  factory ResultDraft.fromResponse(
    Map<String, dynamic> response,
    OrderWorkTarget target,
  ) {
    final data = _map(response['data']);
    final order = _map(data['orden']);
    final patient = _map(order['paciente']);
    final editable = data['editable'];
    final revision = data['revision'];
    final token = data['identidad_token'];
    if (data['orden_clinica_id'] != target.orderId ||
        data['tenant_id'] != target.laboratoryId ||
        patient['id'] != target.patientId ||
        editable is! bool ||
        revision is! int ||
        revision < 0 ||
        data['estado'] != (editable ? 'borrador' : 'bloqueado') ||
        (editable && (token is! String || token.isEmpty)) ||
        (!editable && token != null) ||
        target.detailIds.isEmpty ||
        target.detailIds.toSet().length != target.detailIds.length) {
      throw const FormatException('Contexto de borrador inválido.');
    }
    final studies = <DraftStudy>[];
    final allFields = <String, DraftField>{};
    final details = <String>{};
    final selectedDetails = <String>{};
    String? status, container;
    for (final rawStudy in _list(data['estudios'])) {
      final study = _map(rawStudy);
      final detail = _text(study, 'detalle_id');
      _text(study, 'estudio_id');
      if (!details.add(detail)) {
        throw const FormatException('Detalle repetido.');
      }
      final fields = <DraftField>[];
      for (final rawParameter in _list(study['parametros'])) {
        final parameter = _map(rawParameter);
        final type = _text(parameter, 'tipo_captura');
        if (!{'numero', 'texto', 'seleccion'}.contains(type) ||
            parameter['requerido'] is! bool) {
          throw const FormatException('Tipo de parámetro inválido.');
        }
        final rawOptions = parameter['opciones'];
        final options = rawOptions == null
            ? <String>[]
            : _list(rawOptions).map((value) {
                if (value is! String || value.trim().isEmpty) {
                  throw const FormatException('Opción inválida.');
                }
                return value;
              }).toList();
        if ((type == 'seleccion' && options.isEmpty) ||
            options.toSet().length != options.length) {
          throw const FormatException('Opciones inválidas.');
        }
        final field = DraftField(
          detailId: detail,
          id: _text(parameter, 'id'),
          name: _text(parameter, 'nombre'),
          type: type,
          required: parameter['requerido'] as bool,
          unit: _optionalText(parameter['unidad_medida']),
          options: List.unmodifiable(options),
          references: List.unmodifiable(
            _list(parameter['referencias']).map(_reference),
          ),
        );
        if (allFields.containsKey(field.key)) {
          throw const FormatException('Parámetro repetido.');
        }
        allFields[field.key] = field;
        fields.add(field);
      }
      final primary = study['muestra'] == null ? null : _map(study['muestra']);
      final isPrimary = primary?['id'] == target.sampleId;
      var selected = isPrimary ? primary : null;
      if (study['muestras'] case final rawSamples?) {
        for (final rawSample in _list(rawSamples)) {
          final sample = _map(rawSample);
          if (sample['id'] != target.sampleId) continue;
          if (selected != null &&
              (selected['codigo_barras'] != sample['codigo_barras'] ||
                  selected['estatus'] != sample['estatus'] ||
                  selected['recipiente'] != sample['recipiente'])) {
            throw const FormatException('Recipiente inconsistente.');
          }
          selected = sample;
        }
      }
      if (selected != null) {
        if (selected['codigo_barras'] != target.sampleCode ||
            !target.detailIds.contains(detail)) {
          throw const FormatException('Recipiente diferente.');
        }
        final nextStatus = _text(selected, 'estatus');
        if (!{
              'preparada',
              'recolectada',
              'recibida',
              'procesada',
              'rechazada',
              'cancelada',
            }.contains(nextStatus) ||
            (status != null && status != nextStatus)) {
          throw const FormatException('Estado de muestra inválido.');
        }
        status = nextStatus;
        final nextContainer = _optionalText(selected['recipiente']);
        if (selectedDetails.isNotEmpty && container != nextContainer) {
          throw const FormatException();
        }
        container = nextContainer;
        selectedDetails.add(detail);
        studies.add(
          DraftStudy(
            id: detail,
            name: _text(study, 'nombre'),
            fields: List.unmodifiable(fields),
            primarySample: isPrimary,
          ),
        );
      } else if (target.detailIds.contains(detail)) {
        throw const FormatException('Asociación de muestra diferente.');
      }
    }
    if (selectedDetails.length != target.detailIds.length ||
        !selectedDetails.containsAll(target.detailIds) ||
        studies.any((s) => s.fields.isEmpty)) {
      throw const FormatException('Estudios del recipiente incompletos.');
    }
    final values = <String, String?>{};
    final warnings = <String, String>{};
    for (final rawResult in _list(data['resultados'])) {
      final row = _map(rawResult);
      final key =
          '${_text(row, 'detalle_orden_id')}:${_text(row, 'parametro_id')}';
      final field = allFields[key];
      final result = _map(row['resultado']);
      final value = result['valor'];
      if (field == null ||
          result['tipo'] != field.type ||
          (value != null && value is! String) ||
          !result.containsKey('valor') ||
          values.containsKey(key)) {
        throw const FormatException('Valor de borrador inválido.');
      }
      if (field.type == 'seleccion' &&
          value != null &&
          !field.options.contains(value)) {
        throw const FormatException('Selección ajena al parámetro.');
      }
      values[key] = value as String?;
      final evaluation = row['evaluacion'];
      if (evaluation != null) {
        final info = _map(evaluation);
        if (info['requires_confirmation'] is! bool) {
          throw const FormatException('Evaluación inválida.');
        }
        if (info['requires_confirmation'] == true) {
          warnings[key] =
              _optionalText(info['message']) ??
              'Revisa el valor fuera de referencia.';
        }
      }
    }
    final rawDate = data['guardado_at'];
    DateTime? savedAt;
    if (rawDate != null) {
      if (rawDate is! String ||
          !RegExp(r'(Z|[+-]\d{2}:\d{2})$').hasMatch(rawDate)) {
        throw const FormatException();
      }
      savedAt = DateTime.parse(rawDate);
    }
    final block = _optionalText(data['bloqueo']);
    if (!editable && block == null) {
      throw const FormatException('Falta motivo de bloqueo.');
    }
    return ResultDraft._(
      target: target,
      patientName: _text(patient, 'nombre_completo'),
      patientFolio: _text(patient, 'folio'),
      orderFolio: _text(order, 'folio'),
      sampleStatus: status!,
      container: container,
      editable: editable,
      revision: revision,
      token: token as String?,
      block: block,
      savedAt: savedAt,
      studies: List.unmodifiable(studies),
      values: Map.unmodifiable(values),
      warnings: Map.unmodifiable(warnings),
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
  if (value is! List) throw const FormatException('Lista inválida.');
  return value;
}

String _text(Map data, String key) {
  final value = data[key];
  if (value is! String || value.trim().isEmpty) {
    throw const FormatException('Identidad incompleta.');
  }
  return value;
}

String? _optionalText(Object? value) {
  if (value == null) return null;
  if (value is! String) throw const FormatException('Texto inválido.');
  return value.trim().isEmpty ? null : value;
}

String _reference(dynamic raw) {
  final ref = _map(raw);
  final label = _optionalText(ref['texto_referencia']);
  final min = ref['valor_min'], max = ref['valor_max'];
  for (final value in [min, max]) {
    if (value != null && (double.tryParse('$value')?.isFinite != true)) {
      throw const FormatException('Referencia inválida.');
    }
  }
  final interval =
      label ??
      (min == null && max == null
          ? 'Sin intervalo'
          : '${min ?? 'Sin mínimo'} a ${max ?? 'Sin máximo'}');
  final gender = _text(ref, 'genero_aplica');
  final from = ref['edad_min_dias'], to = ref['edad_max_dias'];
  if (from is! int || to is! int || from < 0 || to < from) {
    throw const FormatException('Edad de referencia inválida.');
  }
  return '$interval · $gender · $from a $to días';
}

class DraftValue {
  const DraftValue(this.field, this.value);
  final DraftField field;
  final String? value;
  Map<String, dynamic> toJson() => {
    'detalle_orden_id': field.detailId,
    'parametro_id': field.id,
    'resultado': {'tipo': field.type, 'valor': value},
  };
}

class DraftSaveAttempt {
  DraftSaveAttempt({
    required this.draft,
    required List<DraftValue> values,
    required this.confirmWarnings,
    String? requestId,
  }) : values = List.unmodifiable(values),
       requestId = requestId ?? _uuid();
  final ResultDraft draft;
  final List<DraftValue> values;
  final bool confirmWarnings;
  final String requestId;
  Map<String, dynamic> toJson() => {
    'confirmar_identidad': true,
    'identidad_token': draft.token,
    'revision': draft.revision,
    if (confirmWarnings) 'confirmar_advertencias': true,
    'resultados': values.map((row) => row.toJson()).toList(),
  };
}

String _uuid() {
  final random = Random.secure();
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 15) | 64;
  bytes[8] = (bytes[8] & 63) | 128;
  final s = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return '${s.substring(0, 8)}-${s.substring(8, 12)}-${s.substring(12, 16)}-${s.substring(16, 20)}-${s.substring(20)}';
}
