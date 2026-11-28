class AgendaActivity {
  const AgendaActivity({
    required this.title,
    required this.type,
    required this.status,
    required this.localStart,
    required this.localEnd,
    required this.responsible,
  });

  factory AgendaActivity.fromJson(Map<String, dynamic> json) => AgendaActivity(
    title: json['titulo'] as String,
    type: json['tipo'] as String,
    status: json['estado'] as String,
    localStart: json['inicio_local'] as String,
    localEnd: json['fin_local'] as String,
    responsible: json['responsable'] as String?,
  );

  final String title;
  final String type;
  final String status;
  final String localStart;
  final String localEnd;
  final String? responsible;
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
