import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/api.dart';
import '../data/leagues.dart';
import '../data/models.dart';
import '../state/favorites.dart';
import '../core/i18n.dart';

/// Feeds the Android home screen widget: the list is saved where the widget reads it
/// ("widget_matches_v1"), and the widget refreshes the scores by itself afterwards.
class HomeWidget {
  static const _channel = MethodChannel('josport/widget');
  static const _key = 'widget_matches_v1';
  static String? _last;

  static Future<void> push(SharedPreferences prefs, String title, List<MatchSummary> matches) async {
    final body = {
      'lang': Lang.current.name,
      'title': title,
      'matches': [
        for (final m in matches)
          {
            'id': m.id,
            'slug': m.leagueSlug,
            'h': m.home.team.shortName ?? m.home.team.name,
            'a': m.away.team.shortName ?? m.away.team.name,
            'hl': m.home.team.logo,
            'al': m.away.team.logo,
            't': m.date.millisecondsSinceEpoch,
            's': switch (m.state) {
              MatchState.pre => 'pre',
              MatchState.live => 'in',
              MatchState.post => 'post',
            },
            'hs': m.home.score,
            'as': m.away.score,
            'c': m.isCancelled
                ? tr('Reporté')
                : switch (m.state) {
                    MatchState.live => m.clock,
                    MatchState.post => tr('FIN'),
                    MatchState.pre => '',
                  },
          },
      ],
    };
    final text = jsonEncode(body);
    if (text == _last) return;
    _last = text;
    await prefs.setString(_key, jsonEncode({...body, 'stamp': DateTime.now().millisecondsSinceEpoch}));
    try {
      await _channel.invokeMethod<void>('update');
    } on Object {
      // No widget support (tests, other platforms).
    }
  }
}

/// What the widget shows: the favourite teams' live, latest or next match; otherwise the day's big matches.
Future<(String, List<MatchSummary>)> widgetMatches(List<FavoriteTeam> favorites, DateTime now) async {
  final api = Api.instance;
  int order(MatchSummary m) => switch (m.state) {
    MatchState.live => 0,
    MatchState.pre => 1,
    MatchState.post => 2,
  };

  if (favorites.isNotEmpty) {
    final picked = <String, MatchSummary>{};
    await Future.wait(
      favorites.take(6).map((t) async {
        try {
          final (next, past) = await (
            api.teamSchedule(t.id, upcoming: true),
            api.teamSchedule(t.id, upcoming: false),
          ).wait;
          final last = past.firstOrNull;
          final upcoming = next.where((m) => !m.isCancelled && m.state != MatchState.post).firstOrNull;
          // The result stays until the next day; then the next match.
          final m = last != null && (last.state == MatchState.live || now.difference(last.date).inHours < 14)
              ? last
              : upcoming ?? last;
          if (m != null) picked[m.id] = m;
        } on Object {
          // Skipped when offline.
        }
      }),
    );
    if (picked.isNotEmpty) {
      final list = picked.values.toList()
        ..sort((a, b) => order(a) != order(b) ? order(a).compareTo(order(b)) : a.date.compareTo(b.date));
      return (tr('Mes équipes'), list.take(4).toList());
    }
  }

  for (final day in [now, now.add(const Duration(days: 1))]) {
    final all = (await api.matchesOfDay(day))
        .where((m) => !m.isCancelled && leagueRank(m.leagueId) < 999 && (day != now || m.state != MatchState.post))
        .toList();
    if (all.isEmpty) continue;
    all.sort(
      (a, b) => order(a) != order(b)
          ? order(a).compareTo(order(b))
          : leagueRank(a.leagueId) != leagueRank(b.leagueId)
          ? leagueRank(a.leagueId).compareTo(leagueRank(b.leagueId))
          : a.date.compareTo(b.date),
    );
    return (day == now ? tr('Matchs du jour') : tr('Matchs de demain'), all.take(4).toList());
  }
  return ('JoSport', const <MatchSummary>[]);
}
