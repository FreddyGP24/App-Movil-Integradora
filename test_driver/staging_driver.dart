import 'dart:io';
import 'package:integration_test/integration_test_driver_extended.dart';

Future<void> main() async {
  await Directory('build/evidence/tt03').create(recursive: true);
  await integrationDriver(
    onScreenshot: (name, image, [args]) async {
      await File('build/evidence/tt03/$name.png').writeAsBytes(image);
      return true;
    },
    responseDataCallback: (data) async {
      final summary = Map<String, dynamic>.from(data ?? {})
        ..remove('screenshots');
      await writeResponseData(
        summary,
        destinationDirectory: 'build/evidence/tt03',
        testOutputFilename: 'android-result',
      );
    },
  );
}
