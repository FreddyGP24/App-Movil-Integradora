import 'dart:io';
import 'package:integration_test/integration_test_driver_extended.dart';
import '../tool/tt04_result.dart';

Future<void> main() async {
  await Directory('build/evidence/tt04/device').create(recursive: true);
  await integrationDriver(
    writeResponseOnFailure: true,
    onScreenshot: (name, image, [args]) async {
      await File('build/evidence/tt04/device/$name.png').writeAsBytes(image);
      return true;
    },
    responseDataCallback: (data) async {
      final summary = Map<String, dynamic>.from(data ?? {})
        ..remove('screenshots');
      final accepted = acceptsTt04DeviceResult(summary);
      await writeResponseData(
        {...summary, 'accepted': accepted},
        destinationDirectory: 'build/evidence/tt04/device',
        testOutputFilename: 'android-result',
      );
      if (!accepted) {
        throw StateError(
          'La aceptación TT-04 está incompleta o falló. No se acredita por el código de salida de Flutter.',
        );
      }
    },
  );
}
