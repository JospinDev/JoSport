import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/models.dart';

/// The app's preferences, loaded before the first frame (main.dart provides them).
final prefsProvider = Provider<SharedPreferences>((ref) => throw UnimplementedError());

/// Which notifications the user wants. All on until switched off.
class AlertSettings {
  const AlertSettings({
    this.kickoff = true,
    this.goals = true,
    this.lives = true,
    this.picks = true,
    this.coupons = true,
  });

  factory AlertSettings.fromJson(Map<String, dynamic> j) => AlertSettings(
    kickoff: j['kickoff'] != false,
    goals: j['goals'] != false,
    lives: j['lives'] != false,
    picks: j['picks'] != false,
    coupons: j['coupons'] != false,
  );

  /// 15 minutes before the matches of favourite teams and followed matches.
  final bool kickoff;

  /// Goals, disallowed goals and final scores of the same matches.
  final bool goals;

  /// Free official live streams, 5 minutes before they start.
  final bool lives;

  /// The day's safest picks, at 10:00.
  final bool picks;

  /// JoSport's coupons, when they are won or lost.
  final bool coupons;

  AlertSettings copyWith({bool? kickoff, bool? goals, bool? lives, bool? picks, bool? coupons}) => AlertSettings(
    kickoff: kickoff ?? this.kickoff,
    goals: goals ?? this.goals,
    lives: lives ?? this.lives,
    picks: picks ?? this.picks,
    coupons: coupons ?? this.coupons,
  );

  Map<String, dynamic> toJson() => {
    'kickoff': kickoff,
    'goals': goals,
    'lives': lives,
    'picks': picks,
    'coupons': coupons,
  };

  @override
  bool operator ==(Object other) =>
      other is AlertSettings &&
      other.kickoff == kickoff &&
      other.goals == goals &&
      other.lives == lives &&
      other.picks == picks &&
      other.coupons == coupons;

  @override
  int get hashCode => Object.hash(kickoff, goals, lives, picks, coupons);
}

class AlertSettingsNotifier extends Notifier<AlertSettings> {
  static const _key = 'alert_settings_v1';

  @override
  AlertSettings build() {
    final raw = ref.read(prefsProvider).getString(_key);
    if (raw == null) return const AlertSettings();
    try {
      return AlertSettings.fromJson((jsonDecode(raw) as Map).cast());
    } on Object {
      return const AlertSettings();
    }
  }

  void set(AlertSettings s) {
    state = s;
    ref.read(prefsProvider).setString(_key, jsonEncode(s.toJson()));
  }
}

final alertSettingsProvider = NotifierProvider<AlertSettingsNotifier, AlertSettings>(AlertSettingsNotifier.new);

/// A match followed with the bell: kick-off reminder, goals and final score, like the favourite teams'.
class FollowedMatch {
  const FollowedMatch({
    required this.id,
    required this.home,
    required this.away,
    required this.date,
    this.leagueSlug,
    this.leagueName,
  });

  factory FollowedMatch.of(MatchSummary m) => FollowedMatch(
    id: m.id,
    home: m.home.team.name,
    away: m.away.team.name,
    date: m.date,
    leagueSlug: m.leagueSlug,
    leagueName: m.leagueName,
  );

  factory FollowedMatch.fromJson(Map<String, dynamic> j) => FollowedMatch(
    id: j['id'] as String,
    home: j['home'] as String,
    away: j['away'] as String,
    date: DateTime.parse(j['date'] as String).toLocal(),
    leagueSlug: j['league'] as String?,
    leagueName: j['leagueName'] as String?,
  );

  final String id;
  final String home;
  final String away;
  final DateTime date;
  final String? leagueSlug;
  final String? leagueName;

  Map<String, dynamic> toJson() => {
    'id': id,
    'home': home,
    'away': away,
    'date': date.toUtc().toIso8601String(),
    'league': leagueSlug,
    'leagueName': leagueName,
  };
}

class FollowedMatchesNotifier extends Notifier<List<FollowedMatch>> {
  static const _key = 'followed_matches_v1';

  /// Followed matches are dropped this long after kick-off.
  static const keep = Duration(hours: 12);

  @override
  List<FollowedMatch> build() {
    final raw = ref.read(prefsProvider).getString(_key);
    if (raw == null) return const [];
    try {
      final since = DateTime.now().subtract(keep);
      return [for (final e in jsonDecode(raw) as List) FollowedMatch.fromJson((e as Map).cast())]
          .where((f) => f.date.isAfter(since))
          .toList();
    } on Object {
      return const [];
    }
  }

  bool contains(String id) => state.any((f) => f.id == id);

  /// Follows or stops following; true when the match is now followed.
  bool toggle(MatchSummary m) {
    final follow = !contains(m.id);
    _save(follow ? [...state, FollowedMatch.of(m)] : state.where((f) => f.id != m.id).toList());
    return follow;
  }

  void remove(String id) => _save(state.where((f) => f.id != id).toList());

  /// The kick-off was moved: keeps the date in step.
  void update(MatchSummary m) {
    final i = state.indexWhere((f) => f.id == m.id);
    if (i < 0 || state[i].date == m.date) return;
    _save([...state]..[i] = FollowedMatch.of(m));
  }

  void _save(List<FollowedMatch> list) {
    state = list;
    ref.read(prefsProvider).setString(_key, jsonEncode([for (final f in list) f.toJson()]));
  }
}

final followedMatchesProvider = NotifierProvider<FollowedMatchesNotifier, List<FollowedMatch>>(
  FollowedMatchesNotifier.new,
);
