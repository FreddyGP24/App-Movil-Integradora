import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:labflow_mobile/main.dart';
import 'package:labflow_mobile/models/order_consultation.dart';
import 'package:labflow_mobile/screens/sample_detail_screen.dart';
import 'package:labflow_mobile/screens/sample_scanner_screen.dart';
import 'package:labflow_mobile/services/sample_label_photo.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import 'hu05_test.dart' as auth;
import 'hu15_detail_test.dart' as detail;
import 'hu16_lookup_test.dart' as lookup;
import 'widget_network.dart';

class FakeScannerPlatform extends MobileScannerPlatform {
  final captures = StreamController<BarcodeCapture>.broadcast();
  final calls = <String>[];
  final starts = <StartOptions>[];
  final focusPoints = <Offset>[];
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
  Future<void> setFocusPoint(Offset position) async {
    focusPoints.add(position);
  }

  @override
  Future<void> dispose() async {
    calls.add('dispose');
    running = false;
  }

  @override
  Widget buildCameraView() => const ColoredBox(color: Colors.black);
  void read(String code, {BarcodeFormat format = BarcodeFormat.code128}) =>
      captures.add(
        BarcodeCapture(
          barcodes: [Barcode(rawValue: code, format: format)],
        ),
      );
}

Future<void> tap(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.ensureVisible(finder);
  await tester.tap(finder);
}

class FakeLabelPhotoReader implements SampleLabelPhotoReader {
  final result = Completer<String?>();
  int calls = 0;
  @override
  Future<String?> capture() {
    calls++;
    return result.future;
  }
}

void main() {
  late MobileScannerPlatform previousPlatform;
  late FakeScannerPlatform camera;
  late auth.Harness h;
  setUp(() async {
    previousPlatform = MobileScannerPlatform.instance;
    camera = FakeScannerPlatform();
    MobileScannerPlatform.instance = camera;
    MobileScannerController.resetPlatformSessionOwner();
    h = auth.Harness();
    await lookup.ready(h);
  });
  tearDown(() async {
    await camera.captures.close();
    MobileScannerController.resetPlatformSessionOwner();
    MobileScannerPlatform.instance = previousPlatform;
  });

  Future<void> show(
    WidgetTester tester, {
    bool start = false,
    OrderWorkTarget? target,
    SampleLabelPhotoReader photoReader = const DeviceSampleLabelPhotoReader(),
  }) async {
    tester.view.physicalSize = const Size(800, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: FilledButton(
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) => SampleScannerScreen(
                    controller: h.controller,
                    expectedTarget: target,
                    photoReader: photoReader,
                  ),
                ),
              ),
              child: const Text('Abrir lector'),
            ),
          ),
        ),
      ),
    );
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    });
    await tester.tap(find.text('Abrir lector'));
    await tester.pumpAndSettle();
    if (start) {
      await tap(tester, find.byKey(const Key('start-sample-camera')));
      await tester.pumpAndSettle();
    }
  }

  Future<void> manual(
    WidgetTester tester, [
    String code = 'M-RECIPIENTE-1',
  ]) async {
    await tester.enterText(find.byKey(const Key('sample-code-input')), code);
    await tap(tester, find.byKey(const Key('lookup-sample-code')));
    await pumpNetwork(tester);
  }

  testWidgets(
    'HU-16 campo manual e identidad caben en pantalla pequeña con teclado',
    (tester) async {
      await show(tester);
      tester.view.physicalSize = const Size(360, 640);
      await tester.pumpAndSettle();
      await manual(tester);
      await tester.ensureVisible(
        find.byKey(const Key('confirm-sample-identity')),
      );
      expect(find.byKey(const Key('sample-identity')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('HU-16.02 explica permiso y permite búsqueda sin abrir cámara', (
    tester,
  ) async {
    await show(tester);
    expect(find.textContaining('sin conceder acceso'), findsOneWidget);
    expect(camera.starts, isEmpty);
    await manual(tester);
    expect(camera.starts, isEmpty);
    expect(find.byKey(const Key('sample-identity')), findsOneWidget);
    expect(find.text('Paciente ficticio a'), findsOneWidget);
    expect(find.text('Paciente: PAC-000001'), findsOneWidget);
    expect(find.text('Orden: ORD-000001'), findsOneWidget);
    expect(find.text('Glucosa conservada'), findsOneWidget);
    expect(find.text('Hemograma conservado'), findsNothing);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('open-resolved-sample')))
          .onPressed,
      isNull,
    );
  });

  testWidgets('TT-07 foto pausa cámara y exige confirmar identidad', (
    tester,
  ) async {
    final photo = FakeLabelPhotoReader();
    await show(tester, start: true, photoReader: photo);
    await tap(tester, find.byKey(const Key('capture-sample-photo')));
    await tester.pumpAndSettle();
    expect(camera.running, false);
    expect(photo.calls, 1);
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('sample-code-input')))
          .enabled,
      false,
    );
    photo.result.complete('M-RECIPIENTE-1');
    await pumpNetwork(tester);
    expect(find.byKey(const Key('sample-identity')), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('open-resolved-sample')))
          .onPressed,
      isNull,
    );
    expect(camera.running, false);
    await tester.runAsync(h.controller.logout);
    await tester.pumpAndSettle();
  });

  testWidgets('TT-07 cancelar foto no consulta ni deja bloqueado el lector', (
    tester,
  ) async {
    final photo = FakeLabelPhotoReader();
    await show(tester, photoReader: photo);
    await tap(tester, find.byKey(const Key('capture-sample-photo')));
    await tester.pumpAndSettle();
    final before = h.server.requests
        .where((r) => r.path == '/muestras/resolver')
        .length;
    photo.result.complete(null);
    await pumpNetwork(tester);
    expect(
      h.server.requests.where((r) => r.path == '/muestras/resolver').length,
      before,
    );
    expect(
      tester
          .widget<OutlinedButton>(find.byKey(const Key('capture-sample-photo')))
          .onPressed,
      isNotNull,
    );
    expect(find.byKey(const Key('sample-identity')), findsNothing);
    await tester.runAsync(h.controller.logout);
    await tester.pumpAndSettle();
  });

  for (final changedTenant in [false, true]) {
    testWidgets(
      'TT-07 descarta foto con contexto revocado o cambiado ($changedTenant)',
      (tester) async {
        final photo = FakeLabelPhotoReader();
        await show(tester, photoReader: photo);
        await tap(tester, find.byKey(const Key('capture-sample-photo')));
        await tester.pumpAndSettle();
        if (changedTenant) {
          await tester.runAsync(() => h.controller.selectLaboratory('b'));
        } else {
          final handler = h.server.handler;
          h.server.handler = (request) => request.path == '/auth/me'
              ? Future.value(auth.json({'message': 'Sesión revocada'}, 401))
              : handler?.call(request);
        }
        final before = h.server.requests
            .where((r) => r.path == '/muestras/resolver')
            .length;
        photo.result.complete('M-RECIPIENTE-1');
        await pumpNetwork(tester);
        expect(
          h.server.requests.where((r) => r.path == '/muestras/resolver').length,
          before,
        );
        expect(find.byKey(const Key('sample-identity')), findsNothing);
        await tester.runAsync(h.controller.logout);
        await tester.pumpAndSettle();
      },
    );
  }

  testWidgets(
    'TT-07 tocar las barras solicita enfoque sin resolver otra muestra',
    (tester) async {
      await show(tester, start: true);
      await tester.tap(find.byType(MobileScanner));
      await tester.pumpAndSettle();
      expect(camera.focusPoints, hasLength(1));
      expect(camera.focusPoints.single.dx, inInclusiveRange(0, 1));
      expect(camera.focusPoints.single.dy, inInclusiveRange(0, 1));
      expect(camera.starts.single.cameraResolution, const Size(1920, 1080));
      expect(camera.running, isTrue);
      expect(find.byKey(const Key('sample-identity')), findsNothing);
    },
  );

  testWidgets('HU-16.01 Code 128 libera cámara y permite salir y reabrir', (
    tester,
  ) async {
    await show(tester, start: true);
    expect(camera.running, isTrue);
    expect(camera.starts.single.formats, [BarcodeFormat.code128]);
    expect(camera.starts.single.returnImage, false);
    camera.read('QR-IGNORADO', format: BarcodeFormat.qrCode);
    await tester.pumpAndSettle();
    expect(camera.running, true);
    camera.read('M-RECIPIENTE-1');
    await pumpNetwork(tester);
    expect(find.byKey(const Key('sample-identity')), findsOneWidget);
    expect(camera.running, false);
    await tap(tester, find.text('Escanear otra etiqueta'));
    await tester.pumpAndSettle();
    expect(camera.running, true);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(camera.running, false);
    expect(camera.calls.last, 'dispose');
    await tester.tap(find.text('Abrir lector'));
    await tester.pumpAndSettle();
    await tap(tester, find.text('Usar cámara'));
    await tester.pumpAndSettle();
    const compactLabel = '827304619524';
    camera.read(compactLabel);
    await pumpNetwork(tester);
    expect(find.byKey(const Key('sample-identity')), findsOneWidget);
    expect(
      h.server.requests
          .lastWhere((request) => request.path == '/muestras/resolver')
          .queryParameters['codigo'],
      compactLabel,
    );
  });

  testWidgets('HU-16.01 pausa en segundo plano y al cubrir la ruta', (
    tester,
  ) async {
    await show(tester, start: true);
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
      await tester.pumpAndSettle();
      expect(camera.running, false);
    }
    for (final state in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
      await tester.pumpAndSettle();
    }
    await tester.pumpAndSettle();
    expect(camera.running, true);
    final nav = Navigator.of(tester.element(find.byType(SampleScannerScreen)));
    unawaited(
      nav.push<void>(
        MaterialPageRoute(
          builder: (_) =>
              Scaffold(appBar: AppBar(title: const Text('Otra pantalla'))),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(camera.running, false);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(camera.running, true);
  });

  testWidgets(
    'HU-16.01 cerrar durante permiso pendiente serializa la reapertura',
    (tester) async {
      camera.pendingStart = Completer<void>();
      await show(tester, start: true);
      expect(camera.calls, ['start']);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Abrir lector'));
      await tester.pumpAndSettle();
      await tap(tester, find.text('Usar cámara'));
      await tester.pumpAndSettle();
      expect(camera.calls, ['start']);
      camera.pendingStart!.complete();
      await tester.pumpAndSettle();
      expect(camera.calls, ['start', 'stop', 'dispose', 'start']);
      expect(camera.running, true);
    },
  );

  testWidgets('HU-16.02 permiso denegado mantiene campo manual y reintento', (
    tester,
  ) async {
    camera.startError = const MobileScannerException(
      errorCode: MobileScannerErrorCode.permissionDenied,
    );
    await show(tester, start: true);
    expect(find.textContaining('No se concedió el permiso'), findsOneWidget);
    expect(camera.running, false);
    await manual(tester);
    expect(find.byKey(const Key('sample-identity')), findsOneWidget);
    camera.startError = null;
    await tap(tester, find.text('Reintentar cámara'));
    await tester.pumpAndSettle();
    expect(camera.running, true);
    expect(find.byKey(const Key('sample-identity')), findsNothing);
  });

  testWidgets('HU-16.05 lecturas repetidas generan una consulta e identidad', (
    tester,
  ) async {
    final gate = Completer<ResponseBody>();
    h.server.handler = (r) =>
        r.path == '/muestras/resolver' ? gate.future : detail.detailHandler(r);
    await show(tester, start: true);
    for (var i = 0; i < 10; i++) {
      camera.read('M-RECIPIENTE-1');
    }
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 20));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
    }
    expect(
      h.server.requests.where((r) => r.path == '/muestras/resolver'),
      hasLength(1),
    );
    expect(camera.running, false);
    gate.complete(auth.json(lookup.resolved()));
    await pumpNetwork(tester);
    camera.read('M-RECIPIENTE-1');
    await tester.pumpAndSettle();
    expect(
      h.server.requests.where((r) => r.path == '/muestras/resolver'),
      hasLength(1),
    );
    expect(find.byKey(const Key('sample-identity')), findsOneWidget);
  });

  testWidgets(
    'HU-16.04 exige confirmación, revalida y abre una sola pantalla',
    (tester) async {
      await show(tester);
      await manual(tester);
      await tap(tester, find.byKey(const Key('confirm-sample-identity')));
      await tester.pumpAndSettle();
      await tap(tester, find.byKey(const Key('open-resolved-sample')));
      await tester.tap(find.byKey(const Key('open-resolved-sample')));
      await pumpNetwork(tester);
      expect(find.byType(SampleDetailScreen), findsOneWidget);
      expect(find.text('Detalle de la muestra'), findsOneWidget);
      expect(
        h.server.requests.where((r) => r.path == '/muestras/resolver'),
        hasLength(1),
      );
    },
  );

  testWidgets('HU-16.04 revalidar otra identidad exige buscar otra vez', (
    tester,
  ) async {
    await show(tester);
    await manual(tester);
    await tap(tester, find.byKey(const Key('confirm-sample-identity')));
    await tester.pumpAndSettle();
    h.server.handler = (request) {
      if (request.path == '/ordenes/order-a') {
        final body = detail.detailResponse();
        body['data']['paciente']['nombre_completo'] = 'Nombre actualizado';
        return Future.value(auth.json(body));
      }
      if (request.path == '/ordenes/order-a/muestras') {
        final body = detail.samplesResponse();
        body['data']['orden']['paciente']['nombre_completo'] =
            'Nombre actualizado';
        for (final sample in body['data']['muestras']) {
          sample['paciente']['nombre_completo'] = 'Nombre actualizado';
        }
        return Future.value(auth.json(body));
      }
      return lookup.lookupHandler(request);
    };
    await tap(tester, find.byKey(const Key('open-resolved-sample')));
    await pumpNetwork(tester);
    expect(find.byType(SampleDetailScreen), findsNothing);
    expect(find.byKey(const Key('sample-identity')), findsNothing);
    expect(find.textContaining('La muestra cambió'), findsOneWidget);
  });

  testWidgets('HU-16.04 cambiar el campo descarta la identidad confirmada', (
    tester,
  ) async {
    await show(tester);
    await manual(tester);
    await tester.enterText(find.byKey(const Key('sample-code-input')), 'OTRA');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('sample-identity')), findsNothing);
  });

  testWidgets(
    'HU-16.05 código inválido y ajeno permiten corregir o reintentar',
    (tester) async {
      await show(tester);
      await manual(tester, ' X ');
      expect(find.textContaining('Escribe el código completo'), findsOneWidget);
      expect(
        h.server.requests.where((r) => r.path == '/muestras/resolver'),
        isEmpty,
      );
      h.server.handler = (r) => r.path == '/muestras/resolver'
          ? Future.value(
              auth.json({
                'error': {'codigo': 'NO_ENCONTRADO'},
              }, 404),
            )
          : detail.detailHandler(r);
      await manual(tester, 'AJENA');
      expect(find.textContaining('No se encontró esa muestra'), findsOneWidget);
      expect(find.byKey(const Key('sample-identity')), findsNothing);
      h.server.handler = lookup.lookupHandler;
      await manual(tester);
      expect(find.byKey(const Key('sample-identity')), findsOneWidget);
    },
  );

  testWidgets('HU-16.03 fallo de red conserva código y permite reintentar', (
    tester,
  ) async {
    h.server.handler = (r) => r.path == '/muestras/resolver'
        ? Future.error(
            DioException(
              requestOptions: r,
              type: DioExceptionType.connectionError,
            ),
          )
        : detail.detailHandler(r);
    await show(tester);
    await manual(tester);
    expect(find.byKey(const Key('sample-identity')), findsNothing);
    expect(find.byKey(const Key('sample-lookup-error')), findsOneWidget);
    h.server.handler = lookup.lookupHandler;
    await tap(tester, find.text('Reintentar búsqueda'));
    await pumpNetwork(tester);
    expect(find.byKey(const Key('sample-identity')), findsOneWidget);
  });

  testWidgets(
    'HU-16.04 revocar vigencia durante confirmación bloquea navegación',
    (tester) async {
      await show(tester);
      await manual(tester);
      await tap(tester, find.byKey(const Key('confirm-sample-identity')));
      await tester.pumpAndSettle();
      h.server.handler = (r) {
        if (r.path == '/ordenes/order-a/muestras') {
          final body = detail.samplesResponse();
          body['data']['muestras'][0]['vigente'] = false;
          body['data']['muestras'][0]['estado'] = 'rechazada';
          return Future.value(auth.json(body));
        }
        return detail.detailHandler(r);
      };
      await tap(tester, find.byKey(const Key('open-resolved-sample')));
      await pumpNetwork(tester);
      expect(find.byType(SampleDetailScreen), findsNothing);
      expect(find.byKey(const Key('sample-identity')), findsNothing);
      expect(find.textContaining('rechazada'), findsOneWidget);
    },
  );

  testWidgets(
    'HU-16.05 desde recipiente no acepta etiqueta de otro recipiente',
    (tester) async {
      final target = (await tester.runAsync(
        () => h.controller.labApi.sampleConsultation(
          'order-a',
          'sample-2',
          laboratoryId: 'a',
        ),
      ))!.target;
      await show(tester, target: target);
      await manual(tester);
      expect(find.byKey(const Key('sample-identity')), findsNothing);
      expect(
        find.textContaining('no corresponde al paciente y recipiente'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'HU-16.03 cambio de laboratorio elimina datos y respuesta tardía',
    (tester) async {
      final gate = Completer<ResponseBody>();
      h.server.handler = (r) => r.path == '/muestras/resolver'
          ? gate.future
          : detail.detailHandler(r);
      await show(tester, start: true);
      camera.read('M-RECIPIENTE-1');
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.runAsync(() => h.controller.selectLaboratory('b'));
      gate.complete(auth.json(lookup.resolved()));
      await pumpNetwork(tester);
      expect(find.byKey(const Key('sample-identity')), findsNothing);
      expect(find.byKey(const Key('scanned-sample-code')), findsNothing);
      expect(
        find.textContaining('El laboratorio o la sesión cambió'),
        findsOneWidget,
      );
      expect(camera.running, false);
    },
  );

  testWidgets('HU-16 acceso desde Órdenes y cierre al terminar sesión', (
    tester,
  ) async {
    await tester.pumpWidget(LabFlowApp(controller: h.controller));
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    });
    await pumpNetwork(tester);
    await tester.tap(find.text('Órdenes').last);
    await pumpNetwork(tester);
    await tap(tester, find.byKey(const Key('open-sample-scanner')));
    await tester.pumpAndSettle();
    await tap(tester, find.text('Usar cámara'));
    await tester.pumpAndSettle();
    expect(camera.running, true);
    await tester.runAsync(h.controller.logout);
    await pumpNetwork(tester);
    expect(find.byType(SampleScannerScreen), findsNothing);
    expect(camera.running, false);
    expect(find.text('Iniciar sesión'), findsOneWidget);
  });
}
