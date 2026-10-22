class OrderListEntry {
  const OrderListEntry({
    required this.id,
    required this.folio,
    required this.status,
    required this.patientId,
    required this.patientName,
    required this.laboratoryId,
    required this.createdAt,
  });
  final String id;
  final String folio;
  final String status;
  final String patientId;
  final String patientName;
  final String laboratoryId;
  final DateTime createdAt;
  static const statuses = ['pendiente', 'parcial', 'completado', 'cancelado'];

  factory OrderListEntry.fromJson(
    Map<String, dynamic> json, {
    required String laboratoryId,
  }) {
    final laboratory = json['laboratorio'];
    final patient = json['paciente'];
    if (laboratory is! Map ||
        laboratory['id'] != laboratoryId ||
        patient is! Map ||
        !statuses.contains(json['estatus'])) {
      throw const FormatException('Contexto de orden inválido.');
    }
    final date = _text(json, 'fecha_creacion');
    if (!RegExp(r'(Z|[+-]\d{2}:\d{2})$').hasMatch(date)) {
      throw const FormatException('Fecha de orden inválida.');
    }
    return OrderListEntry(
      id: _text(json, 'id'),
      folio: _text(json, 'folio'),
      status: json['estatus'] as String,
      patientId: _text(patient, 'id'),
      patientName: _text(patient, 'nombre_completo'),
      laboratoryId: laboratoryId,
      createdAt: DateTime.parse(date),
    );
  }
}

String _text(Map json, String key) {
  final value = json[key];
  if (value is! String || value.trim().isEmpty) {
    throw const FormatException('Dato de orden inválido.');
  }
  return value;
}

class OrderPage {
  const OrderPage({
    required this.items,
    required this.page,
    required this.perPage,
    required this.total,
  });
  final List<OrderListEntry> items;
  final int page;
  final int perPage;
  final int total;
  bool get hasNext => page * perPage < total;

  factory OrderPage.fromJson(
    Map<String, dynamic> json, {
    required String laboratoryId,
    required int requestedPage,
  }) {
    final meta = json['meta'];
    final data = json['data'];
    if (data is! List ||
        meta is! Map ||
        meta['pagina'] != requestedPage ||
        requestedPage < 1 ||
        meta['por_pagina'] is! int ||
        (meta['por_pagina'] as int) < 1 ||
        (meta['por_pagina'] as int) > 100 ||
        meta['total'] is! int ||
        (meta['total'] as int) < 0 ||
        data.length > (meta['por_pagina'] as int)) {
      throw const FormatException('Paginación de órdenes inválida.');
    }
    final items = data.map((item) {
      if (item is! Map<String, dynamic>) {
        throw const FormatException('Orden inválida.');
      }
      return OrderListEntry.fromJson(item, laboratoryId: laboratoryId);
    }).toList();
    if (items.map((order) => order.id).toSet().length != items.length ||
        items.length > (meta['total'] as int)) {
      throw const FormatException('Listado de órdenes inválido.');
    }
    return OrderPage(
      items: List.unmodifiable(items),
      page: requestedPage,
      perPage: meta['por_pagina'] as int,
      total: meta['total'] as int,
    );
  }
}
