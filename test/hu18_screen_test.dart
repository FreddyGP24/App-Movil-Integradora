import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:labflow_mobile/screens/capture_results_screen.dart';
import 'package:labflow_mobile/screens/sample_detail_screen.dart';
import 'package:speech_to_text/speech_to_text.dart';

import 'hu05_test.dart' as auth;
import 'hu15_detail_test.dart' as detail;
import 'hu15_test.dart' as listing;
import 'hu18_draft_test.dart' as draft;
import 'widget_network.dart';

void main() {
  late auth.Harness h;
  late draft.DraftServer server;
  setUp(() async {
    h = auth.Harness();
    await listing.ready(h);
    server = draft.DraftServer();
    h.server.handler = server.handle;
  });

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.pump();
    await tester.scrollUntilVisible(
      finder,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await pumpNetwork(tester);
  }

  Future<void> show(WidgetTester tester, {bool small = false}) async {
    tester.view.physicalSize = small
        ? const Size(360, 640)
        : const Size(800, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) => CaptureResultsScreen(
                    controller: h.controller,
                    target: draft.target,
                  ),
                ),
              ),
              child: const Text('Abrir captura'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir captura'));
    await pumpNetwork(tester);
  }

  Future<void> review(WidgetTester tester) async {
    await tester.enterText(find.byType(TextFormField).first, '80,50');
    await tap(tester, find.byKey(const Key('draft-review')));
  }

  testWidgets('Un campo de texto guarda el dictado en el borrador', (
    tester,
  ) async {
    server.fieldTypes = {
      1: ['texto'],
    };
    server.revision = 1;
    server.values['detail-1:texto-1'] = 'Observación inicial.';
    const channel = MethodChannel('plugin.csdcorp.com/speech_to_text');
    const codec = StandardMethodCodec();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    Future<void> event(String method, String args) async {
      await messenger.handlePlatformMessage(
        channel.name,
        codec.encodeMethodCall(MethodCall(method, args)),
        (_) {},
      );
      await tester.pump();
    }

    Future<void> recognize(String text, int type) => event(
      'textRecognition',
      jsonEncode({
        'resultType': type,
        'alternates': [
          {'recognizedWords': text, 'confidence': 1.0},
        ],
      }),
    );

    await show(tester);
    final photo = find.byKey(const Key('draft-ai'));
    final reviewButton = find.byKey(const Key('draft-review'));
    expect(photo, findsNothing);
    expect(tester.widget<FilledButton>(reviewButton).onPressed, isNull);
    expect(find.textContaining('El borrador está al día'), findsOneWidget);
    await tester.tap(find.byTooltip('Dictar Parámetro texto 1'));
    await tester.pump();
    await event('notifyStatus', 'listening');
    expect(SpeechToText().isListening, isTrue);
    expect(
      calls.singleWhere((call) => call.method == 'listen').arguments,
      containsPair('onDevice', true),
    );
    await recognize('Células', 0);
    expect(SpeechToText().lastRecognizedWords, 'Células');
    final input = tester
        .widget<EditableText>(find.byType(EditableText))
        .controller;
    expect(input.text, 'Observación inicial. Células');
    await recognize('Células íntegras.', 2);
    await event('notifyStatus', 'done');
    expect(input.text, 'Observación inicial. Células íntegras.');
    await tap(tester, reviewButton);
    await tap(tester, find.byKey(const Key('draft-confirm')));
    await tap(tester, find.byKey(const Key('draft-save')));
    expect(server.puts.single.data['resultados'], [
      {
        'detalle_orden_id': 'detail-1',
        'parametro_id': 'texto-1',
        'resultado': {
          'tipo': 'texto',
          'valor': 'Observación inicial. Células íntegras.',
        },
      },
    ]);
    expect(
      h.server.requests.where(
        (request) =>
            request.path.contains('/ia') || request.path.contains('narrativa'),
      ),
      isEmpty,
    );
  });

  testWidgets(
    'Un estudio mixto ofrece dictado sólo en texto y foto para números',
    (tester) async {
      await show(tester);
      expect(find.byKey(const Key('draft-ai')), findsOneWidget);
      expect(find.byTooltip('Dictar Parámetro texto 1'), findsOneWidget);
      expect(find.byTooltip('Dictar Parámetro numero 1'), findsNothing);
      expect(find.byTooltip('Dictar Parámetro seleccion 1'), findsNothing);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Parámetro texto 1'),
        'Resultado escrito a mano',
      );
      await tap(tester, find.byKey(const Key('draft-review')));
      await tap(tester, find.byKey(const Key('draft-confirm')));
      await tap(tester, find.byKey(const Key('draft-save')));
      expect(server.values['detail-1:texto-1'], 'Resultado escrito a mano');
    },
  );

  testWidgets(
    'TT-07 conserva el foco al escribir varios digitos del borrador',
    (tester) async {
      await show(tester);
      final field = find.byType(TextFormField).first;
      await tester.ensureVisible(field);
      await tester.showKeyboard(field);
      tester.testTextInput.enterText('8');
      await tester.pumpAndSettle();
      final editable = find.descendant(
        of: field,
        matching: find.byType(EditableText),
      );
      expect(tester.widget<EditableText>(editable).focusNode.hasFocus, isTrue);
      tester.testTextInput.enterText('81');
      await tester.pumpAndSettle();
      expect(tester.widget<EditableText>(editable).controller.text, '81');
      await tap(tester, find.byKey(const Key('draft-review')));
      await tap(tester, find.byKey(const Key('draft-confirm')));
      await tap(tester, find.byKey(const Key('draft-save')));
      expect(server.values['detail-1:numero-1'], '81');
    },
  );

  testWidgets(
    'HU-18.01–03 formulario y confirmación guardan parcial desde la pantalla',
    (tester) async {
      await show(tester);
      expect(find.text('Paciente ficticio a'), findsOneWidget);
      expect(find.text('Parámetro numero 1 (mg/dL)'), findsOneWidget);
      expect(find.textContaining('Referencia: 70 a 100'), findsOneWidget);
      expect(find.text('Estudio conservado 2'), findsNothing);
      await review(tester);
      await tester.scrollUntilVisible(
        find.byKey(const Key('draft-save')),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('draft-save')))
            .onPressed,
        null,
      );
      await tap(tester, find.byKey(const Key('draft-confirm')));
      await tap(tester, find.byKey(const Key('draft-save')));
      expect(find.text('Borrador guardado. Revisión 1.'), findsOneWidget);
      expect(server.values['detail-1:numero-1'], '80.50');
      expect(server.puts.single.data['resultados'].length, 1);
    },
  );

  testWidgets(
    'HU-18.05 volver o cambiar de muestra pide confirmar y permite continuar',
    (tester) async {
      await show(tester);
      await tester.enterText(find.byType(TextFormField).first, '80');
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('Hay cambios pendientes'), findsOneWidget);
      await tester.tap(find.text('Seguir capturando'));
      await tester.pumpAndSettle();
      expect(find.byType(CaptureResultsScreen), findsOneWidget);
      expect(find.text('80'), findsOneWidget);
      await tap(tester, find.text('Volver para cambiar de muestra'));
      await tester.tap(find.text('Salir'));
      await tester.pumpAndSettle();
      expect(find.text('Abrir captura'), findsOneWidget);
      expect(server.puts, isEmpty);
    },
  );

  testWidgets(
    'HU-18.04 pantalla conserva captura y permite reintento sin duplicar',
    (tester) async {
      await show(tester);
      await review(tester);
      await tap(tester, find.byKey(const Key('draft-confirm')));
      server.loseNextResponse = true;
      await tap(tester, find.byKey(const Key('draft-save')));
      expect(find.text('Reintentar guardado'), findsOneWidget);
      await tap(tester, find.byKey(const Key('draft-save')));
      expect(server.revision, 1);
      expect(server.bodies[0], server.bodies[1]);
    },
  );

  testWidgets(
    'HU-18.05 comparación permite usar cambios web sin sobrescribirlos',
    (tester) async {
      await show(tester);
      await review(tester);
      await tap(tester, find.byKey(const Key('draft-confirm')));
      server.revision = 1;
      server.values['detail-1:numero-1'] = '90';
      await tap(tester, find.byKey(const Key('draft-save')));
      await tap(tester, find.byKey(const Key('draft-compare')));
      expect(find.textContaining('Servidor: 90'), findsOneWidget);
      expect(find.textContaining('Tu captura: 80,50'), findsOneWidget);
      await tester.tap(find.text('Usar borrador del servidor'));
      await pumpNetwork(tester);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('Hay cambios pendientes'), findsNothing);
      expect(server.revision, 1);
    },
  );

  testWidgets(
    'HU-18.01 entrada nativa funciona con HU17 sin metadatos opcionales de acciones',
    (tester) async {
      h.server.handler = (request) {
        if (request.path == '/ordenes/order-a') {
          return Future.value(
            auth.json(detail.detailResponse()..remove('meta')),
          );
        }
        if (request.path == '/ordenes/order-a/muestras') {
          return Future.value(auth.json(detail.samplesResponse()));
        }
        return server.handle(request);
      };
      await tester.pumpWidget(
        MaterialApp(
          home: SampleDetailScreen(
            controller: h.controller,
            orderId: 'order-a',
            sampleId: 'sample-1',
          ),
        ),
      );
      await pumpNetwork(tester);
      await tap(tester, find.byKey(const Key('sample-capture')));
      expect(find.byType(CaptureResultsScreen), findsOneWidget);
      expect(find.text('Paciente ficticio a'), findsOneWidget);
    },
  );

  testWidgets(
    'HU-18 pantalla pequeña permite revisar y corregir sin desbordamientos',
    (tester) async {
      await show(tester, small: true);
      await tester.scrollUntilVisible(
        find.byWidgetPredicate(
          (widget) =>
              widget is TextFormField &&
              widget.key.toString().contains('numero-1'),
        ),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await review(tester);
      await tap(tester, find.text('Modificar valores'));
      expect(find.text('Revisar antes de guardar'), findsNothing);
      expect(tester.takeException(), null);
    },
  );
}
