import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:labflow_mobile/models/order_consultation.dart';
import 'package:labflow_mobile/screens/ai_capture_screen.dart';
import 'package:labflow_mobile/screens/capture_results_screen.dart';
import 'package:labflow_mobile/services/ai_photo.dart';
import 'package:labflow_mobile/services/api_client.dart';

import 'hu05_test.dart' as auth;
import 'hu15_test.dart' as listing;
import 'hu18_draft_test.dart' as draft;
import 'hu21_capture_test.dart' as ai;
import 'widget_network.dart';

class PhotoPicker extends AiPhotoPicker {
  AiPhoto? result;
  ApiException? error;
  Completer<AiPhoto?>? waiting;
  final sources = <ImageSource>[];
  @override
  Future<bool> discardLostSelection() async => false;
  @override
  Future<AiPhoto?> pick(ImageSource source) async {
    sources.add(source);
    if (error != null) throw error!;
    return waiting == null ? result : waiting!.future;
  }
}

void main() {
  late auth.Harness h;
  late ai.AiServer server;
  late PhotoPicker picker;
  late AiPhoto photo;
  setUpAll(() async {
    photo = await ai.fixturePhoto();
    const font = String.fromEnvironment('HU21_SCREENSHOT_FONT');
    if (font.isNotEmpty) {
      final bytes = await File(font).readAsBytes();
      await (FontLoader(
        'HU21Preview',
      )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
    }
  });
  setUp(() async {
    h = auth.Harness();
    await listing.ready(h);
    server = ai.AiServer(photo);
    h.server.handler = server.handle;
    picker = PhotoPicker()..result = photo;
  });
  Future<void> show(WidgetTester tester, {bool manual = false}) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      RepaintBoundary(
        key: const Key('screen-capture'),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            fontFamily:
                const String.fromEnvironment('HU21_SCREENSHOT_FONT').isEmpty
                ? null
                : 'HU21Preview',
          ),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.push<void>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => manual
                        ? CaptureResultsScreen(
                            controller: h.controller,
                            target: draft.target,
                          )
                        : AiCaptureScreen(
                            controller: h.controller,
                            target: draft.target,
                            picker: picker,
                          ),
                  ),
                ),
                child: const Text('Abrir'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir'));
    await pumpNetwork(tester);
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(
      finder,
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(finder);
    await tester.pump();
    await tester.tap(finder);
    await pumpNetwork(tester);
  }

  Future<void> snapshot(WidgetTester tester, String name) async {
    if (const String.fromEnvironment('HU21_SCREENSHOT_FONT').isEmpty) return;
    await tester.pump();
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(const Key('screen-capture')),
    );
    await tester.runAsync(() async {
      final image = await boundary.toImage();
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      await File('build/$name.png').writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
  }

  testWidgets('HU-21.01 cámara o galería canceladas no envían imagen', (
    tester,
  ) async {
    picker.result = null;
    await show(tester);
    expect(find.text('Estudio conservado 1'), findsOneWidget);
    expect(find.textContaining('M-RECIPIENTE-1'), findsOneWidget);
    await tap(tester, find.byKey(const Key('ai-camera')));
    await tap(tester, find.byKey(const Key('ai-gallery')));
    expect(picker.sources, [ImageSource.camera, ImageSource.gallery]);
    expect(server.uploads, isEmpty);
    expect(find.byKey(const Key('ai-send')), findsNothing);
  });
  testWidgets(
    'HU-21.01 vista pequeña prepara foto y exige ambas confirmaciones',
    (tester) async {
      await show(tester);
      await tap(tester, find.byKey(const Key('ai-gallery')));
      await tap(tester, find.byKey(const Key('ai-send')));
      expect(server.uploads, isEmpty);
      await snapshot(tester, 'HU-21-foto');
      await tap(tester, find.byKey(const Key('ai-fictitious')));
      await tap(tester, find.byKey(const Key('ai-upload-identity')));
      await tap(tester, find.byKey(const Key('ai-send')));
      expect(server.uploads, hasLength(1));
      expect(find.text('IA: Pendiente'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'HU-21.03–04 comparación y aceptación guardan desde la pantalla',
    (tester) async {
      await show(tester);
      await tap(tester, find.byKey(const Key('ai-gallery')));
      await tap(tester, find.byKey(const Key('ai-fictitious')));
      await tap(tester, find.byKey(const Key('ai-upload-identity')));
      await tap(tester, find.byKey(const Key('ai-send')));
      server.state = 'completado';
      await tap(tester, find.text('Consultar progreso'));
      await tap(tester, find.byKey(const ValueKey('ai-row-proposal-numero')));
      await snapshot(tester, 'HU-21-revision');
      final accept = find.descendant(
        of: find.byKey(const ValueKey('ai-row-proposal-numero')),
        matching: find.text('Aceptar valor'),
      );
      await tap(tester, accept);
      await tap(tester, find.byKey(const Key('ai-confirm-identity')));
      await tap(tester, find.byKey(const Key('ai-save')));
      expect(server.confirmations, hasLength(1));
      expect(server.drafts.values['detail-1:numero-1'], '80');
      await tap(tester, find.byKey(const Key('ai-saved')));
      expect(find.textContaining('Revisión guardada.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  for (final readings in const [
    {'Glucosa': '92.4', 'Urea': '34.2', 'Creatinina': '0.95'},
    {
      'Glucosa': '96.2',
      'Urea': '31.4',
      'Creatinina': '0.88',
      'Ácido úrico': '5.1',
      'Colesterol total': '184.0',
      'Triglicéridos': '138.5',
    },
  ]) {
    final count = readings.length;
    testWidgets('Panel de $count resultados con parámetros en otro orden', (
      tester,
    ) async {
      final form = draft.draftResponse();
      final study = form['data']['estudios'][0];
      final template = study['parametros'][0] as Map;
      final names = readings.keys.toList();
      study['parametros'] = [
        for (var i = count - 1; i >= 0; i--)
          {
            ...template,
            'id': 'field-$i',
            'nombre': names[i],
            'referencias': [],
          },
      ];
      server.summary = {
        'equipo': {'tipo': 'panel'},
        'avisos': [],
        'requeridos': count,
        'requeridos_detectados': count,
      };
      h.server.handler = (request) {
        if (request.path.endsWith('/borrador')) {
          return Future.value(auth.json(form));
        }
        if (request.path == '/ia/execution-1' && server.state == 'completado') {
          final response = server.response;
          final proposal = response['data']['propuestas'][0] as Map;
          response['data']['propuestas'] = [
            for (var i = 0; i < count; i++)
              {
                ...proposal,
                'id': 'result-$i',
                'parametro_id': 'field-$i',
                'texto_leido': '${names[i]} ${readings[names[i]]} mg/dL',
                'valor_propuesto': readings[names[i]],
              },
          ];
          return Future.value(auth.json(response));
        }
        return server.handle(request);
      };
      await show(tester);
      await tap(tester, find.byKey(const Key('ai-gallery')));
      await tap(tester, find.byKey(const Key('ai-fictitious')));
      await tap(tester, find.byKey(const Key('ai-upload-identity')));
      await tap(tester, find.byKey(const Key('ai-send')));
      server.state = 'completado';
      await tap(tester, find.text('Consultar progreso'));
      await tap(
        tester,
        find.text('Se encontraron $count de $count resultados requeridos.'),
      );
      for (var i = 0; i < count; i++) {
        final card = find.byKey(ValueKey('ai-row-result-$i'));
        await tester.scrollUntilVisible(
          card,
          215,
          scrollable: find.byType(Scrollable).first,
        );
        expect(
          find.descendant(of: card, matching: find.text(names[i])),
          findsOneWidget,
        );
        final input = tester.widget<TextField>(
          find.descendant(of: card, matching: find.byType(TextField)),
        );
        expect(input.controller!.text, readings[names[i]]);
        expect(input.decoration!.suffixText, 'mg/dL');
      }
      expect(server.confirmations, isEmpty);
    });
  }

  testWidgets(
    'Valor revisado muestra 105 µmol/L y el borrador recibe la conversión en mg/dL',
    (tester) async {
      server.numericReading = {
        'texto_leido': 'Creat 105 µmol/L',
        'valor_propuesto': '1.1877828',
        'unidad_leida': 'µmol/L',
      };
      server.summary = {
        'equipo': {'tipo': 'medidor_individual'},
        'avisos': [],
        'requeridos': 1,
        'requeridos_detectados': 1,
        'conversiones': {
          'numero-1': {
            'valor_original': '105',
            'unidad_original': 'µmol/L',
            'unidad_destino': 'mg/dL',
          },
        },
      };
      await show(tester);
      await tap(tester, find.byKey(const Key('ai-gallery')));
      await tap(tester, find.byKey(const Key('ai-fictitious')));
      await tap(tester, find.byKey(const Key('ai-upload-identity')));
      await tap(tester, find.byKey(const Key('ai-send')));
      server.state = 'completado';
      await tap(tester, find.text('Consultar progreso'));
      final row = find.byKey(const ValueKey('ai-row-proposal-numero'));
      await tap(tester, row);
      final input = find.descendant(of: row, matching: find.byType(TextField));
      TextField field() => tester.widget<TextField>(input);
      expect(field().controller!.text, '105');
      expect(field().decoration!.labelText, 'Valor revisado');
      expect(field().decoration!.suffixText, 'µmol/L');
      expect(
        find.text('Si aceptas la lectura, se guardará 1.1877828 mg/dL.'),
        findsOneWidget,
      );
      expect(server.confirmations, isEmpty);
      await snapshot(tester, 'HU-21-lectura-conversion');

      await tap(tester, find.text('Aceptar valor'));
      await tap(tester, find.text('Corregir en mg/dL'));
      expect(field().decoration!.suffixText, 'mg/dL');
      expect(field().controller!.text, '1.1877828');
      expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Pendiente'))
            .selected,
        isTrue,
      );
      await tester.enterText(input, '0,93');
      await tester.pump();
      await tap(tester, find.text('Usar lectura de la foto'));
      expect(field().controller!.text, '105');
      expect(field().decoration!.suffixText, 'µmol/L');
      await tap(tester, find.text('Aceptar valor'));
      await tap(tester, find.byKey(const Key('ai-confirm-identity')));
      await tap(tester, find.byKey(const Key('ai-save')));
      expect(server.confirmations, hasLength(1));
      expect(server.drafts.values['detail-1:numero-1'], '1.1877828');
    },
  );

  testWidgets(
    'CRE con A y C sin propuesta conserva C pendiente y pide verificar la unidad',
    (tester) async {
      final form = draft.draftResponse();
      form['data']['estudios'][0]['parametros'][0]['nombre'] =
          'Creatinina en Sangre';
      h.server.handler = (request) => request.path.endsWith('/borrador')
          ? Future.value(auth.json(form))
          : server.handle(request);
      server.unitlessReading = 'CRE A=0.014 C=0.70';
      server.summary = {
        'equipo': {'tipo': 'medidor_individual'},
        'avisos': ['FALTAN_RESULTADOS'],
        'requeridos': 1,
        'requeridos_detectados': 0,
      };
      await show(tester);
      await tap(tester, find.byKey(const Key('ai-gallery')));
      await tap(tester, find.byKey(const Key('ai-fictitious')));
      await tap(tester, find.byKey(const Key('ai-upload-identity')));
      await tap(tester, find.byKey(const Key('ai-send')));
      server.state = 'completado';
      await tap(tester, find.text('Consultar progreso'));
      await tap(tester, find.byKey(const Key('ai-extraction-summary')));
      expect(find.text('Por verificar: Creatinina en Sangre.'), findsOneWidget);
      final row = find.byKey(const ValueKey('ai-row-proposal-numero'));
      await tap(tester, row);
      final input = find.descendant(
        of: row,
        matching: find.byType(EditableText),
      );
      expect(tester.widget<EditableText>(input).controller.text, '0.70');
      expect(find.text('Lectura: CRE A=0.014 C=0.70'), findsOneWidget);
      expect(find.textContaining('Verifica que C'), findsOneWidget);
      expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Pendiente'))
            .selected,
        isTrue,
      );
      await tap(tester, find.text('Aceptar valor'));
      await tap(tester, find.byKey(const Key('ai-confirm-identity')));
      expect(find.textContaining('verifiqué el marcador C'), findsOneWidget);
      expect(server.confirmations, isEmpty);
      expect(server.drafts.values['detail-1:numero-1'], isNull);
    },
  );

  testWidgets(
    'C=0.70 sin unidad ni sugerencia rellena Valor revisado sin aceptar',
    (tester) async {
      server.unitlessReading = 'C=0.70';
      server.summary = {
        'equipo': {'tipo': 'medidor_individual', 'marca': null, 'modelo': null},
        'avisos': ['FALTAN_RESULTADOS'],
        'requeridos': 1,
        'requeridos_detectados': 0,
      };
      await show(tester);
      await tap(tester, find.byKey(const Key('ai-gallery')));
      await tap(tester, find.byKey(const Key('ai-fictitious')));
      await tap(tester, find.byKey(const Key('ai-upload-identity')));
      await tap(tester, find.byKey(const Key('ai-send')));
      server.state = 'completado';
      await tap(tester, find.text('Consultar progreso'));
      await tap(tester, find.byKey(const Key('ai-extraction-summary')));
      expect(find.text('Por verificar: Parámetro numero 1.'), findsOneWidget);
      expect(find.textContaining('Se encontraron 0 de 1'), findsNothing);
      final row = find.byKey(const ValueKey('ai-row-proposal-numero'));
      await tap(tester, row);
      final input = find.descendant(
        of: row,
        matching: find.byType(EditableText),
      );
      expect(tester.widget<EditableText>(input).controller.text, '0.70');
      expect(find.text('Lectura: C=0.70'), findsOneWidget);
      expect(
        find.textContaining('Verifica el parámetro y la unidad'),
        findsOneWidget,
      );
      expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Pendiente'))
            .selected,
        isTrue,
      );
      expect(server.confirmations, isEmpty);
      expect(server.drafts.values['detail-1:numero-1'], isNull);
      await snapshot(tester, 'HU-21-lectura-sin-unidad');
      await tap(
        tester,
        find.descendant(of: row, matching: find.text('Aceptar valor')),
      );
      expect(server.confirmations, isEmpty);
      await tap(tester, find.byKey(const Key('ai-confirm-identity')));
      await tap(tester, find.byKey(const Key('ai-save')));
      expect(server.confirmations, hasLength(1));
      expect(server.drafts.values['detail-1:numero-1'], '0.70');
    },
  );
  testWidgets(
    'El campo conserva la coma decimal y el borrador cambia al guardar',
    (tester) async {
      server.numberMissing = true;
      server.drafts.revision = 1;
      server.drafts.values['detail-1:numero-1'] = '0.95';
      server.summary = {
        'equipo': {'tipo': 'medidor_individual', 'marca': null, 'modelo': null},
        'avisos': ['FALTAN_RESULTADOS'],
        'requeridos': 1,
        'requeridos_detectados': 0,
        'valores_visibles': {'numero-1': '0,70'},
        'sugerencias_para_revision': {
          'numero-1': {
            'valor': '0.70',
            'unidad': null,
            'parametros': ['numero-1'],
            'contexto': 'marcador_c',
          },
        },
      };
      await show(tester);
      await tap(tester, find.byKey(const Key('ai-gallery')));
      await tap(tester, find.byKey(const Key('ai-fictitious')));
      await tap(tester, find.byKey(const Key('ai-upload-identity')));
      await tap(tester, find.byKey(const Key('ai-send')));
      server.state = 'completado';
      await tap(tester, find.text('Consultar progreso'));
      await tap(tester, find.text('Por verificar: Parámetro numero 1.'));
      final row = find.byKey(const ValueKey('ai-row-proposal-numero'));
      await tap(tester, row);
      final field = find.descendant(
        of: row,
        matching: find.byType(EditableText),
      );
      expect(tester.widget<EditableText>(field).controller.text, '0,70');
      expect(
        find.text('Lectura destacada por verificar en la foto.'),
        findsOneWidget,
      );
      expect(server.confirmations, isEmpty);
      expect(find.text('Borrador actual: 0.95'), findsOneWidget);
      expect(server.drafts.values['detail-1:numero-1'], '0.95');
      await tap(
        tester,
        find.descendant(of: row, matching: find.text('Aceptar valor')),
      );
      await tap(tester, find.byKey(const Key('ai-confirm-identity')));
      await tap(tester, find.byKey(const Key('ai-save')));
      expect(server.confirmations, hasLength(1));
      expect(server.drafts.values['detail-1:numero-1'], '0.70');
      await tap(tester, find.byKey(const Key('ai-manual')));
      expect(find.text('Abrir'), findsOneWidget);
      final saved = await tester.runAsync(
        () => h.controller.labApi.resultsDraft(draft.target),
      );
      expect(saved!.values['detail-1:numero-1'], '0.70');
    },
  );

  testWidgets(
    'Una inicial visible rellena el valor y pide confirmar el analito',
    (tester) async {
      server.numberMissing = true;
      server.summary = {
        'equipo': {'tipo': 'panel', 'marca': null, 'modelo': null},
        'avisos': ['FALTAN_RESULTADOS'],
        'requeridos': 1,
        'requeridos_detectados': 0,
        'sugerencias_por_etiqueta': {
          'numero-1': {
            'valor': '0.70',
            'unidad': 'mg/dL',
            'parametros': ['numero-1'],
            'etiqueta': 'C.',
          },
        },
      };
      await show(tester);
      await tap(tester, find.byKey(const Key('ai-gallery')));
      await tap(tester, find.byKey(const Key('ai-fictitious')));
      await tap(tester, find.byKey(const Key('ai-upload-identity')));
      await tap(tester, find.byKey(const Key('ai-send')));
      server.state = 'completado';
      await tap(tester, find.text('Consultar progreso'));
      final row = find.byKey(const ValueKey('ai-row-proposal-numero'));
      await tap(tester, row);

      final field = find.descendant(
        of: row,
        matching: find.byType(EditableText),
      );
      expect(tester.widget<EditableText>(field).controller.text, '0.70');
      expect(find.textContaining('Etiqueta parcial «C.»'), findsOneWidget);
      expect(server.confirmations, isEmpty);
      expect(server.drafts.values['detail-1:numero-1'], isNull);
    },
  );

  testWidgets('HU-21.02 permiso denegado mantiene salida a captura manual', (
    tester,
  ) async {
    picker.error = ApiException('Permiso de cámara denegado.');
    await show(tester);
    await tap(tester, find.byKey(const Key('ai-camera')));
    expect(find.text('Permiso de cámara denegado.'), findsOneWidget);
    await tap(tester, find.byKey(const Key('ai-manual')));
    expect(find.text('Abrir'), findsOneWidget);
    expect(server.uploads, isEmpty);
  });

  for (final otherStudy in [false, true]) {
    testWidgets(
      'HU-21 muestra los avisos de extracción (otro estudio: $otherStudy)',
      (tester) async {
        server.numberMissing = true;
        server.summary = {
          'equipo': {
            'tipo': 'analizador_individual',
            'marca': null,
            'modelo': 'HumaLyzer Primus',
          },
          'avisos': [if (otherStudy) 'NO_CORRESPONDE', 'FALTAN_RESULTADOS'],
          'requeridos': 1,
          'requeridos_detectados': 0,
        };
        await show(tester);
        await tap(tester, find.byKey(const Key('ai-gallery')));
        await tap(tester, find.byKey(const Key('ai-fictitious')));
        await tap(tester, find.byKey(const Key('ai-upload-identity')));
        await tap(tester, find.byKey(const Key('ai-send')));
        server.state = 'completado';
        await tap(tester, find.text('Consultar progreso'));
        await tester.ensureVisible(
          find.byKey(const Key('ai-extraction-summary')),
        );
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Equipo detectado: HumaLyzer Primus'),
          findsOneWidget,
        );
        expect(
          find.textContaining('Se encontraron 0 de 1 resultados requeridos.'),
          findsOneWidget,
        );
        expect(
          find.textContaining('Faltan: Parámetro numero 1.'),
          findsOneWidget,
        );
        expect(
          find.textContaining('no corresponden al estudio seleccionado'),
          otherStudy ? findsOneWidget : findsNothing,
        );
        expect(server.confirmations, isEmpty);
      },
    );
  }
  testWidgets(
    'HU-21.05 cambiar muestra durante selección ignora la foto anterior',
    (tester) async {
      picker.waiting = Completer();
      await tester.pumpWidget(
        MaterialApp(
          home: AiCaptureScreen(
            controller: h.controller,
            target: draft.target,
            picker: picker,
          ),
        ),
      );
      await pumpNetwork(tester);
      await tester.scrollUntilVisible(
        find.byKey(const Key('ai-gallery')),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(const Key('ai-gallery')));
      await tester.pump();
      final other = OrderWorkTarget(
        laboratoryId: 'a',
        orderId: 'order-a',
        patientId: 'patient-a',
        sampleId: 'sample-2',
        sampleCode: 'M-RECIPIENTE-2',
        detailIds: ['detail-2'],
      );
      await tester.pumpWidget(
        MaterialApp(
          home: AiCaptureScreen(
            controller: h.controller,
            target: other,
            picker: picker,
          ),
        ),
      );
      await pumpNetwork(tester);
      picker.waiting!.complete(photo);
      await pumpNetwork(tester);
      expect(find.text('Estudio conservado 2'), findsOneWidget);
      expect(find.byKey(const Key('ai-send')), findsNothing);
      expect(server.uploads, isEmpty);
    },
  );
  testWidgets('HU-21.01 entrada respeta captura manual pendiente', (
    tester,
  ) async {
    await show(tester, manual: true);
    expect(
      tester
          .widget<OutlinedButton>(find.byKey(const Key('draft-ai')))
          .onPressed,
      isNotNull,
    );
    await tester.enterText(find.byType(TextFormField).first, '90');
    await tester.pump();
    expect(
      tester
          .widget<OutlinedButton>(find.byKey(const Key('draft-ai')))
          .onPressed,
      isNull,
    );
    expect(
      find.textContaining('Guarda o resuelve tu captura manual'),
      findsOneWidget,
    );
  });
}
