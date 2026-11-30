import 'dart:io';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import 'api_client.dart';

abstract interface class SampleLabelPhotoReader {
  Future<String?> capture();
}

class DeviceSampleLabelPhotoReader implements SampleLabelPhotoReader {
  const DeviceSampleLabelPhotoReader();

  @override
  Future<String?> capture() async {
    XFile? photo;
    try {
      photo = await ImagePicker().pickImage(
        source: ImageSource.camera,
        maxWidth: 4096,
        maxHeight: 4096,
        imageQuality: 100,
        requestFullMetadata: false,
      );
      if (photo == null) return null;
      final result = await MobileScannerPlatform.instance.analyzeImage(
        photo.path,
        formats: const [BarcodeFormat.code128],
      );
      return codeFromCapture(result);
    } on PlatformException catch (error) {
      throw ApiException(
        error.code.contains('denied')
            ? 'No se concedió el permiso de cámara. Puedes reintentar o escribir el código.'
            : 'No se pudo tomar la foto. Vuelve a intentarlo.',
      );
    } finally {
      // Camera captures belong to the picker cache; never keep label photos.
      if (photo != null) {
        try {
          await File(photo.path).delete();
        } on FileSystemException {
          // The picker may already have removed its temporary file.
        }
      }
    }
  }

  static String codeFromCapture(BarcodeCapture? capture) {
    final codes = {
      for (final barcode in capture?.barcodes ?? <Barcode>[])
        if (barcode.format == BarcodeFormat.code128 && barcode.rawValue != null)
          barcode.rawValue!,
    };
    if (codes.isEmpty) {
      throw ApiException(
        'No se encontró un código de barras en la foto. Acércate y fotografía las barras completas.',
      );
    }
    if (codes.length != 1) {
      throw ApiException('Aparecen varias etiquetas. Fotografía sólo una.');
    }
    final code = codes.single;
    if (!RegExp(r'^[\x21-\x7e]{1,50}$').hasMatch(code)) {
      throw ApiException('El código de la foto no tiene un formato válido.');
    }
    return code;
  }
}
