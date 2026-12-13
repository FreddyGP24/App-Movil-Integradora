import 'report_catalog.dart';

enum ReportShareAction {
  menuOpened('menu_abierto'),
  cancelled('cancelado'),
  unconfirmed('sin_confirmacion'),
  unavailable('no_disponible');

  const ReportShareAction(this.value);
  final String value;
}

class ReportShareGrant {
  const ReportShareGrant({
    required this.id,
    required this.versionId,
    required this.uri,
    required this.expiresAt,
  });
  final String id;
  final String versionId;
  final Uri uri;
  final DateTime expiresAt;

  static ReportShareGrant fromResponse(
    Map<String, dynamic> response, {
    required ReportVersion version,
    required String laboratoryId,
    required String apiBaseUrl,
    DateTime? now,
  }) {
    final data = response['data'];
    if (data is! Map ||
        data['intento_id'] is! String ||
        data['url'] is! String ||
        data['expira_at'] is! String ||
        data['version_id'] != version.id ||
        data['version'] != version.number ||
        data['sha256'] != version.sha256 ||
        data['canal'] != 'sistema') {
      throw const FormatException('Acceso compartido inválido');
    }
    final id = data['intento_id'] as String;
    final uuid = RegExp(
      r'^[a-f0-9]{8}-[a-f0-9]{4}-[1-8][a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$',
    );
    final uri = Uri.tryParse(data['url'] as String);
    final base = Uri.parse(apiBaseUrl);
    final expiry = DateTime.tryParse(data['expira_at'] as String)?.toUtc();
    final current = (now ?? DateTime.now()).toUtc();
    if (!uuid.hasMatch(id) ||
        uri == null ||
        expiry == null ||
        !expiry.isAfter(current) ||
        expiry.isAfter(current.add(const Duration(minutes: 6))) ||
        !_allowsOrigin(base, uri) ||
        uri.userInfo.isNotEmpty ||
        uri.hasFragment ||
        uri.path != '/reportes/compartidos/$laboratoryId/$id' ||
        uri.queryParametersAll.length != 2 ||
        uri.queryParametersAll.values.any((values) => values.length != 1) ||
        !RegExp(r'^\d+$').hasMatch(uri.queryParameters['expires'] ?? '') ||
        !RegExp(
          r'^[a-f0-9]{64}$',
        ).hasMatch(uri.queryParameters['signature'] ?? '')) {
      throw const FormatException(
        'El enlace no pertenece al acceso autorizado',
      );
    }
    final seconds = int.tryParse(uri.queryParameters['expires']!);
    if (seconds == null ||
        (expiry.millisecondsSinceEpoch - seconds * 1000).abs() >= 1000) {
      throw const FormatException('Vencimiento de enlace inválido');
    }
    return ReportShareGrant(
      id: id,
      versionId: version.id,
      uri: uri,
      expiresAt: expiry,
    );
  }

  static bool _allowsOrigin(Uri api, Uri link) {
    if (api.scheme == link.scheme &&
        api.host == link.host &&
        api.port == link.port) {
      return true;
    }
    // Railway and the public LIDIA domain reach the same production service.
    // The API can sign public links on its canonical domain.
    return api.scheme == 'https' &&
        api.host == 'labflow-saas-production.up.railway.app' &&
        api.port == 443 &&
        link.scheme == 'https' &&
        link.host == 'lidiamx.com' &&
        link.port == 443;
  }
}
