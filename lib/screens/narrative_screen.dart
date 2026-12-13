import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../models/models.dart';
import '../services/app_controller.dart';
import '../widgets/common.dart';
import '../widgets/workspace.dart';

class NarrativeScreen extends StatefulWidget {
  const NarrativeScreen({
    super.key,
    required this.controller,
    required this.patient,
  });
  final AppController controller;
  final Patient patient;
  @override
  State<NarrativeScreen> createState() => _NarrativeScreenState();
}

class _NarrativeScreenState extends State<NarrativeScreen> {
  final _text = TextEditingController();
  final _speech = SpeechToText();
  bool _speechAvailable = false;
  bool _busy = false;
  bool _confirmed = false;
  String _speechPrefix = '';
  String? _orderId;
  List<OrderSummary> _orders = [];
  NarrativeDraft? _draft;

  @override
  void initState() {
    super.initState();
    _initializeSpeech();
    _loadOrders();
    _text.addListener(_onTextChanged);
  }

  @override
  void dispose() {
    if (_speech.statusListener == _speechStatus) _speech.statusListener = null;
    if (_speech.errorListener == _speechError) _speech.errorListener = null;
    _speech.cancel();
    _text.removeListener(_onTextChanged);
    _text.dispose();
    super.dispose();
  }

  void _onTextChanged() {
    if (_draft != null && _text.text.trim() != _draft!.transcript) {
      setState(() {
        _draft = null;
        _confirmed = false;
      });
    }
  }

  Future<void> _initializeSpeech() async {
    final available = await _speech.initialize();
    if (mounted) setState(() => _speechAvailable = available);
  }

  void _speechStatus(String _) {
    if (mounted) setState(() {});
  }

  void _speechError(SpeechRecognitionError error) {
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Micrófono: ${error.errorMsg}')));
    }
  }

  Future<void> _loadOrders() async {
    try {
      final result = await widget.controller.labApi.patient(widget.patient.id);
      if (mounted) setState(() => _orders = result.$2);
    } catch (_) {
      /* La narración también funciona sin asociar una orden. */
    }
  }

  Future<void> _toggleListening() async {
    if (_speech.isListening) {
      await _speech.stop();
      if (mounted) setState(() {});
      return;
    }
    if (!_speechAvailable) {
      await _initializeSpeech();
      if (!_speechAvailable) return;
    }
    if (!mounted) return;
    _speech.statusListener = _speechStatus;
    _speech.errorListener = _speechError;
    _speechPrefix = _text.text.trim();
    await _speech.listen(
      listenOptions: SpeechListenOptions(localeId: 'es_MX'),
      onResult: (result) {
        if (!mounted) return;
        final separator =
            _speechPrefix.isEmpty || result.recognizedWords.isEmpty ? '' : ' ';
        _text.value = TextEditingValue(
          text: '$_speechPrefix$separator${result.recognizedWords}',
          selection: TextSelection.collapsed(
            offset: '$_speechPrefix$separator${result.recognizedWords}'.length,
          ),
        );
        if (mounted) setState(() {});
      },
    );
    if (mounted) setState(() {});
  }

  Future<void> _interpret() async {
    if (_text.text.trim().length < 10) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Describe con más detalle lo observado.')),
      );
      return;
    }
    if (_speech.isListening) await _speech.stop();
    setState(() {
      _busy = true;
      _draft = null;
      _confirmed = false;
    });
    try {
      final draft = await widget.controller.labApi.interpretNarrative(
        patientId: widget.patient.id,
        transcript: _text.text.trim(),
        orderId: _orderId,
      );
      if (mounted) setState(() => _draft = draft);
    } catch (error) {
      if (mounted) showApiError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    if (_draft == null || !_confirmed) return;
    setState(() => _busy = true);
    try {
      await widget.controller.labApi.saveNarrative(_draft!);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Narración validada y guardada.')),
      );
      Navigator.pop(context, true);
    } catch (error) {
      if (mounted) showApiError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final interpretation = _draft?.interpretation;
    final findings = (interpretation?['findings'] as List<dynamic>? ?? [])
        .map((item) => Map<String, dynamic>.from(item as Map))
        .toList();
    final alerts = (interpretation?['alerts'] as List<dynamic>? ?? [])
        .map((item) => item.toString())
        .toList();
    final notes = (interpretation?['quality_notes'] as List<dynamic>? ?? [])
        .map((item) => item.toString())
        .toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Análisis narrativo')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          const WorkspaceHeading(
            title: 'Observación microscópica',
            subtitle:
                'Registra tus observaciones por texto o dictado y revisa la interpretación.',
            icon: Icons.mic_none_outlined,
          ),
          Card(
            child: ListTile(
              leading: const CircleAvatar(child: Icon(Icons.person_outline)),
              title: Text(
                widget.patient.fullName,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: Text(
                '${widget.patient.age} años · ${widget.patient.gender}',
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (_orders.isNotEmpty)
            DropdownButtonFormField<String>(
              initialValue: _orderId ?? '',
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Orden relacionada (opcional)',
                prefixIcon: Icon(Icons.assignment_outlined),
              ),
              items: [
                const DropdownMenuItem<String>(
                  value: '',
                  child: Text('Sin orden específica'),
                ),
                ..._orders.map(
                  (order) => DropdownMenuItem<String>(
                    value: order.id,
                    child: Text(
                      'Orden ${order.id.substring(0, 8)} · ${order.status}',
                    ),
                  ),
                ),
              ],
              onChanged: (value) => setState(() {
                _orderId = value == null || value.isEmpty ? null : value;
                _draft = null;
                _confirmed = false;
              }),
            ),
          const SizedBox(height: 12),
          TextField(
            controller: _text,
            minLines: 6,
            maxLines: 12,
            maxLength: 5000,
            decoration: InputDecoration(
              labelText: 'Narración microscópica',
              alignLabelWithHint: true,
              hintText: 'Ejemplo: Veo glóbulos rojos con manchas blancas…',
              suffixIcon: Padding(
                padding: const EdgeInsets.only(bottom: 120),
                child: IconButton(
                  tooltip: _speech.isListening ? 'Detener dictado' : 'Dictar',
                  onPressed: _busy ? null : _toggleListening,
                  icon: Icon(
                    _speech.isListening ? Icons.stop_circle : Icons.mic,
                    color: _speech.isListening ? Colors.red : null,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: _busy ? null : _interpret,
            icon: const Icon(Icons.auto_awesome),
            label: Text(
              _busy ? 'Interpretando…' : 'Interpretar y resaltar hallazgos',
            ),
          ),
          const SizedBox(height: 16),
          if (interpretation != null) ...[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SectionHeading('Borrador para revisión'),
                    const SizedBox(height: 12),
                    Text(interpretation['summary']?.toString() ?? ''),
                    const SizedBox(height: 8),
                    Text(
                      'Motor: ${interpretation['engine'] == 'openai' ? 'IA contextual' : 'reglas locales de respaldo'}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            for (final finding in findings)
              Card(
                color: _priorityColor(
                  finding['priority']?.toString(),
                ).withValues(alpha: .08),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.priority_high,
                            color: _priorityColor(
                              finding['priority']?.toString(),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              finding['term']?.toString() ?? '',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(finding['interpretation']?.toString() ?? ''),
                      const SizedBox(height: 6),
                      Text(
                        finding['reason']?.toString() ?? '',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFF475569),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            if (alerts.isNotEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Alertas',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                      for (final alert in alerts)
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(
                            Icons.warning_amber,
                            color: Colors.orange,
                          ),
                          title: Text(alert),
                        ),
                    ],
                  ),
                ),
              ),
            if (notes.isNotEmpty)
              ExpansionTile(
                title: const Text('Datos que conviene completar'),
                children: [
                  for (final note in notes)
                    ListTile(
                      leading: const Icon(Icons.info_outline),
                      title: Text(note),
                    ),
                ],
              ),
            Card(
              color: const Color(0xFFFFFBEB),
              child: CheckboxListTile(
                value: _confirmed,
                onChanged: (value) =>
                    setState(() => _confirmed = value == true),
                title: const Text(
                  'Confirmo que revisé la transcripción y los hallazgos',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: const Text(
                  'La interpretación automática no sustituye la observación ni el criterio profesional. Solo se guardará después de esta confirmación.',
                ),
                controlAffinity: ListTileControlAffinity.leading,
              ),
            ),
            const SizedBox(height: 10),
            ElevatedButton.icon(
              onPressed: _busy || !_confirmed ? null : _save,
              icon: const Icon(Icons.verified_outlined),
              label: const Text('Validar y guardar'),
            ),
          ],
        ],
      ),
    );
  }

  Color _priorityColor(String? priority) => switch (priority) {
    'high' => Colors.red,
    'medium' => Colors.orange,
    _ => Colors.blueGrey,
  };
}
