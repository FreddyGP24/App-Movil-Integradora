import 'dart:async';
import 'package:flutter/material.dart';

import '../models/order_consultation.dart';
import '../services/app_controller.dart';
import '../services/order_actions.dart';
import 'common.dart';

class OrderActionButton extends StatefulWidget {
  const OrderActionButton({
    super.key,
    required this.controller,
    required this.order,
    required this.action,
    required this.label,
    required this.icon,
    this.sample,
    this.onTarget,
    this.service,
  });

  final AppController controller;
  final OrderConsultation order;
  final SampleInfo? sample;
  final OrderAction action;
  final String label;
  final IconData icon;
  final FutureOr<void> Function(OrderWorkTarget)? onTarget;
  final OrderActionService? service;

  @override
  State<OrderActionButton> createState() => _OrderActionButtonState();
}

class _OrderActionButtonState extends State<OrderActionButton> {
  bool _busy = false;

  Future<SampleInfo?> _chooseSample(bool Function() current) {
    final controller = widget.controller;
    final order = widget.order;
    if (order.samples.length == 1) {
      return Future.value(order.samples.single);
    }
    return showDialog<SampleInfo>(
      context: context,
      builder: (dialog) => ListenableBuilder(
        listenable: controller,
        builder: (_, _) {
          final contextIsValid = current();
          return AlertDialog(
            scrollable: true,
            title: Text(
              contextIsValid
                  ? 'Elige el recipiente'
                  : 'La sesión o el laboratorio cambió',
            ),
            content: !contextIsValid
                ? null
                : SizedBox(
                    width: double.maxFinite,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final sample in order.samples)
                          ListTile(
                            key: ValueKey('capture-sample-${sample.id}'),
                            contentPadding: EdgeInsets.zero,
                            title: Text(sample.code),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (sample.container case final container?)
                                  Text(container),
                                StatusChip(status: sample.status),
                              ],
                            ),
                            enabled: OrderActionService.available(
                              controller,
                              order,
                              OrderAction.capture,
                              sample: sample,
                              hasNativeHandler: true,
                            ),
                            onTap: () => Navigator.of(dialog).pop(sample),
                          ),
                      ],
                    ),
                  ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialog).pop(),
                child: const Text('Cancelar'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _run() async {
    if (_busy) return;
    final controller = widget.controller;
    final order = widget.order;
    final action = widget.action;
    final onTarget = widget.onTarget;
    final accountId = controller.user?.id;
    final navigationVersion = controller.navigationVersion;
    bool current() =>
        mounted &&
        identical(widget.controller, controller) &&
        identical(widget.order, order) &&
        controller.authenticated &&
        !controller.checkingSession &&
        controller.user?.id == accountId &&
        controller.activeTenantId == order.summary.laboratoryId &&
        controller.navigationVersion == navigationVersion;

    setState(() => _busy = true);
    try {
      var sample = widget.sample;
      if (action == OrderAction.capture && onTarget != null && sample == null) {
        sample = await _chooseSample(current);
        if (sample == null) return;
      }
      if (!current()) return;
      await (widget.service ?? OrderActionService()).execute(
        controller: controller,
        shownOrder: order,
        action: action,
        sampleId: sample?.id,
        onTarget: onTarget,
      );
    } catch (error) {
      if (mounted) showApiError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!OrderActionService.available(
      widget.controller,
      widget.order,
      widget.action,
      sample: widget.sample,
      hasNativeHandler: widget.onTarget != null,
    )) {
      return const SizedBox.shrink();
    }
    return FilledButton.icon(
      onPressed: _busy ? null : _run,
      icon: Icon(widget.icon),
      label: Text(_busy ? 'Comprobando permisos…' : widget.label),
    );
  }
}
