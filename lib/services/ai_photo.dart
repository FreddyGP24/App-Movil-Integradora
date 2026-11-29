import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import 'api_client.dart';

class AiPhoto {
  AiPhoto(this.bytes, this.width, this.height);
  final Uint8List bytes;
  final int width, height;
  static const maxBytes = 5 * 1024 * 1024;
  ui.Rect get bounds =>
      ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble());

  static Future<AiPhoto> decode(Uint8List bytes) async {
    final png =
        bytes.length >= 8 &&
        bytes[0] == 137 &&
        bytes[1] == 80 &&
        bytes[2] == 78 &&
        bytes[3] == 71;
    final jpeg =
        bytes.length >= 3 &&
        bytes[0] == 255 &&
        bytes[1] == 216 &&
        bytes[2] == 255;
    if (bytes.length > maxBytes || (!png && !jpeg)) {
      throw ApiException('Elige una imagen JPEG o PNG de hasta 5 MiB.');
    }
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    ui.ImageDescriptor? descriptor;
    ui.Codec? codec;
    ui.Image? image;
    try {
      descriptor = await ui.ImageDescriptor.encoded(buffer);
      final w = descriptor.width, h = descriptor.height;
      if (w < 150 || h < 150 || w > 4096 || h > 4096 || w * h > 12000000) {
        throw ApiException(
          'Usa una imagen de 150 a 4096 píxeles por lado y hasta 12 millones de píxeles.',
        );
      }
      codec = await descriptor.instantiateCodec();
      image = (await codec.getNextFrame()).image;
      final normalized = await image.toByteData(format: ui.ImageByteFormat.png);
      if (normalized == null || normalized.lengthInBytes > maxBytes) {
        throw ApiException(
          'Reduce la resolución de la imagen antes de enviarla.',
        );
      }
      return AiPhoto(
        normalized.buffer.asUint8List(),
        image.width,
        image.height,
      );
    } finally {
      image?.dispose();
      codec?.dispose();
      descriptor?.dispose();
      buffer.dispose();
    }
  }

  /// Flatten crop and masks locally, so covered pixels never enter the upload.
  Future<AiPhoto> prepare(ui.Rect crop, List<ui.Rect> masks) async {
    final rect = ui.Rect.fromLTRB(
      crop.left.floorToDouble(),
      crop.top.floorToDouble(),
      crop.right.ceilToDouble(),
      crop.bottom.ceilToDouble(),
    );
    if (!bounds.contains(rect.topLeft) ||
        rect.right > width ||
        rect.bottom > height ||
        rect.width < 150 ||
        rect.height < 150 ||
        masks.length > 25) {
      throw ApiException(
        'El recorte debe conservar al menos 150 píxeles por lado.',
      );
    }
    final codec = await ui.instantiateImageCodec(bytes);
    final original = (await codec.getNextFrame()).image;
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.translate(-rect.left, -rect.top);
    canvas.drawImage(original, ui.Offset.zero, ui.Paint());
    for (final mask in masks) {
      canvas.drawRect(
        mask.intersect(bounds),
        ui.Paint()..color = const ui.Color(0xff000000),
      );
    }
    final picture = recorder.endRecording();
    final result = await picture.toImage(
      rect.width.toInt(),
      rect.height.toInt(),
    );
    try {
      final data = await result.toByteData(format: ui.ImageByteFormat.png);
      if (data == null || data.lengthInBytes > maxBytes) {
        throw ApiException('Reduce el recorte antes de enviar.');
      }
      return AiPhoto(data.buffer.asUint8List(), result.width, result.height);
    } finally {
      result.dispose();
      picture.dispose();
      original.dispose();
      codec.dispose();
    }
  }
}

class AiPhotoPicker {
  AiPhotoPicker({ImagePicker? picker}) : _picker = picker ?? ImagePicker();
  final ImagePicker _picker;
  Future<bool> discardLostSelection() async {
    final lost = await _picker.retrieveLostData();
    return !lost.isEmpty;
  }

  Future<AiPhoto?> pick(ImageSource source) async {
    try {
      final file = await _picker.pickImage(
        source: source,
        maxWidth: 2048,
        maxHeight: 2048,
        imageQuality: 90,
        requestFullMetadata: false,
      );
      if (file == null) return null;
      if (await file.length() > AiPhoto.maxBytes) {
        throw ApiException('Elige una imagen de hasta 5 MiB.');
      }
      return await AiPhoto.decode(await file.readAsBytes());
    } on PlatformException {
      throw ApiException(
        'No se pudo abrir la cámara o galería. Revisa el permiso en Ajustes o elige otra imagen.',
      );
    }
  }
}
