import 'models.dart';
import 'prediction.dart';
import '../core/i18n.dart';

/// The kinds of notifications, one Android channel each: the phone's settings can mute each one.
enum AlertKind {
  kickoff('kickoff', 'Coups d’envoi', 'Rappels 15 minutes avant les matchs de tes équipes et des matchs suivis', 2),
  goals('goals', 'Buts et résultats', 'Buts, buts annulés et scores finaux de tes équipes et des matchs suivis', 2),
  lives('lives', 'Directs gratuits', 'Matchs diffusés en direct et gratuitement par les chaînes officielles', 2),
  picks('picks', 'Pronos du jour', 'Les paris les plus sûrs du jour, chaque matin', 1),
  coupons('coupons', 'Coupons', 'Coupons JoSport gagnés ou perdus', 2),
  tracking('tracking', 'Suivi en direct', 'Le score des matchs suivis pendant qu’ils se jouent', 0);

  const AlertKind(this.channelId, this._label, this._description, this.level);
  final String channelId;
  final String _label;
  final String _description;
  String get label => tr(_label);
  String get description => tr(_description);

  /// 2: sound and pop-up, 1: sound, 0: silent.
  final int level;
}

/// A notification to show now ([at] null) or to schedule.
class Alert {
  const Alert(this.key, this.kind, this.title, this.body, {this.at, this.route});

  /// "kickoff:401878746", "score:401878746", "lives:29433780", "picks:20261211": the same key replaces the
  /// same notification.
  final String key;
  final AlertKind kind;
  final String title;
  final String body;
  final DateTime? at;

  /// Page opened by a tap ("/match/401878746?league=eng.1", "/live", "/predictions").
  final String? route;

  int get id => notifId(key);
}

/// Stable notification id for a key (FNV-1a, 31 bits).
int notifId(String key) {
  var h = 0x811c9dc5;
  for (final c in key.codeUnits) {
    h = ((h ^ c) * 0x01000193) & 0xffffffff;
  }
  return h & 0x7fffffff;
}

/// The kind of a scheduled notification, from the page it opens.
AlertKind? kindOfRoute(String? route) => switch (route) {
  final r? when r.startsWith('/match/') => AlertKind.kickoff,
  '/live' => AlertKind.lives,
  '/predictions' => AlertKind.picks,
  _ => null,
};

String hm(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

String matchRoute(String id, String? slug) =>
    Uri(path: '/match/$id', queryParameters: slug == null ? null : {'league': slug}).toString();

const kickoffLead = Duration(minutes: 15);
const liveLead = Duration(minutes: 5);

/// 15 minutes before kick-off.
Alert kickoffAlert({
  required String id,
  required String home,
  required String away,
  required DateTime date,
  String? league,
  String? slug,
}) => Alert(
  'kickoff:$id',
  AlertKind.kickoff,
  '$home – $away · ${hm(date)}',
  tr('{0}coup d’envoi dans 15 min', [league == null ? '' : '$league · ']),
  at: date.subtract(kickoffLead),
  route: matchRoute(id, slug),
);

/// 5 minutes before free official live streams that start at the same time.
Alert livesAlert(DateTime start, List<OfficialLive> group) {
  String name(OfficialLive l) => '${l.match?.home.team.name} – ${l.match?.away.team.name}';
  final key = 'lives:${start.millisecondsSinceEpoch ~/ 60000}';
  final at = start.subtract(liveLead);
  if (group.length == 1) {
    final l = group.first;
    final league = l.match?.leagueName;
    return Alert(
      key,
      AlertKind.lives,
      tr('🔴 {0} en direct gratuit', [name(l)]),
      '${league == null ? '' : '$league · '}${hm(start)} · ${l.video.channel}',
      at: at,
      route: '/live',
    );
  }
  return Alert(
    key,
    AlertKind.lives,
    tr('🔴 {0} matchs en direct gratuit · {1}', [group.length, hm(start)]),
    [for (final l in group) '${name(l)} (${l.video.channel})'].join('\n'),
    at: at,
    route: '/live',
  );
}

/// The morning digest at [at]: the day's three safest picks, among matches that start after it.
Alert? picksAlert(DateTime at, List<(MatchSummary, Prediction)> predictions) {
  final picks = safestPicks(predictions.where((x) => x.$1.date.isAfter(at))).take(3).toList();
  if (picks.isEmpty) return null;
  String two(int v) => v.toString().padLeft(2, '0');
  return Alert(
    'picks:${at.year}${two(at.month)}${two(at.day)}',
    AlertKind.picks,
    tr('Pronos du jour'),
    [for (final (m, p) in picks) '${m.home.team.short} – ${m.away.team.short} : ${p.safest.label} (${pct(p.safest.p)})']
        .join('\n'),
    at: at,
    route: '/predictions',
  );
}

int _score(MatchSide s) => int.tryParse(s.score ?? '') ?? 0;

/// What happened in [now] since [before] (the same match one poll earlier), as one notification: the final
/// score, else the latest goal (scorer and minute when ESPN has them), else a goal taken back.
Alert? scoreAlert(MatchSummary before, MatchSummary now) {
  if (now.state == MatchState.pre || before.state == MatchState.post || now.isCancelled) return null;
  final started = before.state != MatchState.pre;
  final h0 = started ? _score(before.home) : 0, a0 = started ? _score(before.away) : 0;
  final h1 = _score(now.home), a1 = _score(now.away);
  final home = now.home.team.name, away = now.away.team.name;
  final score = '$home $h1-$a1 $away';
  final key = 'score:${now.id}';
  final route = matchRoute(now.id, now.leagueSlug);

  final where = now.leagueName ?? '';
  if (now.state == MatchState.post) {
    final hs = int.tryParse(now.home.shootout ?? ''), as = int.tryParse(now.away.shootout ?? '');
    final extra = [
      if (hs != null && as != null && hs != as)
        tr('tirs au but {0}-{1}', [hs, as])
      else if (now.statusName.contains('AET') || now.statusName.endsWith('_ET'))
        tr('après prolongation'),
      if (where.isNotEmpty) where,
    ].join(' · ');
    return Alert(key, AlertKind.goals, tr('Terminé · {0}', [score]), extra, route: route);
  }

  if (h1 > h0 || a1 > a0) {
    // ESPN fills in the scorers a little after the score: name them only when the list is complete.
    final last = now.goals.length == h1 + a1 ? now.goals.lastOrNull : null;
    final who = last == null
        ? now.clock
        : '${last.player} ${last.minute}${last.penalty ? ' (pen.)' : ''}${last.ownGoal ? ' (c.s.c.)' : ''}';
    return Alert(
      key,
      AlertKind.goals,
      '⚽ $score',
      [if (who.isNotEmpty) who, if (where.isNotEmpty) where].join(' · '),
      route: route,
    );
  }
  if (h1 < h0 || a1 < a0) {
    return Alert(key, AlertKind.goals, tr('But annulé · {0}', [score]), where, route: route);
  }
  return null;
}

/// One line of the live tracker: "Arsenal 1-0 Chelsea · 67'" or "Arsenal – Chelsea à 21:00".
String trackerLine(MatchSummary m) {
  final home = m.home.team.short, away = m.away.team.short;
  if (m.state == MatchState.pre) return '$home – $away à ${hm(m.date)}';
  final time = m.statusName == 'STATUS_HALFTIME' ? 'mi-temps' : (m.state == MatchState.post ? tr('terminé') : m.clock);
  return '$home ${_score(m.home)}-${_score(m.away)} $away${time.isEmpty ? '' : ' · $time'}';
}
