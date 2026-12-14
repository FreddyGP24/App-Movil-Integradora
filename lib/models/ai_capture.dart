import 'dart:math';

import 'result_draft.dart';

String aiRequestId() {
  final random = Random.secure();
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 15) | 64;
  bytes[8] = (bytes[8] & 63) | 128;
  final s = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return '${s.substring(0, 8)}-${s.substring(8, 12)}-${s.substring(12, 16)}-${s.substring(16, 20)}-${s.substring(20)}';
}

class AiProposal {
  const AiProposal({
    required this.id,
    required this.field,
    required this.text,
    required this.value,
    required this.unit,
    required this.reading,
    required this.reason,
    required this.decision,
    required this.confirmedValue,
  });
  final String id, text, reading, decision;
  final DraftField field;
  final String? value, unit, reason, confirmedValue;
}

class AiExecution {
  const AiExecution({
    required this.id,
    required this.detailId,
    required this.state,
    required this.revision,
    required this.proposals,
    this.errorCode,
    this.summary,
  });
  final String id, detailId, state;
  final int revision;
  final String? errorCode;
  final AiExtractionSummary? summary;
  final List<AiProposal> proposals;

  // Some responses retain only the displayed reading in texto_leido.
  // C is a display marker, never an analyte or a unit.
  static const _decimal = r'[+-]?(?:\d+(?:[.,]\d+)?|[.,]\d+)';
  static final _singleReading = RegExp(
    r'^(?:(?:C\s*=|(?:resultado|result|lectura)\s*[:=])\s*)?'
    '($_decimal)\$',
    caseSensitive: false,
  );
  static final _pairedReading = RegExp(
    r'^(?:(?:prueba|test)\s*:\s*)?([\p{L}][\p{L} .-]{0,79}?)\s+'
    r'(?:(?:result|resultado)\s*:\s*)?A\s*=\s*'
    '$_decimal\\s+C\\s*=\\s*($_decimal)\$',
    caseSensitive: false,
    unicode: true,
  );
  static final _initialReading = RegExp(
    r'^(\p{L})\.?(?:\s*([:=|])\s*|\s+)'
    '($_decimal)\$',
    unicode: true,
  );

  // Older responses lack a structured suggestion. Only match a single
  // numeric field, and never infer a match from the C marker itself.
  static bool _matchesHeader(String label, String name) {
    final header = label.trim().toLowerCase();
    final field = name.trim().toLowerCase();
    if (header.length < 2) return false;
    if (header == field) return true;
    return switch (header) {
      'cre' || 'crea' || 'creat' || 'creatinina' || 'creatinine' => const {
        'creatinina',
        'creatinina en sangre',
        'creatinina en suero',
        'creatinina sérica',
        'creatinina plasmática',
        'creatinine',
      }.contains(field),
      'glu' || 'glucosa' || 'glucose' => const {
        'glucosa',
        'glucosa en sangre',
        'glucosa en suero',
        'glucosa sérica',
        'glucosa plasmática',
        'glucose',
      }.contains(field),
      _ => false,
    };
  }

  String? unitlessLiteral(AiProposal row) {
    if (proposals.singleOrNull != row ||
        row.field.type != 'numero' ||
        row.decision != 'pendiente' ||
        (row.reason != 'UNIDAD_AUSENTE' && row.reason != 'PERFIL_REQUERIDO') ||
        row.reading == 'ausente' ||
        row.value != null ||
        row.unit != null ||
        summary?.highlighted != null ||
        summary?.fieldSuggestions.isNotEmpty == true ||
        summary?.notices.any((n) => n != 'FALTAN_RESULTADOS') == true) {
      return null;
    }
    final text = row.text.trim();
    final pair = _pairedReading.firstMatch(text);
    if (pair != null && _matchesHeader(pair[1]!, row.field.name)) {
      final value = pair[2]!;
      return value.length <= 40 ? value : null;
    }
    if (row.reason != 'UNIDAD_AUSENTE') return null;
    final initial = _initialReading.firstMatch(text);
    if (initial != null) {
      final letter = initial[1]!.toLowerCase();
      if (initial[2] != '=' || (letter != 'a' && letter != 'c')) {
        return row.field.name.trim().toLowerCase().startsWith(letter) &&
                initial[3]!.length <= 40
            ? initial[3]
            : null;
      }
    }
    final literal = _singleReading.firstMatch(text)?.group(1);
    return literal != null && literal.length <= 40 ? literal : null;
  }

  bool needsMarkerCheck(AiProposal row) {
    final highlighted = summary?.highlighted;
    final suggestion =
        summary?.fieldSuggestions[row.field.id] ??
        (highlighted?.parameterIds.singleOrNull == row.field.id
            ? highlighted
            : null);
    return suggestion?.context == 'marcador_c' ||
        (unitlessLiteral(row) != null &&
            _pairedReading.hasMatch(row.text.trim()));
  }

  bool get processing => {'pendiente', 'en_proceso'}.contains(state);
  String get label => switch (state) {
    'recibida' => 'Imagen recibida',
    'pendiente' => 'Pendiente',
    'en_proceso' => 'Procesando',
    'completado' => 'Completado',
    _ => 'Fallido',
  };

  factory AiExecution.parse(
    Map<String, dynamic> response,
    ResultDraft draft,
    String detailId, {
    String? expectedId,
  }) {
    final data = response['data'];
    if (data is! Map) throw const FormatException();
    final id = data['id'], state = data['estado'];
    final study = draft.aiStudies.where((s) => s.id == detailId).firstOrNull;
    final revision =
        data['revision_propuestas'] ?? (state == 'recibida' ? 0 : null);
    if (id is! String ||
        id.isEmpty ||
        (expectedId != null && id != expectedId) ||
        data['tenant_id'] != draft.target.laboratoryId ||
        data['orden_clinica_id'] != draft.target.orderId ||
        data['muestra_id'] != draft.target.sampleId ||
        data['detalle_orden_id'] != detailId ||
        study == null ||
        !{
          'recibida',
          'pendiente',
          'en_proceso',
          'completado',
          'fallido',
        }.contains(state) ||
        revision is! int ||
        revision < 0) {
      throw const FormatException();
    }
    final fields = {for (final field in study.numericFields) field.id: field};
    final raw = data['propuestas'] ?? (state == 'recibida' ? [] : null);
    if (raw is! List || (state != 'completado' && raw.isNotEmpty)) {
      throw const FormatException();
    }
    final ids = <String>{}, parameters = <String>{};
    final proposals = <AiProposal>[];
    for (final row in raw) {
      if (row is! Map) throw const FormatException();
      final field = fields[row['parametro_id']];
      final proposalId = row['id'], text = row['texto_leido'] ?? '';
      final value = row['valor_propuesto'], decision = row['decision'];
      final reading = row['estado_extraccion'];
      if (field == null ||
          row['detalle_orden_id'] != detailId ||
          proposalId is! String ||
          proposalId.isEmpty ||
          !ids.add(proposalId) ||
          !parameters.add(field.id) ||
          text is! String ||
          (value != null && value is! String) ||
          !{'legible', 'ausente', 'ambiguo'}.contains(reading) ||
          !{'pendiente', 'aceptada', 'rechazada'}.contains(decision) ||
          (reading != 'legible' && value != null) ||
          (value is String && (value.isEmpty || value.length > 255)) ||
          (row['unidad_leida'] != null && row['unidad_leida'] is! String) ||
          (row['motivo_pendiente'] != null &&
              row['motivo_pendiente'] is! String) ||
          (row['valor_confirmado'] != null &&
              row['valor_confirmado'] is! String) ||
          (decision == 'aceptada' && row['valor_confirmado'] is! String)) {
        throw const FormatException();
      }
      proposals.add(
        AiProposal(
          id: proposalId,
          field: field,
          text: text,
          value: value as String?,
          unit: row['unidad_leida'] as String?,
          reading: reading as String,
          reason: row['motivo_pendiente'] as String?,
          decision: decision as String,
          confirmedValue: row['valor_confirmado'] as String?,
        ),
      );
    }
    if (state == 'completado' && parameters.length != fields.length) {
      throw const FormatException();
    }
    if (data['codigo_error'] != null && data['codigo_error'] is! String) {
      throw const FormatException();
    }
    final rawSummary = data['resumen_extraccion'];
    if (rawSummary != null && state != 'completado') {
      throw const FormatException();
    }
    return AiExecution(
      id: id,
      detailId: detailId,
      state: state as String,
      revision: revision,
      proposals: List.unmodifiable(proposals),
      errorCode: data['codigo_error'] as String?,
      summary: rawSummary == null
          ? null
          : AiExtractionSummary.parse(rawSummary, proposals),
    );
  }
}

typedef AiUnitConversion = ({
  String originalValue,
  String originalUnit,
  String studyValue,
  String studyUnit,
});

class AiExtractionSummary {
  const AiExtractionSummary._(
    this.device,
    this.notices,
    this.highlighted,
    this.conversions,
    this.fieldSuggestions,
    this.visibleValues,
  );

  final String device;
  final Set<String> notices;
  final AiHighlightedReading? highlighted;
  final Map<String, AiUnitConversion> conversions;
  final Map<String, AiHighlightedReading> fieldSuggestions;
  final Map<String, String> visibleValues;

  static AiExtractionSummary parse(Object? raw, List<AiProposal> proposals) {
    if (raw is! Map || raw['equipo'] is! Map || raw['avisos'] is! List) {
      throw const FormatException();
    }
    final equipment = raw['equipo'] as Map;
    final kind = switch (equipment['tipo']) {
      'medidor_individual' => 'Medidor de un resultado',
      'analizador_individual' => 'Analizador de un analito',
      'panel' => 'Panel de resultados',
      'otro' => 'Equipo sin identificar',
      _ => throw const FormatException(),
    };
    final identity = <String>[];
    for (final key in ['marca', 'modelo']) {
      final value = equipment[key];
      if (value == null) continue;
      if (value is! String || value.length > 80) throw const FormatException();
      if (value.trim().isNotEmpty) identity.add(value.trim());
    }
    final notices = (raw['avisos'] as List).whereType<String>().toSet();
    const imageNotices = {
      'NO_CORRESPONDE',
      'IMAGEN_ILEGIBLE',
      'MUESTRA_AMBIGUA',
    };
    final required = proposals.where((row) => row.field.required);
    final detected = required.where((row) => row.value != null).length;
    final imageWarnings = notices.intersection(imageNotices);
    if (notices.length != (raw['avisos'] as List).length ||
        notices.difference({...imageNotices, 'FALTAN_RESULTADOS'}).isNotEmpty ||
        imageWarnings.length > 1 ||
        (imageWarnings.isNotEmpty &&
            proposals.any((row) => row.value != null)) ||
        raw['requeridos'] != required.length ||
        raw['requeridos_detectados'] != detected ||
        notices.contains('FALTAN_RESULTADOS') != (detected < required.length)) {
      throw const FormatException();
    }
    final highlighted = raw['lectura_destacada'];
    final pendingReading = raw['lectura_pendiente'];
    final hasProposals = proposals.any((row) => row.value != null);
    if (highlighted != null &&
        (imageWarnings.isNotEmpty || hasProposals || pendingReading != null)) {
      throw const FormatException();
    }
    if (pendingReading != null && (!hasProposals || imageWarnings.isNotEmpty)) {
      throw const FormatException();
    }
    final reading = highlighted ?? pendingReading;
    final conversions = <String, AiUnitConversion>{};
    if (raw['conversiones'] case final entries?) {
      if (entries is! Map) throw const FormatException();
      for (final entry in entries.entries) {
        final row = proposals.where((p) => p.field.id == entry.key).firstOrNull;
        final info = entry.value;
        if (row == null ||
            row.field.type != 'numero' ||
            row.value == null ||
            info is! Map ||
            info['valor_original'] is! String ||
            info['unidad_original'] is! String ||
            info['unidad_original'] != row.unit ||
            info['unidad_destino'] is! String ||
            info['unidad_destino'] != row.field.unit) {
          throw const FormatException();
        }
        final original = (info['valor_original'] as String).trim();
        if (original.length > 255 ||
            double.tryParse(original.replaceAll(',', '.'))?.isFinite != true ||
            double.tryParse(row.value!)?.isFinite != true) {
          throw const FormatException();
        }
        conversions[row.field.id] = (
          originalValue: original,
          originalUnit: row.unit!,
          studyValue: row.value!,
          studyUnit: row.field.unit!,
        );
      }
    }
    final fieldSuggestions = <String, AiHighlightedReading>{};
    for (final key in [
      'sugerencias_por_etiqueta',
      'sugerencias_para_revision',
    ]) {
      final suggestions = raw[key];
      if (suggestions == null) continue;
      if (suggestions is! Map || imageWarnings.isNotEmpty) {
        throw const FormatException();
      }
      for (final entry in suggestions.entries) {
        final id = entry.key;
        if (id is! String || entry.value == null) {
          throw const FormatException();
        }
        final suggestion = AiHighlightedReading.parse(entry.value, proposals);
        if (suggestion.parameterIds.singleOrNull != id ||
            (key == 'sugerencias_por_etiqueta' &&
                suggestion.visibleLabel == null) ||
            (key == 'sugerencias_para_revision' &&
                suggestion.visibleLabel != null) ||
            fieldSuggestions.containsKey(id)) {
          throw const FormatException();
        }
        fieldSuggestions[id] = suggestion;
      }
    }
    final highlightedReading = reading == null
        ? null
        : AiHighlightedReading.parse(reading, proposals);
    for (final suggestion in [
      ...fieldSuggestions.values,
      if (highlightedReading != null &&
          !fieldSuggestions.containsKey(
            highlightedReading.parameterIds.singleOrNull,
          ))
        highlightedReading,
    ]) {
      if (suggestion.reviewUnit case final unit?) {
        conversions[suggestion.parameterIds.single] = (
          originalValue: suggestion.value,
          originalUnit: suggestion.unit!,
          studyValue: suggestion.reviewValue,
          studyUnit: unit,
        );
      }
    }
    final visibleValues = <String, String>{};
    if (raw['valores_visibles'] case final values?) {
      if (values is! Map) throw const FormatException();
      for (final entry in values.entries) {
        final row = proposals.where((p) => p.field.id == entry.key).firstOrNull;
        final value = entry.value;
        final suggestion = fieldSuggestions[entry.key];
        final reviewValue = row?.value ?? suggestion?.reviewValue;
        if (row == null ||
            row.field.type != 'numero' ||
            reviewValue == null ||
            conversions.containsKey(row.field.id) ||
            value is! String ||
            value.length > 255 ||
            row.field.normalize(value) != reviewValue) {
          throw const FormatException();
        }
        visibleValues[row.field.id] = value;
      }
    }
    return AiExtractionSummary._(
      identity.isEmpty ? kind : '${identity.join(' ')} · $kind',
      Set.unmodifiable(notices),
      highlightedReading,
      Map.unmodifiable(conversions),
      Map.unmodifiable(fieldSuggestions),
      Map.unmodifiable(visibleValues),
    );
  }
}

class AiHighlightedReading {
  const AiHighlightedReading._(
    this.value,
    this.unit,
    this.parameterIds,
    this.reviewValue,
    this.reviewUnit,
    this.context,
    this.visibleLabel,
  );

  final String value;
  final String? unit;
  final Set<String> parameterIds;
  final String reviewValue;
  final String? reviewUnit, context;
  final String? visibleLabel;

  static AiHighlightedReading parse(Object raw, List<AiProposal> proposals) {
    if (raw is! Map) throw const FormatException();
    final value = raw['valor'], unit = raw['unidad'], ids = raw['parametros'];
    if (value is! String ||
        value.length > 40 ||
        double.tryParse(value)?.isFinite != true ||
        (unit != null &&
            (unit is! String || unit.isEmpty || unit.length > 100)) ||
        ids is! List ||
        ids.isEmpty) {
      throw const FormatException();
    }
    final parameters = ids.whereType<String>().toSet();
    final pendingNumericIds = {
      for (final row in proposals)
        if (row.field.type == 'numero' && row.value == null) row.field.id,
    };
    if (parameters.length != ids.length ||
        !pendingNumericIds.containsAll(parameters)) {
      throw const FormatException();
    }
    final reviewValue = raw['valor_revision'];
    final reviewUnit = raw['unidad_revision'];
    final context = raw['contexto'];
    final label = raw['etiqueta'];
    if ((reviewValue != null || reviewUnit != null) &&
        (parameters.length != 1 ||
            unit == null ||
            reviewValue is! String ||
            reviewValue.length > 40 ||
            double.tryParse(reviewValue)?.isFinite != true ||
            reviewUnit is! String ||
            reviewUnit.isEmpty ||
            proposals
                    .firstWhere((row) => row.field.id == parameters.single)
                    .field
                    .unit !=
                reviewUnit)) {
      throw const FormatException();
    }
    if (context != null && context != 'memoria' && context != 'marcador_c') {
      throw const FormatException();
    }
    if (label != null &&
        (label is! String || label.trim().isEmpty || label.length > 24)) {
      throw const FormatException();
    }
    return AiHighlightedReading._(
      value,
      unit as String?,
      Set.unmodifiable(parameters),
      reviewValue as String? ?? value,
      reviewUnit as String?,
      context as String?,
      label as String?,
    );
  }
}

class AiDecision {
  const AiDecision(this.proposal, this.decision, this.value);
  final AiProposal proposal;
  final String decision;
  final String? value;
  Map<String, dynamic> toJson() => {
    'propuesta_id': proposal.id,
    'decision': decision,
    if (decision == 'aceptada') 'valor': value,
  };
}

class AiReviewAttempt {
  AiReviewAttempt({
    required this.draft,
    required this.execution,
    required List<AiDecision> decisions,
    required this.confirmWarnings,
  }) : decisions = List.unmodifiable(decisions),
       requestId = aiRequestId();
  final ResultDraft draft;
  final AiExecution execution;
  final List<AiDecision> decisions;
  final bool confirmWarnings;
  final String requestId;
  Map<String, dynamic> toJson() => {
    'detalle_orden_id': execution.detailId,
    'revision_borrador': draft.revision,
    'revision_propuestas': execution.revision,
    'identidad_token': draft.token,
    'confirmar_identidad': true,
    'confirmar_advertencias': confirmWarnings,
    'decisiones': decisions.map((d) => d.toJson()).toList(),
  };
}
