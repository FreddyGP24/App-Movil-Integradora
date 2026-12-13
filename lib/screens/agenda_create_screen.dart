import 'package:flutter/material.dart';

import '../models/agenda.dart';
import '../services/api_client.dart';
import '../services/app_controller.dart';

class AgendaCreateScreen extends StatefulWidget {
  const AgendaCreateScreen({
    super.key,
    required this.controller,
    required this.initialDay,
    required this.minimumDay,
  });

  final AppController controller;
  final DateTime initialDay;
  final DateTime minimumDay;

  @override
  State<AgendaCreateScreen> createState() => _AgendaCreateScreenState();
}

class _AgendaCreateScreenState extends State<AgendaCreateScreen> {
  final _form = GlobalKey<FormState>();
  final _reference = TextEditingController();
  late final String? _tenant = widget.controller.activeTenantId;
  late final String? _account = widget.controller.user?.id;
  late final int _version = widget.controller.navigationVersion;
  Future<AgendaOptions>? _options;
  late DateTime _start;
  late DateTime _end;
  String _type = 'cita';
  String? _responsible;
  String _equipment = '';
  bool _saving = false;
  List<String> _errors = const [];

  bool get _canUseSession {
    final controller = widget.controller;
    return _tenant != null &&
        _account != null &&
        controller.authenticated &&
        !controller.checkingSession &&
        controller.user?.id == _account &&
        controller.activeTenantId == _tenant &&
        controller.navigationVersion == _version;
  }

  @override
  void initState() {
    super.initState();
    final day = widget.initialDay;
    _start = DateTime.utc(day.year, day.month, day.day, 9);
    _end = _start.add(const Duration(hours: 1));
  }

  Future<AgendaOptions> _fetchOptions() =>
      widget.controller.labApi.agendaOptions(laboratoryId: _tenant!);

  @override
  void dispose() {
    _reference.dispose();
    super.dispose();
  }

  String _label(DateTime value) {
    final date = MaterialLocalizations.of(context).formatMediumDate(value);
    final time = TimeOfDay.fromDateTime(value).format(context);
    return '$date · $time';
  }

  Future<void> _pick({required bool start}) async {
    final current = start ? _start : _end;
    final minimum = start ? widget.minimumDay : _start;
    final day = await showDatePicker(
      context: context,
      initialDate: DateTime(current.year, current.month, current.day),
      firstDate: DateTime(minimum.year, minimum.month, minimum.day),
      lastDate: DateTime(current.year + 10, 12, 31),
      helpText: start ? 'Fecha de inicio' : 'Fecha de fin',
      cancelText: 'Cancelar',
      confirmText: 'Aceptar',
    );
    if (day == null || !mounted || !_canUseSession) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(current),
      helpText: start ? 'Hora de inicio' : 'Hora de fin',
      cancelText: 'Cancelar',
      confirmText: 'Aceptar',
    );
    if (time == null || !mounted || !_canUseSession) return;

    final value = DateTime.utc(
      day.year,
      day.month,
      day.day,
      time.hour,
      time.minute,
    );
    setState(() {
      if (start) {
        if (!value.isBefore(_end)) _end = value.add(const Duration(hours: 1));
        _start = value;
      } else {
        _end = value;
      }
      _errors = const [];
    });
  }

  Future<void> _save() async {
    if (_saving || !_canUseSession || !_form.currentState!.validate()) return;
    if (!_end.isAfter(_start)) {
      setState(() => _errors = ['El fin debe ser posterior al inicio.']);
      return;
    }

    setState(() {
      _saving = true;
      _errors = const [];
    });
    try {
      final day = await widget.controller.labApi.createAgendaActivity(
        laboratoryId: _tenant!,
        type: _type,
        reference: _reference.text.trim(),
        responsibleId: _responsible!,
        equipmentId: _equipment.isEmpty ? null : _equipment,
        start: _start,
        end: _end,
      );
      if (!mounted || !_canUseSession) return;
      Navigator.of(context).pop(day);
    } on ApiException catch (error) {
      if (!mounted || !_canUseSession) return;
      setState(() {
        _errors = error.errors.isEmpty
            ? [
                error.statusCode == null
                    ? 'No se pudo confirmar el registro. Revisa la Agenda antes de volver a guardar.'
                    : error.message,
              ]
            : error.errors.values
                  .expand((messages) => messages)
                  .toSet()
                  .toList();
      });
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _formBody(AgendaOptions options) {
    final isAppointment = _type == 'cita';
    return Form(
      key: _form,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Horario del laboratorio · ${options.zone}'),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            initialValue: _type,
            decoration: const InputDecoration(labelText: 'Tipo de actividad'),
            items: const [
              DropdownMenuItem(value: 'cita', child: Text('Cita clínica')),
              DropdownMenuItem(
                value: 'pendiente',
                child: Text('Pendiente interno'),
              ),
            ],
            onChanged: _saving
                ? null
                : (value) {
                    if (value == null || value == _type) return;
                    setState(() {
                      _type = value;
                      _reference.clear();
                      _errors = const [];
                    });
                  },
          ),
          const SizedBox(height: 16),
          TextFormField(
            key: ValueKey(_type),
            controller: _reference,
            enabled: !_saving,
            maxLength: isAppointment ? 40 : 254,
            decoration: InputDecoration(
              labelText: isAppointment ? 'Folio del paciente' : 'Título',
            ),
            validator: (value) => value == null || value.trim().isEmpty
                ? (isAppointment
                      ? 'Escribe el folio del paciente.'
                      : 'Escribe un título.')
                : null,
          ),
          const SizedBox(height: 12),
          if (options.staff.isEmpty)
            const Text('No hay personal activo disponible para asignar.'),
          DropdownButtonFormField<String>(
            initialValue: _responsible,
            decoration: const InputDecoration(labelText: 'Responsable'),
            isExpanded: true,
            items: [
              for (final option in options.staff)
                DropdownMenuItem(
                  value: option.id,
                  child: Text(option.label, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: _saving
                ? null
                : (value) => setState(() => _responsible = value),
            validator: (value) =>
                value == null ? 'Selecciona a la persona responsable.' : null,
          ),
          const SizedBox(height: 16),
          if (options.equipment.isNotEmpty) ...[
            DropdownButtonFormField<String>(
              initialValue: _equipment,
              decoration: const InputDecoration(labelText: 'Equipo opcional'),
              isExpanded: true,
              items: [
                const DropdownMenuItem(value: '', child: Text('Sin equipo')),
                for (final option in options.equipment)
                  DropdownMenuItem(
                    value: option.id,
                    child: Text(option.label, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: _saving
                  ? null
                  : (value) => setState(() => _equipment = value ?? ''),
            ),
            const SizedBox(height: 16),
          ],
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Inicio'),
            subtitle: Text(_label(_start)),
            trailing: const Icon(Icons.edit_calendar_outlined),
            onTap: _saving ? null : () => _pick(start: true),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Fin'),
            subtitle: Text(_label(_end)),
            trailing: const Icon(Icons.edit_calendar_outlined),
            onTap: _saving ? null : () => _pick(start: false),
          ),
          if (_errors.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  _errors.join('\n'),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _saving || options.staff.isEmpty ? null : _save,
            child: Text(_saving ? 'Guardando…' : 'Guardar actividad'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) => PopScope(
      canPop: !_saving,
      child: Scaffold(
        appBar: AppBar(title: const Text('Nueva actividad')),
        body: SafeArea(
          child: !_canUseSession
              ? const Center(child: Text('La sesión o el laboratorio cambió.'))
              : FutureBuilder<AgendaOptions>(
                  future: _options ??= _fetchOptions(),
                  builder: (context, snapshot) {
                    final options = snapshot.data;
                    if (snapshot.connectionState != ConnectionState.done) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    if (options != null) return _formBody(options);
                    final error = snapshot.error;
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              error is ApiException && error.statusCode == 404
                                  ? 'Esta versión del servidor todavía no permite agendar desde el móvil.'
                                  : error is ApiException
                                  ? error.message
                                  : 'No se pudo cargar el formulario.',
                              textAlign: TextAlign.center,
                            ),
                            TextButton(
                              onPressed: () =>
                                  setState(() => _options = _fetchOptions()),
                              child: const Text('Reintentar'),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ),
    ),
  );
}
