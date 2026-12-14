import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import 'api_client.dart';

class AiPhoto {
  AiPhoto(this.bytes, this.width, this.height);
  final Uint8List bytes;
  final int width, height;
  static const maxBytes = 5 * 1024 * 1024;
  static const _maxSourceBytes = 25 * 1024 * 1024;
  static const _minUploadSide = 150;
  static const _minReadableSide = 48;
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
    final webp =
        bytes.length >= 12 &&
        String.fromCharCodes(bytes.take(4)) == 'RIFF' &&
        String.fromCharCodes(bytes.skip(8).take(4)) == 'WEBP';
    if (bytes.length > _maxSourceBytes || (!png && !jpeg && !webp)) {
      throw ApiException('Elige una imagen JPEG, PNG o WebP de hasta 25 MiB.');
    }
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    ui.ImageDescriptor? descriptor;
    ui.Codec? codec;
    ui.Image? image;
    try {
      descriptor = await ui.ImageDescriptor.encoded(buffer);
      final w = descriptor.width, h = descriptor.height;
      if (w < _minReadableSide ||
          h < _minReadableSide ||
          w > 8192 ||
          h > 8192 ||
          w * h > 36000000) {
        throw ApiException(
          'Usa una imagen de al menos 48 píxeles por lado y hasta 36 millones de píxeles.',
        );
      }
      // Resize before decoding camera photos. Retry smaller if lossless PNG
      // still exceeds the API limit after metadata has been removed.
      for (final limit in [2048, 1600, 1280, 1024]) {
        final scale = math.min(1.0, limit / math.max(w, h));
        codec = await descriptor.instantiateCodec(
          targetWidth: (w * scale).round(),
          targetHeight: (h * scale).round(),
        );
        if (codec.frameCount != 1) {
          throw ApiException('Elige una foto fija o una captura de pantalla.');
        }
        image = (await codec.getNextFrame()).image;
        final photo = await _encodeForUpload(image);
        if (photo != null) return photo;
        image.dispose();
        image = null;
        codec.dispose();
        codec = null;
      }
      throw ApiException('No se pudo preparar la foto para enviarla.');
    } finally {
      image?.dispose();
      codec?.dispose();
      descriptor?.dispose();
      buffer.dispose();
    }
  }

  static Future<AiPhoto?> _encodeForUpload(ui.Image image) async {
    ui.Image? padded;
    try {
      if (image.width < _minUploadSide || image.height < _minUploadSide) {
        final width = math.max(image.width, _minUploadSide);
        final height = math.max(image.height, _minUploadSide);
        final recorder = ui.PictureRecorder();
        final canvas = ui.Canvas(recorder);
        canvas.drawColor(const ui.Color(0xff000000), ui.BlendMode.src);
        canvas.drawImage(
          image,
          ui.Offset(
            ((width - image.width) ~/ 2).toDouble(),
            ((height - image.height) ~/ 2).toDouble(),
          ),
          ui.Paint(),
        );
        final picture = recorder.endRecording();
        try {
          padded = await picture.toImage(width, height);
        } finally {
          picture.dispose();
        }
      }
      final prepared = padded ?? image;
      final bytes = await prepared.toByteData(format: ui.ImageByteFormat.png);
      if (bytes == null || bytes.lengthInBytes > maxBytes) return null;
      return AiPhoto(
        bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
        prepared.width,
        prepared.height,
      );
    } finally {
      padded?.dispose();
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
        rect.width < _minReadableSide ||
        rect.height < _minReadableSide ||
        masks.length > 25) {
      throw ApiException(
        'El recorte debe conservar al menos 48 píxeles por lado.',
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
      return await _encodeForUpload(result) ??
          (throw ApiException('Reduce el recorte antes de enviar.'));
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
      if (await file.length() > AiPhoto._maxSourceBytes) {
        throw ApiException('Elige una imagen de hasta 25 MiB.');
      }
      return await AiPhoto.decode(await file.readAsBytes());
    } on PlatformException {
      throw ApiException(
        'No se pudo abrir la cámara o galería. Revisa el permiso en Ajustes o elige otra imagen.',
      );
    }
  }
}
