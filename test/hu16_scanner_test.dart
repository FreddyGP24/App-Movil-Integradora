import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:labflow_mobile/main.dart';
import 'package:labflow_mobile/screens/sample_scanner_screen.dart';
import 'package:labflow_mobile/services/api_client.dart';
import 'package:labflow_mobile/services/app_controller.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import 'widget_network.dart';
import 'widget_test.dart' show Backend, MemoryStore;

class FakeScannerPlatform extends MobileScannerPlatform {
  final captures = StreamController<BarcodeCapture>.broadcast();
  final calls = <String>[];
  final starts = <StartOptions>[];
  Completer<void>? pendingStart;
  MobileScannerException? startError;
  bool running = false;

  @override
  Stream<BarcodeCapture> get barcodesStream => captures.stream;
  @override
  Stream<TorchState> get torchStateStream => const Stream.empty();
  @override
  Stream<double> get zoomScaleStateStream => const Stream.empty();

  @override
  Future<MobileScannerViewAttributes> start(StartOptions options) async {
    calls.add('start');
    starts.add(options);
    await pendingStart?.future;
    if (startError != null) throw startError!;
    running = true;
    return const MobileScannerViewAttributes(
      cameraDirection: CameraFacing.back,
      currentTorchMode: TorchState.off,
      size: Size(640, 480),
      numberOfCameras: 1,
    );
  }

  @override
  Future<void> stop() async {
    calls.add('stop');
    running = false;
  }

  @override
  Future<void> dispose() async {
    calls.add('dispose');
    running = false;
  }

  @override
  Widget buildCameraView() => const ColoredBox(color: Colors.black);

  void read(String code, {BarcodeFormat format = BarcodeFormat.code128}) {
    captures.add(
      BarcodeCapture(
        barcodes: [Barcode(rawValue: code, format: format)],
      ),
    );
  }
}

Widget scannerHarness() => MaterialApp(
  home: Builder(
    builder: (context) => Scaffold(
      body: Center(
        child: FilledButton(
          onPressed: () => Navigator.of(context).push<void>(
            MaterialPageRoute(builder: (_) => const SampleScannerScreen()),
          ),
          child: const Text('Abrir lector'),
        ),
      ),
    ),
  ),
);

void main() {
  late MobileScannerPlatform previousPlatform;
  late FakeScannerPlatform camera;

  setUp(() {
    previousPlatform = MobileScannerPlatform.instance;
    camera = FakeScannerPlatform();
    MobileScannerPlatform.instance = camera;
    MobileScannerController.resetPlatformSessionOwner();
  });

  tearDown(() async {
    await camera.captures.close();
    MobileScannerController.resetPlatformSessionOwner();
    MobileScannerPlatform.instance = previousPlatform;
  });

  testWidgets('HU-16.01 lee Code 128, libera al salir y vuelve a leer', (
    tester,
  ) async {
    await tester.pumpWidget(scannerHarness());
    expect(camera.starts, isEmpty);
    await tester.tap(find.text('Abrir lector'));
    await tester.pumpAndSettle();
    expect(camera.running, isTrue);
    expect(camera.starts.single.formats, [BarcodeFormat.code128]);
    expect(camera.starts.single.cameraDirection, CameraFacing.back);
    expect(camera.starts.single.returnImage, isFalse);

    camera.read('QR-IGNORADO', format: BarcodeFormat.qrCode);
    camera.read('');
    await tester.pumpAndSettle();
    expect(find.text('Código leído'), findsNothing);
    expect(camera.running, isTrue);

    camera.read('MUESTRA-FICTICIA-001');
    await tester.pumpAndSettle();
    expect(find.text('MUESTRA-FICTICIA-001'), findsOneWidget);
    expect(camera.running, isFalse);

    await tester.tap(find.text('Escanear otra etiqueta'));
    await tester.pumpAndSettle();
    expect(camera.running, isTrue);
    expect(find.text('MUESTRA-FICTICIA-001'), findsNothing);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(camera.running, isFalse);
    expect(camera.calls.last, 'dispose');
    await tester.tap(find.text('Abrir lector'));
    await tester.pumpAndSettle();
    camera.read('MUESTRA-FICTICIA-002');
    await tester.pumpAndSettle();
    expect(find.text('MUESTRA-FICTICIA-002'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    expect(camera.calls.where((call) => call == 'dispose'), hasLength(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('HU-16.01 pausa en segundo plano y con otra ruta encima', (
    tester,
  ) async {
    await tester.pumpWidget(scannerHarness());
    await tester.tap(find.text('Abrir lector'));
    await tester.pumpAndSettle();
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
      await tester.pumpAndSettle();
      expect(camera.running, isFalse);
    }
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(camera.running, isTrue);

    final navigator = Navigator.of(
      tester.element(find.byType(SampleScannerScreen)),
    );
    unawaited(
      navigator.push<void>(
        MaterialPageRoute(
          builder: (_) =>
              Scaffold(appBar: AppBar(title: const Text('Otra pantalla'))),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(camera.running, isFalse);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(camera.running, isTrue);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    expect(camera.running, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('HU-16.01 salir durante apertura termina antes de reabrir', (
    tester,
  ) async {
    camera.pendingStart = Completer<void>();
    await tester.pumpWidget(scannerHarness());
    await tester.tap(find.text('Abrir lector'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(camera.calls, ['start']);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Abrir lector'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(camera.calls, ['start']);

    camera.pendingStart!.complete();
    await tester.pumpAndSettle();
    expect(camera.calls, ['start', 'stop', 'dispose', 'start']);
    expect(camera.running, isTrue);
    camera.read('MUESTRA-FICTICIA-003');
    await tester.pumpAndSettle();
    expect(find.text('MUESTRA-FICTICIA-003'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('HU-16.01 error de cámara permite salir y reintentar', (
    tester,
  ) async {
    camera.startError = const MobileScannerException(
      errorCode: MobileScannerErrorCode.permissionDenied,
    );
    await tester.pumpWidget(scannerHarness());
    await tester.tap(find.text('Abrir lector'));
    await tester.pumpAndSettle();
    expect(find.text('No se concedió el permiso de cámara.'), findsOneWidget);
    expect(camera.running, isFalse);
    camera.startError = null;
    await tester.tap(find.text('Reintentar cámara'));
    await tester.pumpAndSettle();
    expect(camera.running, isTrue);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(camera.calls.last, 'dispose');
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('HU-16.01 acceso desde Órdenes y cierre por fin de sesión', (
    tester,
  ) async {
    final store = MemoryStore();
    final backend = Backend();
    final dio = Dio(BaseOptions(baseUrl: 'https://example.test/api/v1'))
      ..httpClientAdapter = backend;
    final controller = AppController(
      secureStore: store,
      client: ApiClient(store, dio: dio),
    );
    await tester.runAsync(() async {
      await controller.initialize();
      await controller.login(email: 'qa@example.test', password: 'ficticia');
      await controller.selectLaboratory('a');
    });
    await tester.pumpWidget(LabFlowApp(controller: controller));
    await pumpNetwork(tester);
    expect(camera.starts, isEmpty);
    await tester.tap(find.text('Órdenes').last);
    await pumpNetwork(tester);
    await tester.tap(find.byKey(const Key('open-sample-scanner')));
    await tester.pumpAndSettle();
    expect(camera.running, isTrue);
    expect(find.text('Laboratorio activo: Laboratorio A'), findsOneWidget);
    await tester.runAsync(controller.logout);
    await pumpNetwork(tester);
    expect(find.byType(SampleScannerScreen), findsNothing);
    expect(camera.running, isFalse);
    expect(camera.calls.last, 'dispose');
    expect(find.text('Iniciar sesión'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    controller.dispose();
    expect(tester.takeException(), isNull);
  });
}
