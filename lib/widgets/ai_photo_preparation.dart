import 'package:flutter/material.dart';

import '../services/ai_photo.dart';
import '../services/api_client.dart';

class AiPhotoPreparation extends StatefulWidget {
  const AiPhotoPreparation({
    super.key,
    required this.photo,
    required this.onPrepared,
    required this.onEditingChanged,
  });
  final AiPhoto photo;
  final ValueChanged<AiPhoto> onPrepared;
  final ValueChanged<bool> onEditingChanged;
  @override
  State<AiPhotoPreparation> createState() => _AiPhotoPreparationState();
}

class _AiPhotoPreparationState extends State<AiPhotoPreparation> {
  late Rect crop;
  final masks = <Rect>[];
  Offset? start;
  Rect? drag;
  bool masking = true, busy = false, changed = false;
  String? error;
  @override
  void initState() {
    super.initState();
    crop = widget.photo.bounds;
  }

  @override
  void didUpdateWidget(covariant AiPhotoPreparation oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.photo != widget.photo) {
      crop = widget.photo.bounds;
      masks.clear();
      drag = null;
      changed = false;
      error = null;
    }
  }

  Future<void> _apply() async {
    if (busy || !changed) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await widget.photo.prepare(crop, List.of(masks));
      if (!mounted) return;
      widget.onPrepared(result);
      widget.onEditingChanged(false);
    } catch (failure) {
      if (mounted) {
        setState(
          () => error = failure is ApiException
              ? failure.message
              : 'No se pudo preparar la imagen. Elige otra foto.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Text(
        'Arrastra sobre la foto para cubrir identificadores o seleccionar el recorte. Aplica los cambios y revisa la imagen antes de enviarla.',
      ),
      SegmentedButton<bool>(
        segments: const [
          ButtonSegment(
            value: true,
            label: Text('Cubrir datos'),
            icon: Icon(Icons.rectangle),
          ),
          ButtonSegment(
            value: false,
            label: Text('Recortar'),
            icon: Icon(Icons.crop),
          ),
        ],
        selected: {masking},
        onSelectionChanged: busy
            ? null
            : (value) => setState(() => masking = value.single),
      ),
      const SizedBox(height: 8),
      AspectRatio(
        aspectRatio: widget.photo.width / widget.photo.height,
        child: LayoutBuilder(
          builder: (context, constraints) {
            Offset point(Offset p) => Offset(
              (p.dx / constraints.maxWidth * widget.photo.width).clamp(
                0,
                widget.photo.width.toDouble(),
              ),
              (p.dy / constraints.maxHeight * widget.photo.height).clamp(
                0,
                widget.photo.height.toDouble(),
              ),
            );
            return GestureDetector(
              key: const Key('ai-photo-canvas'),
              onPanStart: busy
                  ? null
                  : (event) => setState(() {
                      start = point(event.localPosition);
                      drag = null;
                    }),
              onPanUpdate: busy
                  ? null
                  : (event) => setState(
                      () => drag = Rect.fromPoints(
                        start!,
                        point(event.localPosition),
                      ),
                    ),
              onPanEnd: busy
                  ? null
                  : (_) {
                      final rect = drag;
                      if (rect == null) return;
                      setState(() {
                        if (masking &&
                            masks.length < 25 &&
                            rect.width > 0 &&
                            rect.height > 0) {
                          masks.add(rect);
                          changed = true;
                        }
                        if (!masking) {
                          crop = rect;
                          changed = true;
                        }
                        drag = null;
                      });
                      widget.onEditingChanged(changed);
                    },
              child: Semantics(
                label: 'Imagen para recorte y cobertura',
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.memory(
                      widget.photo.bytes,
                      fit: BoxFit.fill,
                      gaplessPlayback: false,
                    ),
                    CustomPaint(
                      painter: _PreparationPainter(
                        widget.photo,
                        crop,
                        masks,
                        drag,
                        masking,
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
      Text(
        'Imagen: ${widget.photo.width} × ${widget.photo.height} px · ${masks.length}/25 coberturas',
      ),
      if (error != null)
        Text(
          error!,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
      if (changed) ...[
        FilledButton(
          onPressed: busy ? null : _apply,
          child: Text(busy ? 'Preparando…' : 'Aplicar recorte y coberturas'),
        ),
        TextButton(
          onPressed: busy
              ? null
              : () {
                  setState(() {
                    crop = widget.photo.bounds;
                    masks.clear();
                    changed = false;
                    drag = null;
                  });
                  widget.onEditingChanged(false);
                },
          child: const Text('Deshacer cambios de imagen'),
        ),
      ],
    ],
  );
}

class _PreparationPainter extends CustomPainter {
  _PreparationPainter(
    this.photo,
    this.crop,
    this.masks,
    this.drag,
    this.masking,
  );
  final AiPhoto photo;
  final Rect crop;
  final List<Rect> masks;
  final Rect? drag;
  final bool masking;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / photo.width, size.height / photo.height);
    for (final mask in masks) {
      canvas.drawRect(mask, Paint()..color = Colors.black);
    }
    final outside = Path()..addRect(photo.bounds);
    final inside = Path()..addRect(crop);
    canvas.drawPath(
      Path.combine(PathOperation.difference, outside, inside),
      Paint()..color = const Color(0x99000000),
    );
    canvas.drawRect(
      crop,
      Paint()
        ..color = Colors.green
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4,
    );
    if (drag != null) {
      canvas.drawRect(
        drag!,
        Paint()
          ..color = masking ? Colors.black : Colors.green
          ..style = masking ? PaintingStyle.fill : PaintingStyle.stroke
          ..strokeWidth = 4,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _PreparationPainter oldDelegate) => true;
}
