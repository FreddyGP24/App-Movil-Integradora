import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:labflow_mobile/services/api_client.dart';
import 'package:labflow_mobile/services/sample_label_photo.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

class PhotoDecoder extends MobileScannerPlatform {
  BarcodeCapture? capture;
  Object? failure;
  int calls = 0;
  @override
  Future<BarcodeCapture?> analyzeImage(
    String path, {
    List<BarcodeFormat> formats = const [],
  }) async {
    calls++;
    expect(formats, [BarcodeFormat.code128]);
    expect(await File(path).exists(), true);
    if (failure != null) throw failure!;
    return capture;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('plugins.flutter.io/image_picker');
  late Directory directory;
  late File file;
  late MobileScannerPlatform previous;
  late PhotoDecoder decoder;
  String? picked;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('tt07-photo-test-');
    file = await File('${directory.path}/camera.jpg').writeAsBytes([1, 2, 3]);
    picked = file.path;
    previous = MobileScannerPlatform.instance;
    decoder = PhotoDecoder();
    MobileScannerPlatform.instance = decoder;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          expect(call.method, 'pickImage');
          expect(
            call.arguments['source'],
            0,
          ); // camera, never the personal gallery
          return picked;
        });
  });
  tearDown(() async {
    MobileScannerPlatform.instance = previous;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    await directory.delete(recursive: true);
  });
  BarcodeCapture codes(List<Barcode> items) => BarcodeCapture(barcodes: items);
  const reader = DeviceSampleLabelPhotoReader();

  test(
    'foto decodifica localmente un Code128 y elimina el archivo temporal',
    () async {
      decoder.capture = codes([
        Barcode(rawValue: 'M-FICTICIA', format: BarcodeFormat.code128),
      ]);
      expect(await reader.capture(), 'M-FICTICIA');
      expect(await file.exists(), false);
    },
  );
  test('cancelar no analiza ningún archivo', () async {
    picked = null;
    expect(await reader.capture(), isNull);
    expect(decoder.calls, 0);
  });
  test(
    'varias etiquetas se rechazan sin elegir una y se limpia la foto',
    () async {
      decoder.capture = codes([
        Barcode(rawValue: 'M-A', format: BarcodeFormat.code128),
        Barcode(rawValue: 'M-B', format: BarcodeFormat.code128),
      ]);
      await expectLater(reader.capture(), throwsA(isA<ApiException>()));
      expect(await file.exists(), false);
    },
  );
  test('un QR o un código inválido no se usan como identidad', () {
    for (final barcode in [
      Barcode(rawValue: 'M-A', format: BarcodeFormat.qrCode),
      Barcode(rawValue: 'M A', format: BarcodeFormat.code128),
    ]) {
      expect(
        () => DeviceSampleLabelPhotoReader.codeFromCapture(codes([barcode])),
        throwsA(isA<ApiException>()),
      );
    }
  });
  test('error del analizador también limpia la foto', () async {
    decoder.failure = StateError('decoder failed');
    await expectLater(reader.capture(), throwsStateError);
    expect(await file.exists(), false);
  });
}
