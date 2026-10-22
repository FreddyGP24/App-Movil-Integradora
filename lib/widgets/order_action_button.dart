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

  Future<void> _run() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await (widget.service ?? OrderActionService()).execute(
        controller: widget.controller,
        shownOrder: widget.order,
        action: widget.action,
        sampleId: widget.sample?.id,
        onTarget: widget.onTarget,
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
