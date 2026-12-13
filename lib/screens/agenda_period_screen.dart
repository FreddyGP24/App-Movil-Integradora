import 'package:flutter/material.dart';
import '../widgets/workspace.dart';

import '../models/agenda.dart';
import '../services/app_controller.dart';
import '../widgets/laboratory_query.dart';

class AgendaPeriodScreen extends StatefulWidget {
  const AgendaPeriodScreen({super.key, required this.controller});

  final AppController controller;

  @override
  State<AgendaPeriodScreen> createState() => _AgendaPeriodScreenState();
}

class _AgendaPeriodScreenState extends State<AgendaPeriodScreen> {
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
    return Scaffold(
      appBar: AppBar(title: const Text('Agenda por periodo')),
      body: NestedScrollView(
        headerSliverBuilder: (context, innerBoxIsScrolled) => [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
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
          ),
        ],
        body: LaboratoryQuery<AgendaPage>(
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
                Text('${result.laboratory} · ${result.zone}'),
                Text(
                  result.from == result.to
                      ? result.from
                      : '${result.from} – ${result.to}',
                ),
                const SizedBox(height: 12),
                if (result.activities.isEmpty)
                  const Text('Sin citas ni pendientes en este periodo.'),
                const SectionHeading('Actividades del periodo'),
                for (final activity in result.activities)
                  WorkspaceRecord(
                    icon: Icons.event_note_outlined,
                    title: Text(activity.title),
                    subtitle: [
                      '${activity.typeLabel} · ${activity.statusLabel}',
                      if (activity.maintenanceDayLabel case final date?) ...[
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
    );
  }
}
