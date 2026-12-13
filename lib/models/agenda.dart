class AgendaReminder {
  const AgendaReminder({required this.title, required this.localStart});

  factory AgendaReminder.fromJson(Map<String, dynamic> json) => AgendaReminder(
    title: json['titulo'] as String,
    localStart: json['inicio_local'] as String,
  );

  final String title;
  final String localStart;
}

class AgendaActivity {
  const AgendaActivity({
    required this.title,
    required this.type,
    required this.status,
    required this.localStart,
    required this.localEnd,
    required this.responsible,
    this.equipment,
    this.maintenanceDate,
  });

  factory AgendaActivity.fromJson(Map<String, dynamic> json) => AgendaActivity(
    title: json['titulo'] as String,
    type: json['tipo'] as String,
    status: json['estado'] as String,
    localStart: json['inicio_local'] as String,
    localEnd: json['fin_local'] as String,
    responsible: json['responsable'] as String?,
    equipment: json['equipo'] as String?,
    maintenanceDate: json['fecha_mantenimiento'] as String?,
  );

  final String title;
  final String type;
  final String status;
  final String localStart;
  final String localEnd;
  final String? responsible;
  final String? equipment;
  final String? maintenanceDate;

  String get typeLabel => switch (type) {
    'cita' => 'Cita clínica',
    'mantenimiento_equipo' => 'Mantenimiento',
    _ => 'Pendiente interno',
  };

  String get statusLabel => switch (status) {
    'pendiente' => 'Pendiente',
    'realizado' => 'Realizado',
    _ => status,
  };

  String? get maintenanceDayLabel =>
      maintenanceDate?.split('-').reversed.join('/');
}

class AgendaPage {
  const AgendaPage({
    required this.activities,
    required this.laboratory,
    required this.zone,
    required this.from,
    required this.to,
    required this.page,
    required this.perPage,
    required this.total,
  });

  factory AgendaPage.fromResponse(
    Map<String, dynamic> response, {
    required String laboratoryId,
    required int requestedPage,
    String? from,
    String? to,
  }) {
    final meta = response['meta'] as Map<String, dynamic>;
    final page = meta['pagina'] as int;
    final perPage = meta['por_pagina'] as int;
    final total = meta['total'] as int;
    final start = meta['desde'] as String;
    final end = meta['hasta'] as String;
    if (meta['tenant_id'] != laboratoryId ||
        page != requestedPage ||
        (from != null && start != from) ||
        (to != null && end != to) ||
        perPage < 1 ||
        total < 0) {
      throw const FormatException('La agenda no coincide con la consulta.');
    }

    return AgendaPage(
      activities: (response['data'] as List<dynamic>)
          .map(
            (activity) =>
                AgendaActivity.fromJson(activity as Map<String, dynamic>),
          )
          .toList(growable: false),
      laboratory: meta['laboratorio'] as String,
      zone: meta['zona_horaria'] as String,
      from: start,
      to: end,
      page: page,
      perPage: perPage,
      total: total,
    );
  }

  final List<AgendaActivity> activities;
  final String laboratory;
  final String zone;
  final String from;
  final String to;
  final int page;
  final int perPage;
  final int total;

  bool get hasNext => page * perPage < total;
}

typedef AgendaOption = ({String id, String label});

class AgendaOptions {
  const AgendaOptions({
    required this.zone,
    required this.staff,
    required this.equipment,
  });

  factory AgendaOptions.fromResponse(
    Map<String, dynamic> response, {
    required String laboratoryId,
  }) {
    final meta = response['meta'] as Map<String, dynamic>;
    final data = response['data'] as Map<String, dynamic>;
    if (meta['tenant_id'] != laboratoryId) {
      throw const FormatException(
        'Las opciones pertenecen a otro laboratorio.',
      );
    }

    List<AgendaOption> parse(String key) {
      final rows = data[key] as List<dynamic>;
      final seen = <String>{};
      return rows
          .map((row) {
            final value = row as Map<String, dynamic>;
            final id = value['id'] as String;
            final label = value['nombre'] as String;
            if (id.isEmpty || label.trim().isEmpty || !seen.add(id)) {
              throw const FormatException('Opción inválida.');
            }
            return (id: id, label: label);
          })
          .toList(growable: false);
    }

    return AgendaOptions(
      zone: meta['zona_horaria'] as String,
      staff: parse('responsables'),
      equipment: parse('equipos'),
    );
  }

  final String zone;
  final List<AgendaOption> staff;
  final List<AgendaOption> equipment;
}
