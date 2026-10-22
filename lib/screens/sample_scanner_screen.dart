import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

class SampleScannerScreen extends StatefulWidget {
  const SampleScannerScreen({super.key});

  @override
  State<SampleScannerScreen> createState() => _SampleScannerScreenState();
}

class _SampleScannerScreenState extends State<SampleScannerScreen>
    with WidgetsBindingObserver {
  // La cámara es única: terminar una apertura o cierre antes de reabrir el lector.
  static Future<void>? _cameraQueue;

  final _camera = MobileScannerController(
    autoStart: false,
    facing: CameraFacing.back,
    formats: const [BarcodeFormat.code128],
    returnImage: false,
  );
  bool _foreground = true;
  bool _visible = false;
  bool _closing = false;
  String? _code;
  String? _cameraError;

  bool get _shouldRun =>
      mounted &&
      !_closing &&
      _foreground &&
      _visible &&
      _code == null &&
      _cameraError == null;

  @override
  void initState() {
    super.initState();
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _visible = ModalRoute.isCurrentOf(context) ?? true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _syncCamera();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _syncCamera();
  }

  void _enqueue(Future<void> Function() operation) {
    final next = (_cameraQueue ?? Future<void>.value()).then((_) async {
      try {
        await operation();
      } catch (_) {
        if (mounted && !_closing) {
          setState(() => _cameraError = 'No se pudo iniciar la cámara.');
        }
      }
    });
    _cameraQueue = next;
    unawaited(
      next.then((_) {
        if (identical(_cameraQueue, next)) _cameraQueue = null;
      }),
    );
  }

  void _syncCamera() {
    _enqueue(() async {
      if (!_shouldRun) {
        await _camera.stop();
        return;
      }
      if (_cameraError != null || _camera.value.isRunning) return;
      await _camera.start();
      // El permiso puede tardar: la pantalla pudo cerrarse mientras se resolvía.
      if (!_shouldRun) {
        await _camera.stop();
        return;
      }
      final error = _camera.value.error;
      if (error != null) {
        setState(() {
          _cameraError =
              error.errorCode == MobileScannerErrorCode.permissionDenied
              ? 'No se concedió el permiso de cámara.'
              : 'No se pudo iniciar la cámara.';
        });
      }
    });
  }

  void _onDetect(BarcodeCapture capture) {
    if (!_shouldRun || _cameraError != null) return;
    for (final barcode in capture.barcodes) {
      final code = barcode.rawValue;
      if (barcode.format != BarcodeFormat.code128 ||
          code == null ||
          code.trim().isEmpty) {
        continue;
      }
      setState(() => _code = code);
      _syncCamera();
      return;
    }
  }

  void _scanAgain() {
    setState(() {
      _code = null;
      _cameraError = null;
    });
    _syncCamera();
  }

  @override
  void dispose() {
    _closing = true;
    WidgetsBinding.instance.removeObserver(this);
    _enqueue(() async {
      try {
        await _camera.stop();
      } finally {
        await _camera.dispose();
      }
    });
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Escanear muestra')),
    body: SafeArea(
      child: Column(
        children: [
          const Padding(
            padding: EdgeInsets.all(20),
            child: Text(
              'Apunta la cámara al código de barras de la etiqueta. '
              'Mantén el código completo dentro de la imagen.',
              textAlign: TextAlign.center,
            ),
          ),
          Expanded(
            child: ColoredBox(
              color: Colors.black,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  MobileScanner(
                    controller: _camera,
                    onDetect: _onDetect,
                    onDetectError: (_, _) {
                      if (_shouldRun) {
                        setState(
                          () => _cameraError = 'No se pudo leer la etiqueta.',
                        );
                        _syncCamera();
                      }
                    },
                    errorBuilder: (_, _) => const SizedBox.shrink(),
                    placeholderBuilder: (_) => const Center(
                      child: CircularProgressIndicator(color: Colors.white),
                    ),
                  ),
                  if (_code != null || _cameraError != null)
                    ColoredBox(
                      color: Colors.black,
                      child: Center(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                _code != null
                                    ? Icons.check_circle_outline
                                    : Icons.no_photography_outlined,
                                color: Colors.white,
                                size: 48,
                              ),
                              const SizedBox(height: 16),
                              Text(
                                _code != null ? 'Código leído' : _cameraError!,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 20,
                                ),
                                textAlign: TextAlign.center,
                              ),
                              if (_code != null) ...[
                                const SizedBox(height: 12),
                                SelectableText(
                                  _code!,
                                  key: const Key('scanned-sample-code'),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 22,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                              ],
                              const SizedBox(height: 20),
                              FilledButton.icon(
                                onPressed: _scanAgain,
                                icon: const Icon(Icons.qr_code_scanner),
                                label: Text(
                                  _code != null
                                      ? 'Escanear otra etiqueta'
                                      : 'Reintentar cámara',
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
