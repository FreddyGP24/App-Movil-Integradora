import 'dart:async';

import 'package:flutter/material.dart';
import '../widgets/workspace.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../models/order_consultation.dart';
import '../models/sample_resolution.dart';
import '../services/api_client.dart';
import '../services/app_controller.dart';
import '../services/sample_label_photo.dart';
import '../widgets/common.dart';
import 'sample_detail_screen.dart';

class SampleScannerScreen extends StatefulWidget {
  const SampleScannerScreen({
    super.key,
    required this.controller,
    this.expectedTarget,
    this.startCameraOnOpen = false,
    this.photoReader = const DeviceSampleLabelPhotoReader(),
  });
  final AppController controller;
  final OrderWorkTarget? expectedTarget;
  final bool startCameraOnOpen;
  final SampleLabelPhotoReader photoReader;

  @override
  State<SampleScannerScreen> createState() => _SampleScannerScreenState();
}

class _SampleScannerScreenState extends State<SampleScannerScreen>
    with WidgetsBindingObserver {
  // The platform camera is shared, including while a previous route is closing.
  static Future<void>? _cameraQueue;
  final _camera = MobileScannerController(
    autoStart: false,
    facing: CameraFacing.back,
    cameraResolution: const Size(1920, 1080),
    formats: const [BarcodeFormat.code128],
    returnImage: false,
  );
  final _manual = TextEditingController();
  late final String? _tenant, _account;
  late final int _navigationVersion;
  bool _foreground = true, _visible = false, _closing = false;
  bool _cameraRequested = false, _busy = false, _confirmed = false;
  bool _opening = false;
  bool _photoBusy = false;
  int _photoRequest = 0;
  int _request = 0;
  String? _code, _cameraError, _lookupError;
  SampleConsultation? _result;

  bool get _samePhotoContext =>
      mounted &&
      !_closing &&
      widget.controller.authenticated &&
      _tenant != null &&
      _account != null &&
      widget.controller.activeTenantId == _tenant &&
      widget.controller.user?.id == _account &&
      widget.controller.navigationVersion == _navigationVersion;

  bool get _validContext =>
      _samePhotoContext && !widget.controller.checkingSession;

  bool get _shouldRun =>
      mounted &&
      !_closing &&
      _validContext &&
      _cameraRequested &&
      _foreground &&
      _visible &&
      !_busy &&
      !_opening &&
      _code == null &&
      _cameraError == null;

  @override
  void initState() {
    super.initState();
    _tenant = widget.controller.activeTenantId;
    _account = widget.controller.user?.id;
    _navigationVersion = widget.controller.navigationVersion;
    _cameraRequested = widget.startCameraOnOpen;
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    widget.controller.addListener(_contextChanged);
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didUpdateWidget(covariant SampleScannerScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_contextChanged);
      widget.controller.addListener(_contextChanged);
      _contextChanged();
    }
  }

  void _contextChanged() {
    if (!_samePhotoContext) {
      _photoRequest++;
      _photoBusy = false;
    }
    if (!_validContext) {
      _request++;
      _manual.clear();
      setState(() {
        _result = null;
        _code = null;
        _lookupError = null;
        _busy = false;
        _confirmed = false;
      });
    }
    _syncCamera();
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

  Future<void> _enqueue(Future<void> Function() operation) {
    final next = (_cameraQueue ?? Future<void>.value()).then((_) async {
      try {
        await operation();
      } catch (_) {
        if (mounted && !_closing) {
          setState(
            () => _cameraError =
                'No se pudo iniciar la cámara. Escribe el código manualmente.',
          );
        }
      }
    });
    _cameraQueue = next;
    unawaited(
      next.then((_) {
        if (identical(_cameraQueue, next)) _cameraQueue = null;
      }),
    );
    return next;
  }

  void _syncCamera() {
    _enqueue(() async {
      if (!_shouldRun) {
        await _camera.stop();
        return;
      }
      if (_camera.value.isRunning) return;
      await _camera.start();
      // The permission dialog may still be open when this route is closed.
      if (!_shouldRun) {
        await _camera.stop();
        return;
      }
      final error = _camera.value.error;
      if (error != null) {
        setState(() {
          _cameraError =
              error.errorCode == MobileScannerErrorCode.permissionDenied
              ? 'No se concedió el permiso de cámara. Puedes escribir el código.'
              : 'No se pudo iniciar la cámara. Puedes escribir el código.';
        });
      }
    });
  }

  void _startCamera() {
    if (_busy || _photoBusy || _opening || !_validContext) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _cameraRequested = true;
      _cameraError = null;
      _code = null;
      _result = null;
      _confirmed = false;
      _lookupError = null;
      _manual.clear();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _syncCamera();
    });
  }

  void _onDetect(BarcodeCapture capture) {
    if (!_shouldRun) return;
    for (final barcode in capture.barcodes) {
      if (barcode.format == BarcodeFormat.code128 && barcode.rawValue != null) {
        unawaited(_lookup(barcode.rawValue!));
        return;
      }
    }
  }

  Future<void> _takePhoto() async {
    if (_busy || _photoBusy || _opening || !_validContext) return;
    final request = ++_photoRequest;
    FocusScope.of(context).unfocus();
    setState(() {
      _photoBusy = true;
      _cameraRequested = false;
      _code = null;
      _result = null;
      _confirmed = false;
      _lookupError = null;
      _cameraError = null;
      _manual.clear();
    });
    try {
      await _enqueue(() => _camera.stop());
      if (!_samePhotoContext || request != _photoRequest) return;
      final code = await widget.photoReader.capture();
      await widget.controller.revalidateSessionOnResume();
      if (!_validContext || request != _photoRequest) return;
      setState(() => _photoBusy = false);
      if (code != null) await _lookup(code);
    } catch (error) {
      if (_samePhotoContext && request == _photoRequest) {
        setState(() {
          _lookupError = error is ApiException
              ? error.message
              : 'No se pudo leer la foto. Vuelve a tomarla con las barras completas.';
        });
      }
    } finally {
      if (mounted && request == _photoRequest) {
        setState(() => _photoBusy = false);
      }
    }
  }

  bool _matchesTarget(SampleConsultation data) {
    final expected = widget.expectedTarget;
    return expected == null ||
        (data.target.laboratoryId == expected.laboratoryId &&
            data.target.orderId == expected.orderId &&
            data.target.patientId == expected.patientId &&
            data.target.sampleId == expected.sampleId &&
            data.target.sampleCode == expected.sampleCode &&
            data.target.detailIds.length == expected.detailIds.length &&
            data.target.detailIds.toSet().containsAll(expected.detailIds));
  }

  String _message(Object error) {
    if (error is ApiException) {
      if (error.statusCode == 404) {
        return 'No se encontró esa muestra en el laboratorio activo. Revisa la etiqueta o escribe otro código.';
      }
      return error.message;
    }
    return 'No se pudo buscar la muestra. Comprueba la conexión y reintenta.';
  }

  Future<void> _lookup(String code) async {
    if (_busy || _photoBusy || _opening || !_validContext) return;
    FocusScope.of(context).unfocus();
    final request = ++_request;
    setState(() {
      _busy = true;
      _code = code;
      _manual.text = code;
      _result = null;
      _confirmed = false;
      _lookupError = null;
    });
    _syncCamera();
    try {
      final result = await widget.controller.labApi.resolveSample(
        code,
        laboratoryId: _tenant!,
      );
      if (!mounted || !_validContext || request != _request) return;
      if (!_matchesTarget(result)) {
        throw ApiException(
          'La etiqueta no corresponde al paciente y recipiente que abriste. Revisa la muestra.',
        );
      }
      setState(() => _result = result);
    } catch (error) {
      if (mounted && _validContext && request == _request) {
        setState(() => _lookupError = _message(error));
      }
    } finally {
      if (mounted && request == _request) setState(() => _busy = false);
    }
  }

  Future<void> _openSample() async {
    final shown = _result;
    if (!_confirmed || _busy || _opening || shown == null || !_validContext) {
      return;
    }
    final request = ++_request;
    setState(() {
      _busy = true;
      _lookupError = null;
    });
    try {
      final fresh = await widget.controller.labApi.sampleConsultation(
        shown.order.summary.id,
        shown.sample.id,
        laboratoryId: _tenant!,
      );
      if (!mounted || !_validContext || request != _request) return;
      if (!fresh.sample.current ||
          {'rechazada', 'cancelada'}.contains(fresh.sample.status)) {
        throw ApiException(
          'La muestra está rechazada, cancelada o ya no está vigente. Revisa otra etiqueta.',
        );
      }
      if (!SampleResolution.sameIdentity(shown, fresh) ||
          !_matchesTarget(fresh)) {
        setState(() {
          _result = null;
          _confirmed = false;
          _lookupError =
              'La muestra cambió. Busca la etiqueta otra vez y revisa la identidad.';
        });
        return;
      }
      _opening = true;
      if (widget.expectedTarget != null) {
        Navigator.of(context).pop();
      } else {
        await Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => SampleDetailScreen(
              controller: widget.controller,
              orderId: fresh.order.summary.id,
              sampleId: fresh.sample.id,
            ),
          ),
        );
      }
    } catch (error) {
      if (mounted && _validContext && request == _request) {
        setState(() {
          _result = null;
          _confirmed = false;
          _lookupError = _message(error);
        });
      }
    } finally {
      if (mounted && request == _request) {
        setState(() {
          _busy = false;
          _opening = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _closing = true;
    _photoRequest++;
    _request++;
    widget.controller.removeListener(_contextChanged);
    WidgetsBinding.instance.removeObserver(this);
    _manual.dispose();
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
      child: !_validContext
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'El laboratorio o la sesión cambió. Vuelve a Órdenes para consultar.',
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                WorkspaceHeading(
                  title: 'Identificar una muestra',
                  subtitle: widget.controller.user!.laboratory,
                  icon: Icons.qr_code_scanner,
                ),
                const SizedBox(height: 12),
                const Text(
                  'Usaremos la cámara para leer el código de barras de la etiqueta. '
                  'También puedes escribir el código sin conceder acceso a la cámara.',
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  key: const Key('start-sample-camera'),
                  onPressed: _busy || _photoBusy || _opening
                      ? null
                      : _startCamera,
                  icon: const Icon(Icons.qr_code_scanner),
                  label: Text(
                    !_cameraRequested
                        ? 'Usar cámara'
                        : _cameraError != null
                        ? 'Reintentar cámara'
                        : 'Escanear otra etiqueta',
                  ),
                ),
                OutlinedButton.icon(
                  key: const Key('capture-sample-photo'),
                  onPressed: _busy || _photoBusy || _opening
                      ? null
                      : _takePhoto,
                  icon: const Icon(Icons.photo_camera),
                  label: Text(
                    _photoBusy
                        ? 'Leyendo etiqueta...'
                        : 'Tomar foto de etiqueta',
                  ),
                ),
                if (_cameraRequested) ...[
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 210,
                    child: ColoredBox(
                      color: Colors.black,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          MobileScanner(
                            controller: _camera,
                            tapToFocus: true,
                            onDetect: _onDetect,
                            onDetectError: (_, _) {
                              if (_shouldRun) {
                                setState(
                                  () => _cameraError =
                                      'No se pudo leer la etiqueta. Escribe el código o reintenta la cámara.',
                                );
                                _syncCamera();
                              }
                            },
                            errorBuilder: (_, _) => const SizedBox.shrink(),
                            placeholderBuilder: (_) => const SizedBox.shrink(),
                          ),
                          if (_code != null || _cameraError != null)
                            Center(
                              child: Text(
                                _cameraError != null
                                    ? 'Cámara no disponible'
                                    : 'Lectura pausada',
                                style: const TextStyle(color: Colors.white),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
                if (_cameraError != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      _cameraError!,
                      key: const Key('sample-camera-error'),
                    ),
                  ),
                const SizedBox(height: 16),
                const SectionHeading(
                  'Ingreso manual',
                  subtitle: 'Una alternativa cuando no puedes usar la cámara.',
                ),
                TextField(
                  key: const Key('sample-code-input'),
                  controller: _manual,
                  enabled: !_busy && !_photoBusy && !_opening,
                  autocorrect: false,
                  enableSuggestions: false,
                  textInputAction: TextInputAction.search,
                  onSubmitted: _lookup,
                  onChanged: (value) => setState(() {
                    _code = value;
                    _result = null;
                    _confirmed = false;
                    _lookupError = null;
                  }),
                  onTap: () {
                    // Manual input must never compete with a live camera detection.
                    if (_cameraRequested && _code == null) {
                      setState(() => _code = '');
                      _syncCamera();
                    }
                  },
                  decoration: const InputDecoration(
                    labelText: 'Código de la muestra',
                    helperText: 'Copia el código completo, sin espacios.',
                    prefixIcon: Icon(Icons.keyboard),
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  key: const Key('lookup-sample-code'),
                  onPressed: _busy || _photoBusy || _opening
                      ? null
                      : () => _lookup(_manual.text),
                  icon: const Icon(Icons.search),
                  label: const Text('Buscar muestra'),
                ),
                if (_busy)
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                if (_code != null && _code!.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  SelectableText(
                    'Código leído: $_code',
                    key: const Key('scanned-sample-code'),
                  ),
                ],
                if (_lookupError != null) ...[
                  const SizedBox(height: 12),
                  Text(_lookupError!, key: const Key('sample-lookup-error')),
                  if (_code != null && SampleResolution.validCode(_code!))
                    TextButton(
                      onPressed: _busy ? null : () => _lookup(_code!),
                      child: const Text('Reintentar búsqueda'),
                    ),
                ],
                if (_result != null) _identity(_result!),
              ],
            ),
    ),
  );

  Widget _identity(SampleConsultation data) => Card(
    key: const Key('sample-identity'),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Confirma la identidad',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          Text(
            data.order.summary.patientName,
            key: const Key('scan-patient-name'),
          ),
          Text('Paciente: ${data.order.patientFolio}'),
          Text('Orden: ${data.order.summary.folio}'),
          Text('Recipiente: ${data.sample.container ?? 'Sin registrar'}'),
          Text('Código: ${data.sample.code}'),
          StatusChip(status: data.sample.status),
          if (data.order.summary.status == 'cancelado')
            const Text('La orden está cancelada. La captura está bloqueada.'),
          if (data.order.samples.any((sample) => sample.status == 'rechazada'))
            const Text(
              'La orden contiene una muestra rechazada. La captura está bloqueada.',
            ),
          const SizedBox(height: 12),
          const Text(
            'Estudios de este recipiente',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          for (final study in data.sample.studies) Text(study.name),
          CheckboxListTile(
            key: const Key('confirm-sample-identity'),
            contentPadding: EdgeInsets.zero,
            value: _confirmed,
            onChanged: _busy
                ? null
                : (value) => setState(() => _confirmed = value ?? false),
            title: const Text(
              'Confirmo que el paciente y el recipiente coinciden con la etiqueta.',
            ),
          ),
          FilledButton.icon(
            key: const Key('open-resolved-sample'),
            onPressed: !_confirmed || _busy || _opening ? null : _openSample,
            icon: const Icon(Icons.arrow_forward),
            label: const Text('Confirmar y abrir muestra'),
          ),
        ],
      ),
    ),
  );
}
