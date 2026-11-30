// Run with flutter test. STYLE_FONT_DIRECTORY points to the pinned SDK's material_fonts.
// Uses fictitious in-memory adapters; never connects to Railway.
import 'dart:io';
import 'dart:ui' as ui;
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:labflow_mobile/core/access_profile.dart';
import 'package:labflow_mobile/core/app_theme.dart';
import 'package:labflow_mobile/main.dart';
import 'package:labflow_mobile/services/api_client.dart';
import 'package:labflow_mobile/services/app_controller.dart';
import 'package:labflow_mobile/widgets/lidia_brand.dart';
import '../test/widget_test.dart' as clinical;
import '../test/hu43_owner_test.dart' as owner;
import '../test/widget_network.dart';

void main() {
  testWidgets('render LIDIA native icons and fictitious UI previews', (
    tester,
  ) async {
    final fonts = Platform.environment['STYLE_FONT_DIRECTORY'];
    if (fonts == null) {
      throw StateError(
        'Set STYLE_FONT_DIRECTORY to the SDK material_fonts folder.',
      );
    }
    final loader = FontLoader('Roboto');
    for (final file in [
      'roboto-regular.ttf',
      'roboto-medium.ttf',
      'roboto-bold.ttf',
    ]) {
      loader.addFont(
        Future.value(
          ByteData.sublistView(File('$fonts/$file').readAsBytesSync()),
        ),
      );
    }
    await loader.load();
    final iconLoader = FontLoader('MaterialIcons')
      ..addFont(
        Future.value(
          ByteData.sublistView(
            File('$fonts/materialicons-regular.otf').readAsBytesSync(),
          ),
        ),
      );
    await iconLoader.load();
    final output = Directory('build/style-previews')
      ..createSync(recursive: true);

    await tester.runAsync(() async {
      for (final entry in {
        'mdpi': 48,
        'hdpi': 72,
        'xhdpi': 96,
        'xxhdpi': 144,
        'xxxhdpi': 192,
        'preview': 512,
      }.entries) {
        for (final round in [false, true]) {
          final size = entry.value.toDouble();
          final recorder = ui.PictureRecorder();
          final canvas = Canvas(recorder);
          final paint = Paint()..color = AppTheme.teal;
          if (round) {
            canvas.drawCircle(Offset(size / 2, size / 2), size / 2, paint);
          } else {
            canvas.drawRRect(
              RRect.fromRectAndRadius(
                Rect.fromLTWH(0, 0, size, size),
                Radius.circular(size * 24 / 108),
              ),
              paint,
            );
          }
          canvas.translate(size / 6, size / 6);
          const LidiaMarkPainter().paint(canvas, Size.square(size * 2 / 3));
          final picture = recorder.endRecording();
          final image = await picture.toImage(entry.value, entry.value);
          final bytes = (await image.toByteData(
            format: ui.ImageByteFormat.png,
          ))!.buffer.asUint8List();
          final file = entry.key == 'preview'
              ? File('${output.path}/icono${round ? '-redondo' : ''}.png')
              : File(
                  'android/app/src/main/res/mipmap-${entry.key}/ic_launcher${round ? '_round' : ''}.png',
                );
          await file.writeAsBytes(bytes);
          image.dispose();
          picture.dispose();
        }
      }
    });

    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(412, 915);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final boundary = GlobalKey();
    Future<void> capture(String name) async {
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        final render =
            boundary.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
        final image = await render.toImage();
        final bytes = (await image.toByteData(
          format: ui.ImageByteFormat.png,
        ))!.buffer.asUint8List();
        await File('${output.path}/$name.png').writeAsBytes(bytes);
        image.dispose();
      });
    }

    final store = clinical.MemoryStore();
    final dio = Dio(BaseOptions(baseUrl: 'https://example.test/api/v1'))
      ..httpClientAdapter = clinical.Backend();
    final controller = AppController(
      secureStore: store,
      client: ApiClient(store, dio: dio),
    );
    await tester.runAsync(controller.initialize);
    await tester.pumpWidget(
      RepaintBoundary(
        key: boundary,
        child: LabFlowApp(controller: controller),
      ),
    );
    await capture('login');
    await tester.runAsync(() async {
      await controller.login(email: 'qa@example.test', password: 'ficticia');
      await controller.selectLaboratory('a');
    });
    await pumpNetwork(tester);
    await capture('pacientes');
    await tester.tap(find.text('Órdenes'));
    await pumpNetwork(tester);
    await capture('ordenes');
    await tester.pumpWidget(const SizedBox());
    controller.dispose();

    final ownerStore = owner.OwnerStore();
    final ownerDio = Dio(BaseOptions(baseUrl: 'https://example.test/api/v1'))
      ..httpClientAdapter = owner.OwnerBackend();
    final ownerController = AppController(
      secureStore: ownerStore,
      client: ApiClient(
        ownerStore,
        dio: ownerDio,
        profile: AccessProfile.owner,
      ),
    );
    await tester.runAsync(() async {
      await ownerController.initialize();
      await ownerController.login(
        email: 'owner@example.test',
        password: 'ficticia',
      );
      await ownerController.selectLaboratory('a');
    });
    await tester.pumpWidget(
      RepaintBoundary(
        key: boundary,
        child: LabFlowApp(controller: ownerController),
      ),
    );
    await pumpNetwork(tester);
    await capture('personal');
    await tester.pumpWidget(const SizedBox());
    ownerController.dispose();
    expect(tester.takeException(), isNull);
  });
}
