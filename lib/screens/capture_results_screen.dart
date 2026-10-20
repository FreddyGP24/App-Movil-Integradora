import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/app_controller.dart';
import '../widgets/common.dart';

class CaptureResultsScreen extends StatefulWidget {
  const CaptureResultsScreen({super.key, required this.controller, required this.orderId});
  final AppController controller;
  final String orderId;
  @override
  State<CaptureResultsScreen> createState() => _CaptureResultsScreenState();
}

class _CaptureResultsScreenState extends State<CaptureResultsScreen> {
  CaptureOrder? _order;
  final Map<String, TextEditingController> _fields = {};
  final Map<String, String?> _selections = {};
  bool _loading = true;
  bool _busy = false;
  bool _confirmWarnings = false;
  String _signatureMode = 'none';
  ResultsReview? _review;

  @override
  void initState() { super.initState(); _load(); }
  @override
  void dispose() { for (final controller in _fields.values) { controller.dispose(); } super.dispose(); }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final order = await widget.controller.labApi.captureOrder(widget.orderId);
      for (final detail in order.details) {
        for (final parameter in detail.parameters) {
          final key = '${detail.id}:${parameter.id}';
          if (parameter.captureType == 'seleccion') {
            _selections[key] = parameter.options.contains(parameter.value) ? parameter.value : null;
          } else {
            final controller = TextEditingController(text: parameter.value ?? '');
            controller.addListener(_invalidateReview);
            _fields[key] = controller;
          }
        }
      }
      if (mounted) setState(() {
        _order = order;
        _signatureMode = widget.controller.user?.hasDigitalSignature == true ? 'digital' : 'none';
      });
    } catch (error) { if (mounted) showApiError(context, error); }
    finally { if (mounted) setState(() => _loading = false); }
  }

  void _invalidateReview() {
    if (_review != null && mounted) setState(() { _review = null; _confirmWarnings = false; });
  }

  List<Map<String, dynamic>> _results() {
    final results = <Map<String, dynamic>>[];
    for (final detail in _order!.details) {
      for (final parameter in detail.parameters) {
        final key = '${detail.id}:${parameter.id}';
        results.add({
          'detail_id': detail.id,
          'parameter_id': parameter.id,
          'value': parameter.captureType == 'seleccion' ? (_selections[key] ?? '') : (_fields[key]?.text.trim() ?? ''),
        });
      }
    }
    return results;
  }

  Future<void> _validate() async {
    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    try {
      final review = await widget.controller.labApi.reviewResults(widget.orderId, _results());
      if (mounted) setState(() { _review = review; _confirmWarnings = false; });
    } catch (error) { if (mounted) showApiError(context, error); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  Future<void> _release() async {
    if (_review == null || (_review!.hasWarnings && !_confirmWarnings)) return;
    final confirmed = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
      title: const Text('Liberar resultados'),
      content: Text(_signatureMode == 'digital'
          ? 'Se generará el reporte con tu firma digital. Confirma que todos los valores fueron revisados.'
          : 'Se generará el reporte sin firma digital. Confirma que todos los valores fueron revisados.'),
      actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')), FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Liberar'))],
    ));
    if (confirmed != true) return;
    setState(() => _busy = true);
    try {
      final result = await widget.controller.labApi.releaseResults(orderId: widget.orderId, review: _review!, signatureMode: _signatureMode, confirmWarnings: _confirmWarnings);
      if (!mounted) return;
      final reportAvailable = result['report_available'] == true;
      await showDialog<void>(context: context, builder: (context) => AlertDialog(
        icon: const Icon(Icons.check_circle, color: Colors.green, size: 42),
        title: const Text('Resultados guardados'),
        content: Text(result['message']?.toString() ?? 'La operación terminó correctamente.'),
        actions: [
          if (reportAvailable) TextButton(onPressed: () async { Navigator.pop(context); try { await widget.controller.labApi.shareReport(widget.orderId); } catch (error) { if (this.context.mounted) showApiError(this.context, error); } }, child: const Text('Compartir PDF')),
          FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Aceptar')),
        ],
      ));
      if (mounted) Navigator.pop(context, true);
    } catch (error) { if (mounted) showApiError(context, error); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    if (_order == null) return const Scaffold(body: EmptyState(icon: Icons.error_outline, title: 'Orden no disponible', message: 'No se pudo cargar la orden.'));
    final order = _order!;
    return Scaffold(
      appBar: AppBar(title: const Text('Capturar resultados')),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 120), children: [
        Card(child: ListTile(
          leading: const CircleAvatar(child: Icon(Icons.person_outline)),
          title: Text(order.patient.fullName, style: const TextStyle(fontWeight: FontWeight.bold)),
          subtitle: Text('${order.patient.age} años · ${order.patient.gender}'),
          trailing: StatusChip(status: order.summary.status),
        )),
        for (final detail in order.details) ...[
          const SizedBox(height: 12),
          Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(detail.studyName, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900)),
            const Divider(height: 26),
            for (final parameter in detail.parameters) Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: _field(detail, parameter),
            ),
          ]))),
        ],
        const SizedBox(height: 14),
        if (_review == null) Card(color: const Color(0xFFEFF6FF), child: const Padding(
          padding: EdgeInsets.all(16),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(Icons.fact_check_outlined, color: Colors.blue), SizedBox(width: 10), Expanded(child: Text('Los valores se validarán primero. Nada se guardará hasta que revises el resultado y pulses “Liberar”.'))]),
        )),
        if (_review != null) _reviewPanel(_review!),
        const SizedBox(height: 14),
        Text('Firma del reporte', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
        RadioGroup<String>(
          groupValue: _signatureMode,
          onChanged: (value) => setState(() => _signatureMode = value ?? 'none'),
          child: Column(children: [
            if (widget.controller.user?.hasDigitalSignature == true) const RadioListTile<String>(value: 'digital', title: Text('Con firma digital'), subtitle: Text('Inserta la firma configurada en el sistema web.')),
            const RadioListTile<String>(value: 'none', title: Text('Sin firma digital'), subtitle: Text('El PDF conserva un sello de integridad, pero no muestra firma.')),
          ]),
        ),
      ]),
      bottomNavigationBar: SafeArea(child: Padding(padding: const EdgeInsets.all(12), child: ElevatedButton.icon(
        onPressed: _busy ? null : (_review == null ? _validate : _release),
        icon: Icon(_review == null ? Icons.fact_check_outlined : Icons.lock_outline),
        label: Text(_busy ? 'Procesando…' : (_review == null ? 'Validar antes de guardar' : 'Liberar y generar reporte')),
      ))),
    );
  }

  Widget _field(OrderDetail detail, LabParameter parameter) {
    final key = '${detail.id}:${parameter.id}';
    final label = '${parameter.name}${parameter.required ? ' *' : ''}';
    if (parameter.captureType == 'seleccion') {
      return DropdownButtonFormField<String>(
        initialValue: _selections[key],
        decoration: InputDecoration(labelText: label, helperText: parameter.referenceText),
        items: parameter.options.map((option) => DropdownMenuItem(value: option, child: Text(option))).toList(),
        onChanged: (value) => setState(() { _selections[key] = value; _review = null; _confirmWarnings = false; }),
      );
    }
    return TextField(
      controller: _fields[key],
      keyboardType: parameter.captureType == 'numero' ? const TextInputType.numberWithOptions(decimal: true, signed: true) : TextInputType.text,
      decoration: InputDecoration(labelText: label, suffixText: parameter.unit, helperText: parameter.referenceText == null ? null : 'Referencia: ${parameter.referenceText}'),
    );
  }

  Widget _reviewPanel(ResultsReview review) {
    final warnings = review.evaluations.where((item) => item['requires_confirmation'] == true).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Card(color: warnings.isEmpty ? const Color(0xFFF0FDF4) : const Color(0xFFFFFBEB), child: Padding(padding: const EdgeInsets.all(16), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(warnings.isEmpty ? Icons.check_circle_outline : Icons.warning_amber, color: warnings.isEmpty ? Colors.green : Colors.orange),
        const SizedBox(width: 10),
        Expanded(child: Text(warnings.isEmpty ? 'Validación correcta. Los resultados están listos para liberar.' : 'Se detectaron ${warnings.length} valores fuera del intervalo esperado.', style: const TextStyle(fontWeight: FontWeight.bold))),
      ]))),
      for (final item in warnings) Card(child: ListTile(
        leading: Icon(item['level'] == 'extremo' ? Icons.error : Icons.warning, color: item['level'] == 'extremo' ? Colors.red : Colors.orange),
        title: Text(item['parameter_name']?.toString() ?? 'Resultado', style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text(item['message']?.toString() ?? 'Revisa el valor capturado.'),
      )),
      if (warnings.isNotEmpty) Card(color: const Color(0xFFFFFBEB), child: CheckboxListTile(
        value: _confirmWarnings,
        onChanged: (value) => setState(() => _confirmWarnings = value == true),
        title: const Text('Confirmo que revisé los valores señalados', style: TextStyle(fontWeight: FontWeight.bold)),
        subtitle: const Text('Esta confirmación queda registrada en la base de datos.'),
        controlAffinity: ListTileControlAffinity.leading,
      )),
      TextButton.icon(onPressed: _busy ? null : () => setState(() { _review = null; _confirmWarnings = false; }), icon: const Icon(Icons.edit), label: const Text('Modificar valores')),
    ]);
  }
}
