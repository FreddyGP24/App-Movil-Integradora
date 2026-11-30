import 'package:flutter/material.dart';

import '../models/agenda.dart';
import '../services/app_controller.dart';
import '../widgets/laboratory_query.dart';

class AgendaScreen extends StatefulWidget {
  const AgendaScreen({
    super.key,
    required this.controller,
    this.reminders = const [],
  });

  final AppController controller;
  final List<AgendaReminder> reminders;

  @override
  State<AgendaScreen> createState() => _AgendaScreenState();
}

class _AgendaScreenState extends State<AgendaScreen> {
  DateTimeRange? _period;
  int _page = 1;

  String? _date(DateTime? value) => value?.toIso8601String().split('T').first;

  Future<void> _selectPeriod() async {
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(1900),
      lastDate: DateTime(2100, 12, 31),
      initialDateRange: _period,
      helpText: 'Selecciona el periodo',
      saveText: 'Consultar',
    );
    if (!mounted || range == null) return;

    final start = DateTime.utc(
      range.start.year,
      range.start.month,
      range.start.day,
    );
    final end = DateTime.utc(range.end.year, range.end.month, range.end.day);
    if (end.difference(start).inDays > 30) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Selecciona un periodo de hasta 31 días.'),
        ),
      );
      return;
    }
    _showPeriod(range);
  }

  void _showPeriod(DateTimeRange? range) {
    setState(() {
      _period = range;
      _page = 1;
    });
  }

  @override
  Widget build(BuildContext context) {
    final from = _date(_period?.start);
    final to = _date(_period?.end);
    final page = _page;
    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Agenda',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    OutlinedButton.icon(
                      icon: const Icon(Icons.date_range),
                      label: const Text('Elegir periodo'),
                      onPressed: _selectPeriod,
                    ),
                    if (_period != null)
                      TextButton(
                        onPressed: () => _showPeriod(null),
                        child: const Text('Hoy'),
                      ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: LaboratoryQuery<AgendaPage>(
              controller: widget.controller,
              queryId: '$from:$to:$page',
              load: (tenant) => widget.controller.labApi.agenda(
                laboratoryId: tenant,
                page: page,
                from: from,
                to: to,
              ),
              builder: (context, result, reload) => RefreshIndicator(
                onRefresh: reload,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                  children: [
                    if (widget.reminders.isNotEmpty) ...[
                      Semantics(
                        header: true,
                        liveRegion: true,
                        child: Text(
                          'Avisos de agenda',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      for (final reminder in widget.reminders)
                        Card(
                          color: Theme.of(context).colorScheme.primaryContainer,
                          child: ListTile(
                            leading: const Icon(Icons.notifications_active),
                            title: Text(reminder.title),
                            subtitle: Text('Comienza ${reminder.localStart}'),
                          ),
                        ),
                      const SizedBox(height: 16),
                    ],
                    Text('${result.laboratory} · ${result.zone}'),
                    Text(
                      result.from == result.to
                          ? result.from
                          : '${result.from} – ${result.to}',
                    ),
                    const SizedBox(height: 12),
                    if (result.activities.isEmpty)
                      const Text('Sin citas ni pendientes en este periodo.'),
                    for (final activity in result.activities)
                      Card(
                        child: ListTile(
                          title: Text(activity.title),
                          subtitle: Text(
                            [
                              '${activity.typeLabel} · ${activity.statusLabel}',
                              if (activity.maintenanceDayLabel
                                  case final date?) ...[
                                'Fecha $date · Sin hora asignada',
                              ] else ...[
                                'Inicio ${activity.localStart}',
                                'Fin ${activity.localEnd}',
                                if (activity.equipment case final equipment?)
                                  'Equipo $equipment',
                              ],
                              'Responsable ${activity.responsible ?? 'Sin asignar'}',
                            ].join('\n'),
                          ),
                        ),
                      ),
                    if (result.page > 1 || result.hasNext)
                      Wrap(
                        alignment: WrapAlignment.end,
                        spacing: 8,
                        children: [
                          TextButton(
                            onPressed: result.page > 1
                                ? () => setState(() => _page--)
                                : null,
                            child: const Text('Anterior'),
                          ),
                          TextButton(
                            onPressed: result.hasNext
                                ? () => setState(() => _page++)
                                : null,
                            child: const Text('Siguiente'),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
