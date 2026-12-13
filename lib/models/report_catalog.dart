/// Snapshot of the report versions returned by the tenant-scoped API.
class ReportCatalog {
  ReportCatalog({
    required this.orderId,
    required this.tenantId,
    required this.status,
    required this.versions,
    this.canShare = false,
  });

  final String orderId;
  final String tenantId;
  final ReportStatus status;
  final List<ReportVersion> versions;
  final bool canShare;

  static ReportCatalog fromResponse(
    Map<String, dynamic> response, {
    required String orderId,
    required String tenantId,
  }) {
    final data = response['data'];
    if (data is! Map ||
        data['orden_clinica_id'] != orderId ||
        data['tenant_id'] != tenantId ||
        data['versiones'] is! List) {
      throw const FormatException('Identidad de reporte inválida');
    }
    final status = ReportStatus.parse(data['estado']);
    final rawVersions = data['versiones'] as List;
    final versions = rawVersions.map(ReportVersion.fromJson).toList();
    if (versions.map((v) => v.id).toSet().length != versions.length ||
        versions.map((v) => v.number).toSet().length != versions.length ||
        (status == ReportStatus.available && versions.isEmpty)) {
      throw const FormatException('Versiones incoherentes');
    }
    versions.sort((a, b) => b.number.compareTo(a.number));
    if ((status == ReportStatus.draft && versions.isNotEmpty) ||
        (status == ReportStatus.available && !versions.first.canOpen)) {
      throw const FormatException('Estado y versión no coinciden');
    }
    return ReportCatalog(
      orderId: orderId,
      tenantId: tenantId,
      status: status,
      versions: List.unmodifiable(versions),
      canShare:
          data['acciones'] is Map && data['acciones']['compartir'] == true,
    );
  }
}

enum ReportStatus {
  draft('Borrador'),
  pending('PDF en espera'),
  generating('PDF en generación'),
  available('Liberado'),
  failed('Error al generar PDF');

  const ReportStatus(this.label);
  final String label;

  static ReportStatus parse(Object? value) => switch (value) {
    'borrador' => draft,
    'pendiente' => pending,
    'generando' => generating,
    'disponible' => available,
    'fallido' => failed,
    _ => throw const FormatException('Estado de reporte desconocido'),
  };
}

enum PdfGenerationStatus {
  pending('PDF en espera'),
  generating('PDF en generación'),
  ready('PDF disponible'),
  failed('Error al generar PDF');

  const PdfGenerationStatus(this.label);
  final String label;
}

class ReportVersion {
  ReportVersion({
    required this.id,
    required this.number,
    required this.sha256,
    required this.createdAt,
    required this.pdfPath,
    required this.signatureType,
    required this.signatureStatus,
    this.pdfStatus = PdfGenerationStatus.ready,
  });

  final String id;
  final int number;
  final String? sha256;
  final DateTime createdAt;
  final String? pdfPath;
  final String signatureType;
  final String signatureStatus;
  final PdfGenerationStatus pdfStatus;
  bool get canOpen => pdfStatus == PdfGenerationStatus.ready;
  bool get hasElectronicSignature =>
      signatureType == 'electronica' && signatureStatus == 'firmado';

  static final _uuid = RegExp(
    r'^[a-f0-9]{8}-[a-f0-9]{4}-[1-8][a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$',
  );
  static final _hash = RegExp(r'^[a-f0-9]{64}$');

  static ReportVersion fromJson(dynamic value) {
    if (value is! Map) throw const FormatException('Versión inválida');
    final id = value['id'];
    final number = value['version'];
    final hash = value['sha256'];
    final created = value['creado_at'];
    final path = value['pdf_path'];
    final type = value['tipo_firma'];
    final state = value['estado_firma'];
    final pdfStatus = switch (value['estado_pdf']) {
      null || 'listo' => PdfGenerationStatus.ready,
      'pendiente' => PdfGenerationStatus.pending,
      'generando' => PdfGenerationStatus.generating,
      'fallido' => PdfGenerationStatus.failed,
      _ => throw const FormatException('Estado PDF desconocido'),
    };
    final ready = pdfStatus == PdfGenerationStatus.ready;
    if (id is! String ||
        !_uuid.hasMatch(id) ||
        number is! int ||
        number < 1 ||
        (ready ? hash is! String || !_hash.hasMatch(hash) : hash != null) ||
        created is! String ||
        !RegExp(r'(Z|[+-]\d{2}:\d{2})$').hasMatch(created) ||
        (ready ? path != '/api/v1/reportes/$id/pdf' : path != null) ||
        !{'electronica', 'autografa'}.contains(type) ||
        !{'firmado', 'pendiente_autografa'}.contains(state)) {
      throw const FormatException('Versión o acceso PDF inválido');
    }
    final date = DateTime.tryParse(created);
    if (date == null) throw const FormatException('Fecha inválida');
    return ReportVersion(
      id: id,
      number: number,
      sha256: hash as String?,
      createdAt: date.toUtc(),
      pdfPath: path as String?,
      signatureType: type as String,
      signatureStatus: state as String,
      pdfStatus: pdfStatus,
    );
  }
}
