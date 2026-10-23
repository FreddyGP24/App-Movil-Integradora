import 'package:integration_test/integration_test_driver_extended.dart';

Future<void> main() => integrationDriver(
  writeResponseOnFailure: true,
  responseDataCallback: (data) async {
    await writeResponseData(
      data ?? {},
      destinationDirectory: 'build/evidence/hu06',
      testOutputFilename: 'android-google-exchange-result',
    );
  },
);
