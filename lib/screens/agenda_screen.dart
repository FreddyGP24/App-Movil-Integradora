import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../models/agenda.dart';
import '../services/api_client.dart';
import '../services/app_controller.dart';
import '../widgets/common.dart';
import '../widgets/laboratory_query.dart';
import '../widgets/workspace.dart';
import 'agenda_create_screen.dart';
import 'agenda_period_screen.dart';

typedef _MonthAgenda = ({
  DateTime month,
  DateTime today,
  String zone,
  int total,
  Map<int, List<AgendaActivity>> byDay,
});

String _dateKey(DateTime date) => date.toIso8601String().split('T').first;

final _localDateTime = RegExp(
  r'^(\d{2})/(\d{2})/(\d{4}) (\d{2}):(\d{2})(?: |$)',
);

// Se representan fechas civiles en UTC para agruparlas sin usar la zona del teléfono.
DateTime _civilTime(String value) {
  final match = _localDateTime.firstMatch(value);
  if (match == null) throw const FormatException('Horario local inválido.');
  return DateTime.utc(
    int.parse(match[3]!),
    int.parse(match[2]!),
    int.parse(match[1]!),
    int.parse(match[4]!),
    int.parse(match[5]!),
  );
}

Map<int, List<AgendaActivity>> _groupByDay(
  DateTime month,
  List<AgendaActivity> activities,
) {
  final afterMonth = DateTime.utc(month.year, month.month + 1);
  final days = <int, List<AgendaActivity>>{};
  for (final activity in activities) {
    final maintenanceDate = activity.maintenanceDate;
    if (maintenanceDate != null) {
      final parsed = DateTime.parse(maintenanceDate);
      final day = DateTime.utc(parsed.year, parsed.month, parsed.day);
      if (!day.isBefore(month) && day.isBefore(afterMonth)) {
        (days[day.day] ??= []).add(activity);
      }
      continue;
    }

    final start = _civilTime(activity.localStart);
    final end = _civilTime(activity.localEnd);
    final firstDay = DateTime.utc(start.year, start.month, start.day);
    for (
      var day = firstDay.isBefore(month) ? month : firstDay;
      day.isBefore(afterMonth) && day.isBefore(end);
      day = day.add(const Duration(days: 1))
    ) {
      (days[day.day] ??= []).add(activity);
    }
  }
  return days;
}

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
  static const _background = AppTheme.canvas;
  static const _navy = AppTheme.ink;
  static const _appointment = AppTheme.info;
  static const _pending = AppTheme.primary;
  static const _maintenance = AppTheme.warning;

  static const _months = [
    'Enero',
    'Febrero',
    'Marzo',
    'Abril',
    'Mayo',
    'Junio',
    'Julio',
    'Agosto',
    'Septiembre',
    'Octubre',
    'Noviembre',
    'Diciembre',
  ];
  static const _week = ['Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb', 'Dom'];

  DateTime? _month;
  int? _selectedDay;

  Future<_MonthAgenda> _loadMonth(
    String laboratoryId,
    DateTime? requested,
  ) async {
    final controller = widget.controller;
    final version = controller.navigationVersion;
    final api = controller.labApi;

    void verifySession() {
      if (!mounted ||
          !identical(widget.controller, controller) ||
          !controller.authenticated ||
          controller.checkingSession ||
          controller.activeTenantId != laboratoryId ||
          controller.navigationVersion != version) {
        throw ApiException('El laboratorio o la sesión cambió.');
      }
    }

    final current = await api.agenda(laboratoryId: laboratoryId, page: 1);
    verifySession();
    final day = DateTime.parse(current.from);
    final today = DateTime.utc(day.year, day.month, day.day);
    final selectedMonth = requested ?? today;
    final month = DateTime.utc(selectedMonth.year, selectedMonth.month);
    final last = DateTime.utc(month.year, month.month + 1, 0);

    Future<AgendaPage> getPage(int page) {
      verifySession();
      return api.agenda(
        laboratoryId: laboratoryId,
        page: page,
        from: _dateKey(month),
        to: _dateKey(last),
      );
    }

    final firstPage = await getPage(1);
    final activities = [...firstPage.activities];
    final pages =
        (firstPage.total + firstPage.perPage - 1) ~/ firstPage.perPage;
    var hasNext = firstPage.hasNext;
    for (var page = 2; page <= pages && hasNext; page++) {
      final batch = await getPage(page);
      activities.addAll(batch.activities);
      hasNext = batch.hasNext;
    }
    verifySession();

    try {
      return (
        month: month,
        today: today,
        zone: firstPage.zone,
        total: firstPage.total,
        byDay: _groupByDay(month, activities),
      );
    } on FormatException {
      throw ApiException(
        'El servidor devolvió un horario de agenda inválido.',
        code: 'RESPUESTA_INVALIDA',
      );
    }
  }

  void _selectMonth(DateTime? month) {
    setState(() {
      _month = month;
      _selectedDay = null;
    });
  }

  Future<void> _createActivity(
    _MonthAgenda data,
    DateTime selected,
    Future<void> Function() reload,
  ) async {
    final controller = widget.controller;
    final version = controller.navigationVersion;
    final day = await Navigator.of(context).push<DateTime>(
      MaterialPageRoute(
        builder: (_) => AgendaCreateScreen(
          controller: controller,
          initialDay: selected,
          minimumDay: data.today,
        ),
      ),
    );
    if (day == null ||
        !mounted ||
        controller.navigationVersion != version ||
        !controller.authenticated ||
        controller.checkingSession) {
      return;
    }
    if (day.year == data.month.year && day.month == data.month.month) {
      setState(() => _selectedDay = day.day);
      await reload();
    } else {
      setState(() {
        _month = DateTime.utc(day.year, day.month);
        _selectedDay = day.day;
      });
    }
    if (mounted && controller.navigationVersion == version) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Actividad registrada.')));
    }
  }

  Color _typeColor(AgendaActivity activity) => switch (activity.type) {
    'cita' => _appointment,
    'mantenimiento_equipo' => _maintenance,
    _ => _pending,
  };

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final month = _month;

    return ColoredBox(
      color: _background,
      child: SafeArea(
        bottom: false,
        child: LaboratoryQuery<_MonthAgenda>(
          controller: controller,
          queryId: month == null ? 'agenda-hoy' : _dateKey(month),
          load: (tenant) => _loadMonth(tenant, month),
          builder: (context, data, reload) {
            final sameMonth =
                data.today.year == data.month.year &&
                data.today.month == data.month.month;
            final selected = _selectedDay ?? (sameMonth ? data.today.day : 1);
            final selectedDate = DateTime.utc(
              data.month.year,
              data.month.month,
              selected,
            );
            final activities = data.byDay[selected] ?? const <AgendaActivity>[];

            return RefreshIndicator(
              onRefresh: reload,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                children: [
                  WorkspaceHeading(
                    title: 'Agenda',
                    icon: Icons.calendar_month_outlined,
                    subtitle: data.zone,
                    action: TextButton(
                      onPressed: month == null && _selectedDay == null
                          ? null
                          : () => _selectMonth(null),
                      child: const Text('Hoy'),
                    ),
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (controller.authenticated)
                        FilledButton.icon(
                          onPressed: selectedDate.isBefore(data.today)
                              ? null
                              : () =>
                                    _createActivity(data, selectedDate, reload),
                          icon: const Icon(Icons.add),
                          label: const Text('Nueva actividad'),
                        ),
                      OutlinedButton.icon(
                        onPressed: () => Navigator.of(context).push<void>(
                          MaterialPageRoute(
                            builder: (_) =>
                                AgendaPeriodScreen(controller: controller),
                          ),
                        ),
                        icon: const Icon(Icons.date_range),
                        label: const Text('Ver por periodo'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _calendar(data, selected),
                  const SizedBox(height: 12),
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
                        color: AppTheme.warningSurface,
                        child: ListTile(
                          leading: const Icon(Icons.notifications_active),
                          title: Text(reminder.title),
                          subtitle: Text('Comienza ${reminder.localStart}'),
                        ),
                      ),
                  ],
                  const SizedBox(height: 8),
                  Text(
                    '$selected de ${_months[data.month.month - 1].toLowerCase()}',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  if (activities.isEmpty)
                    const EmptyState(
                      icon: Icons.event_available_outlined,
                      title: 'Sin actividades para este día',
                      message: 'Toca otra fecha del calendario.',
                    ),
                  for (final activity in activities) _activityCard(activity),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _calendar(_MonthAgenda data, int selected) {
    final month = data.month;
    final offset = month.weekday - DateTime.monday;
    final length = DateTime.utc(month.year, month.month + 1, 0).day;
    final cells = ((offset + length + 6) ~/ 7) * 7;

    return Card(
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 6, 8, 12),
        child: Column(
          children: [
            Row(
              children: [
                IconButton(
                  tooltip: 'Mes anterior',
                  onPressed: () =>
                      _selectMonth(DateTime.utc(month.year, month.month - 1)),
                  icon: const Icon(Icons.chevron_left),
                ),
                Expanded(
                  child: Text(
                    '${_months[month.month - 1]} ${month.year}',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  tooltip: 'Mes siguiente',
                  onPressed: () =>
                      _selectMonth(DateTime.utc(month.year, month.month + 1)),
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
            Text(
              '${data.total} ${data.total == 1 ? 'actividad' : 'actividades'} del mes',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                for (final label in _week)
                  Expanded(child: Text(label, textAlign: TextAlign.center)),
              ],
            ),
            const SizedBox(height: 4),
            GridView.count(
              crossAxisCount: 7,
              mainAxisSpacing: 2,
              crossAxisSpacing: 2,
              mainAxisExtent: MediaQuery.textScalerOf(context).scale(48),
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: EdgeInsets.zero,
              children: [
                for (var i = 0; i < cells; i++)
                  if (i < offset || i >= offset + length)
                    const SizedBox.shrink()
                  else
                    _dayCell(data, i - offset + 1, selected),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 12,
              runSpacing: 4,
              alignment: WrapAlignment.center,
              children: [
                _legend('Citas', _appointment),
                _legend('Pendientes', _pending),
                _legend('Mantenimientos', _maintenance),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _dayCell(_MonthAgenda data, int day, int selected) {
    final date = DateTime.utc(data.month.year, data.month.month, day);
    final isSelected = day == selected;
    final isToday = date == data.today;
    final activities = data.byDay[day] ?? const <AgendaActivity>[];
    final colors = activities.map(_typeColor).toSet();

    return Semantics(
      key: ValueKey('agenda-day-${_dateKey(date)}'),
      label:
          '${_dateKey(date)}, ${activities.length} ${activities.length == 1 ? 'actividad' : 'actividades'}',
      button: true,
      selected: isSelected,
      child: Material(
        color: isSelected
            ? AppTheme.mint
            : (isToday ? AppTheme.selection : Colors.transparent),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTheme.controlRadius),
          side: BorderSide(
            color: isSelected ? AppTheme.primary : Colors.transparent,
          ),
        ),
        child: InkWell(
          onTap: () => setState(() => _selectedDay = day),
          borderRadius: BorderRadius.circular(10),
          child: ExcludeSemantics(
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '$day',
                    style: TextStyle(
                      fontWeight: isToday || isSelected
                          ? FontWeight.w700
                          : FontWeight.w500,
                      color: isSelected ? AppTheme.primary : _navy,
                    ),
                  ),
                  if (colors.isNotEmpty)
                    Wrap(
                      spacing: 2,
                      alignment: WrapAlignment.center,
                      children: [for (final color in colors) _dot(color)],
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _dot(Color color) => Icon(Icons.circle, size: 6, color: color);

  Widget _legend(String label, Color color) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [_dot(color), const SizedBox(width: 4), Text(label)],
  );

  Widget _activityCard(AgendaActivity activity) {
    final maintenanceDate = activity.maintenanceDayLabel;
    return Card(
      color: Colors.white,
      child: ListTile(
        leading: Icon(
          maintenanceDate == null ? Icons.event_outlined : Icons.build_outlined,
          color: _typeColor(activity),
        ),
        title: Text(activity.title),
        subtitle: Text(
          [
            '${activity.typeLabel} · ${activity.statusLabel}',
            if (maintenanceDate != null)
              '$maintenanceDate · Sin hora asignada'
            else ...[
              'Inicio: ${activity.localStart}',
              'Fin: ${activity.localEnd}',
            ],
            if (activity.equipment case final equipment?) 'Equipo: $equipment',
            'Responsable: ${activity.responsible ?? 'Sin asignar'}',
          ].join('\n'),
        ),
      ),
    );
  }
}
