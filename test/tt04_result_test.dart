import 'package:flutter_test/flutter_test.dart';
import '../tool/tt04_result.dart';

void main() {
  Map<String, dynamic> completed() => {
    'task': 'TT-04.04',
    'logout': true,
    'secure_token_removed': true,
    'revoked_token_http': 401,
    'results': [
      {'laboratorio': 'A', 'consulta_propia': 200, 'consulta_ajena': 404},
      {'laboratorio': 'B', 'consulta_propia': 200, 'consulta_ajena': 404},
    ],
  };
  test(
    'TT-04 rejects an empty result even when flutter drive returns zero',
    () {
      expect(acceptsTt04DeviceResult({}), false);
    },
  );
  test('TT-04 requires both labs and confirmed revocation', () {
    expect(acceptsTt04DeviceResult(completed()), true);
    expect(
      acceptsTt04DeviceResult(completed()..['revoked_token_http'] = 200),
      false,
    );
    final partial = completed();
    (partial['results'] as List).removeLast();
    expect(acceptsTt04DeviceResult(partial), false);
  });
}
