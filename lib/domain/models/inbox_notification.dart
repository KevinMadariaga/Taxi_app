/// Un push que llegó al teléfono, tal como se muestra en la campana.
class InboxNotification {
  const InboxNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.type,
    required this.date,
    this.entity = '',
    this.read = false,
  });

  final String id;
  final String title;
  final String body;
  final String type;
  final DateTime date;

  /// A qué se refiere (p. ej. el id de la promoción), para abrirlo al tocar.
  final String entity;
  final bool read;

  InboxNotification asRead() => InboxNotification(
    id: id,
    title: title,
    body: body,
    type: type,
    date: date,
    entity: entity,
    read: true,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'titulo': title,
    'cuerpo': body,
    'tipo': type,
    'fecha': date.millisecondsSinceEpoch,
    'entidad': entity,
    'leido': read,
  };

  static InboxNotification? fromJson(Object? json) {
    if (json is! Map) return null;
    final date = json['fecha'];
    if (date is! int) return null;
    return InboxNotification(
      id: '${json['id'] ?? ''}',
      title: '${json['titulo'] ?? ''}',
      body: '${json['cuerpo'] ?? ''}',
      type: '${json['tipo'] ?? ''}',
      date: DateTime.fromMillisecondsSinceEpoch(date),
      entity: '${json['entidad'] ?? ''}',
      read: json['leido'] == true,
    );
  }
}
