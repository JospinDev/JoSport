import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FavoriteTeam {
  const FavoriteTeam({required this.id, required this.name, this.logo, this.leagueSlug});

  factory FavoriteTeam.fromJson(Map<String, dynamic> j) => FavoriteTeam(
    id: j['id'] as String,
    name: j['name'] as String,
    logo: j['logo'] as String?,
    leagueSlug: j['league'] as String?,
  );

  final String id;
  final String name;
  final String? logo;
  final String? leagueSlug;

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'logo': logo, 'league': leagueSlug};
}

class FavoritesStore {
  FavoritesStore(this._prefs);
  final SharedPreferences _prefs;
  static const _key = 'favorite_teams_v1';

  static Future<FavoritesStore> load() async => FavoritesStore(await SharedPreferences.getInstance());

  List<FavoriteTeam> read() {
    final raw = _prefs.getString(_key);
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List).map((e) => FavoriteTeam.fromJson((e as Map).cast())).toList();
    } on Object {
      return [];
    }
  }

  Future<void> write(List<FavoriteTeam> teams) =>
      _prefs.setString(_key, jsonEncode(teams.map((t) => t.toJson()).toList()));
}

final favoritesStoreProvider = Provider<FavoritesStore>((ref) => throw UnimplementedError());

class FavoritesNotifier extends Notifier<List<FavoriteTeam>> {
  @override
  List<FavoriteTeam> build() => ref.read(favoritesStoreProvider).read();

  bool contains(String id) => state.any((t) => t.id == id);

  void toggle(FavoriteTeam team) {
    state = contains(team.id) ? state.where((t) => t.id != team.id).toList() : [...state, team];
    ref.read(favoritesStoreProvider).write(state);
  }
}

final favoritesProvider = NotifierProvider<FavoritesNotifier, List<FavoriteTeam>>(FavoritesNotifier.new);
