import 'package:pdfrx/pdfrx.dart';

import '../models/report_catalog.dart';

/// A viewer document for bytes already verified by LabApi.authorizedReportPdf.
/// pdfrx caches by document key rather than Flutter widget key. Each authorized
/// route owns a distinct scope so another session or report cannot reuse it.
class ReportPdfDocument extends PdfDocumentRefData {
  ReportPdfDocument(
    super.data, {
    required ReportVersion version,
    required Object accessScope,
  }) : super(
         sourceName: 'reporte-v${version.number}.pdf',
         key: PdfDocumentRefKey('reporte', [
           accessScope,
           version.id,
           version.sha256,
         ]),
       );
}
