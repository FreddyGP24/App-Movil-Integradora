typedef ReleaseSample = ({String code, String? container, String status});
typedef ReleaseResult = ({
  String name,
  String? value,
  String? unit,
  String? reference,
  String? warning,
});
typedef ReleaseStudy = ({
  String name,
  List<ReleaseSample> samples,
  List<ReleaseResult> results,
});

class ResultReleaseReview {
  const ResultReleaseReview._({
    required this.orderId,
    required this.laboratoryId,
    required this.folio,
    required this.patientName,
    required this.patientFolio,
    required this.releasedVersion,
    required this.blockers,
    required this.studies,
    required this.token,
  });

  final String orderId, laboratoryId, folio, patientName, patientFolio;
  final String? token;
  final int? releasedVersion;
  final List<String> blockers;
  final List<ReleaseStudy> studies;

  bool get hasWarnings =>
      studies.any((study) => study.results.any((row) => row.warning != null));

  factory ResultReleaseReview.fromResponse(
    Map<String, dynamic> response, {
    required String orderId,
    required String laboratoryId,
    required String patientId,
  }) {
    final data = response['data'] as Map<String, dynamic>;
    final token = data['identidad_token'] as String?;
    final version = data['version_liberada'] as int?;
    final blockers = List<String>.unmodifiable(data['bloqueos'] as List);
    if (data['orden_clinica_id'] != orderId ||
        data['tenant_id'] != laboratoryId ||
        data['paciente_id'] != patientId ||
        (version != null && version < 1) ||
        (token != null &&
            (token.isEmpty || version != null || blockers.isNotEmpty)) ||
        (token == null && version == null && blockers.isEmpty)) {
      throw const FormatException('Revisión de liberación inválida.');
    }

    final studies = List<ReleaseStudy>.unmodifiable(
      (data['estudios'] as List).cast<Map<String, dynamic>>().map(
        (study) => (
          name: study['nombre'] as String,
          samples: List<ReleaseSample>.unmodifiable(
            (study['muestras'] as List).cast<Map<String, dynamic>>().map(
              (sample) => (
                code: sample['codigo_barras'] as String,
                container: sample['recipiente'] as String?,
                status: sample['estatus'] as String,
              ),
            ),
          ),
          results: List<ReleaseResult>.unmodifiable(
            (study['resultados'] as List).cast<Map<String, dynamic>>().map(
              (row) => (
                name: row['nombre'] as String,
                value: row['valor'] as String?,
                unit: row['unidad'] as String?,
                reference: row['referencia'] as String?,
                warning: row['advertencia'] as String?,
              ),
            ),
          ),
        ),
      ),
    );
    if (token != null && studies.isEmpty) {
      throw const FormatException('Faltan los estudios que deben firmarse.');
    }

    return ResultReleaseReview._(
      orderId: orderId,
      laboratoryId: laboratoryId,
      folio: data['folio'] as String,
      patientName: data['paciente'] as String,
      patientFolio: data['paciente_folio'] as String,
      releasedVersion: version,
      blockers: blockers,
      studies: studies,
      token: token,
    );
  }
}
