import 'package:flutter/foundation.dart';
import 'package:taxi_app/data/repositories/managed_user/managed_user_repository.dart';
import 'package:taxi_app/data/repositories/promotions/promotions_repository.dart';
import 'package:taxi_app/domain/models/managed_user.dart';
import 'package:taxi_app/domain/models/promotion.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/command.dart';
import 'package:taxi_app/utils/result.dart';

enum RecipientFilter { all, clients, drivers, unfinished }

/// Un mensaje del administrador: qué dice y a quién le llega.
class AdminMessageViewModel extends ChangeNotifier {
  AdminMessageViewModel({
    required PromotionsRepository promotions,
    required ManagedUserRepository users,
    Iterable<String> chosen = const [],
  }) : _promotions = promotions,
       _repository = users {
    send = Command1<int?, ({String title, String body})>(_send)
      ..addListener(notifyListeners);
    loadUsers = Command0(_load)..addListener(notifyListeners);
    _chosen.addAll(chosen);
  }

  /// Lo que acepta `enviarMensaje` (functions/index.js) de una vez.
  static const maxChosen = 500;

  final PromotionsRepository _promotions;
  final ManagedUserRepository _repository;

  /// Devuelve a cuántos les llegó, si se eligieron uno por uno.
  late final Command1<int?, ({String title, String body})> send;
  late final Command0<List<ManagedUser>> loadUsers;

  /// `null` = los elegidos uno por uno.
  PromotionAudience? _audience = PromotionAudience.clients;
  PromotionAudience? get audience => _audience;

  void setAudience(PromotionAudience? value) {
    _audience = value;
    send.clearResult();
    notifyListeners();
  }

  /// Lo que impidió enviar.
  String? get error => switch (send.result) {
    Error(:final error) => error is AppException ? error.message : '$error',
    _ => null,
  };

  /// Por qué no se puede enviar todavía; `null` si está listo.
  String? missing(String title, String body) {
    if (title.trim().isEmpty || body.trim().isEmpty) {
      return 'Escribe el título y el mensaje.';
    }
    if (_audience == null && _chosen.isEmpty) {
      return 'Elige al menos un usuario.';
    }
    return null;
  }

  Future<Result<int?>> _send(({String title, String body}) text) =>
      _promotions.sendMessage(
        title: text.title.trim(),
        body: text.body.trim(),
        audience: _audience,
        userIds: _audience == null ? _chosen.toList() : const [],
      );

  /// Lista para el siguiente.
  void clear() {
    _chosen.clear();
    send.clearResult();
    notifyListeners();
  }

  // --- Elegir uno por uno ---

  final _chosen = <String>{};
  int get chosenCount => _chosen.length;
  List<String> get chosen => _chosen.toList();
  bool isChosen(ManagedUser user) => _chosen.contains(user.id);

  void toggle(ManagedUser user) {
    if (!_chosen.remove(user.id) && _chosen.length < maxChosen) {
      _chosen.add(user.id);
    }
    notifyListeners();
  }

  bool get allListedChosen => listed.every(isChosen);

  /// Marca los que se ven con el filtro y la búsqueda, o los desmarca si ya
  /// estaban todos.
  void toggleListed() {
    if (allListedChosen) {
      _chosen.removeAll(listed.map((u) => u.id));
    } else {
      for (final user in listed) {
        if (_chosen.length >= maxChosen) break;
        _chosen.add(user.id);
      }
    }
    notifyListeners();
  }

  List<ManagedUser>? _users;
  bool get usersLoaded => _users != null;

  /// Al abrir la lista por primera vez.
  void openUsers() {
    if (_users == null && !loadUsers.running) loadUsers.execute();
  }

  Future<Result<List<ManagedUser>>> _load() async {
    final clients = await _repository.loadClients();
    if (clients is! Ok<List<ManagedUser>>) return clients;
    try {
      final drivers = await _repository.watchDrivers().first;
      final users = [
        for (final u in [...drivers, ...clients.value])
          if (!u.isDisabled) u,
      ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      _users = users;
      return Result.ok(users);
    } on Exception catch (e) {
      return Result.error(e);
    }
  }

  RecipientFilter _filter = RecipientFilter.all;
  RecipientFilter get filter => _filter;
  void setFilter(RecipientFilter value) {
    _filter = value;
    notifyListeners();
  }

  String _query = '';
  String get query => _query;
  void search(String value) {
    _query = value;
    notifyListeners();
  }

  List<ManagedUser> get listed => [
    for (final user in _users ?? const <ManagedUser>[])
      if (user.matches(_query) &&
          switch (_filter) {
            RecipientFilter.all => true,
            RecipientFilter.clients => !user.isDriver,
            RecipientFilter.drivers => user.isDriver,
            RecipientFilter.unfinished => isUnfinished(user),
          })
        user,
  ];

  static bool isUnfinished(ManagedUser user) =>
      !user.isDriver && !user.isRegistrationComplete;

  @override
  void dispose() {
    send.removeListener(notifyListeners);
    loadUsers.removeListener(notifyListeners);
    super.dispose();
  }
}
