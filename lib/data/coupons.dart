import 'alerts.dart';
import 'leagues.dart';
import 'models.dart';
import 'prediction.dart';
import '../core/i18n.dart';

enum CouponKind {
  safe('Sûr', 'Les paris les plus probables'),
  balanced('Équilibré', 'Bonnes chances, meilleure cote'),
  bold('Audacieux', 'Grosse cote, plus de risque');

  const CouponKind(this._label, this._tagline);
  final String _label;
  final String _tagline;
  String get label => tr(_label);
  String get tagline => tr(_tagline);
}

enum LegResult { pending, won, lost, void_ }

/// One bet of a coupon, frozen when the coupon was made.
class CouponLeg {
  const CouponLeg({
    required this.matchId,
    required this.home,
    required this.away,
    required this.date,
    required this.code,
    required this.label,
    required this.p,
    this.odds,
    this.leagueSlug,
    this.leagueName,
    this.result = LegResult.pending,
    this.score,
  });

  factory CouponLeg.fromJson(Map<String, dynamic> j) => CouponLeg(
    matchId: j['id'] as String,
    home: j['home'] as String,
    away: j['away'] as String,
    date: DateTime.parse(j['date'] as String).toLocal(),
    code: j['code'] as String,
    label: j['label'] as String,
    p: (j['p'] as num).toDouble(),
    odds: (j['odds'] as num?)?.toDouble(),
    leagueSlug: j['slug'] as String?,
    leagueName: j['league'] as String?,
    result: LegResult.values.byName(j['result'] as String? ?? 'pending'),
    score: j['score'] as String?,
  );

  final String matchId, home, away, code, label;
  final DateTime date;
  final double p;

  /// Bookmaker odds when ESPN had them; otherwise [fairOdds] is used.
  final double? odds;
  final String? leagueSlug, leagueName;
  final LegResult result;

  /// Final score once settled ("2-1").
  final String? score;

  /// The odds the chance is worth, a bookmaker's margin taken off (for picks without real odds).
  double get fairOdds => odds ?? (0.94 / p).clamp(1.01, 50.0);

  CouponLeg settled(LegResult r, String? score) => CouponLeg(
    matchId: matchId,
    home: home,
    away: away,
    date: date,
    code: code,
    label: label,
    p: p,
    odds: odds,
    leagueSlug: leagueSlug,
    leagueName: leagueName,
    result: r,
    score: score,
  );

  Map<String, dynamic> toJson() => {
    'id': matchId,
    'home': home,
    'away': away,
    'date': date.toUtc().toIso8601String(),
    'code': code,
    'label': label,
    'p': p,
    'odds': odds,
    'slug': leagueSlug,
    'league': leagueName,
    'result': result.name,
    'score': score,
  };
}

enum CouponStatus { pending, won, lost }

class Coupon {
  const Coupon({
    required this.day,
    required this.kind,
    required this.legs,
    required this.created,
    this.notified = false,
  });

  factory Coupon.fromJson(Map<String, dynamic> j) => Coupon(
    day: DateTime.parse(j['day'] as String),
    kind: CouponKind.values.byName(j['kind'] as String),
    created: DateTime.parse(j['created'] as String).toLocal(),
    legs: [for (final l in j['legs'] as List) CouponLeg.fromJson((l as Map).cast())],
    notified: j['notified'] == true,
  );

  /// The day the coupon is for (local date, midnight).
  final DateTime day;
  final CouponKind kind;
  final DateTime created;
  final List<CouponLeg> legs;

  /// The result notification was sent.
  final bool notified;

  String get id => '${dayKey(day)}-${kind.name}';

  /// Chance that every leg wins (the model's numbers, legs taken as independent).
  double get chance => legs.fold(1.0, (acc, l) => l.result == LegResult.void_ ? acc : acc * l.p);

  /// Combined odds; [estimated] when a leg has no bookmaker odds.
  double get odds => legs.fold(1.0, (acc, l) => l.result == LegResult.void_ ? acc : acc * l.fairOdds);
  bool get estimated => legs.any((l) => l.odds == null);

  CouponStatus get status {
    if (legs.any((l) => l.result == LegResult.lost)) return CouponStatus.lost;
    if (legs.every((l) => l.result == LegResult.won || l.result == LegResult.void_)) return CouponStatus.won;
    return CouponStatus.pending;
  }

  int get settledCount => legs.where((l) => l.result != LegResult.pending).length;

  Coupon copyWith({List<CouponLeg>? legs, bool? notified}) =>
      Coupon(day: day, kind: kind, created: created, legs: legs ?? this.legs, notified: notified ?? this.notified);

  Map<String, dynamic> toJson() => {
    'day': dayKey(day),
    'kind': kind.name,
    'created': created.toUtc().toIso8601String(),
    'legs': [for (final l in legs) l.toJson()],
    'notified': notified,
  };
}

String dayKey(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

CouponLeg _leg(MatchSummary m, Pick p) => CouponLeg(
  matchId: m.id,
  home: m.home.team.name,
  away: m.away.team.name,
  date: m.date,
  code: p.code,
  label: p.label,
  p: p.p,
  odds: p.odds,
  leagueSlug: m.leagueSlug,
  leagueName: m.leagueName,
);

/// The day's three coupons, from matches not started yet at [now]; each match is used once per coupon.
/// Fewer coupons when there are not enough good picks.
/// The app's main competitions come first; the others only fill a coupon they cannot fill alone.
List<Coupon> buildCoupons(DateTime day, List<(MatchSummary, Prediction)> predictions, DateTime now) {
  final open = predictions.where((x) => x.$1.date.isAfter(now.add(const Duration(minutes: 10)))).toList();
  final main = _buildCoupons(day, [
    for (final x in open)
      if (leagueRank(x.$1.leagueId) < 999) x,
  ], now);
  final all = _buildCoupons(day, open, now);
  return [
    for (final k in CouponKind.values)
      ?(main.where((c) => c.kind == k).firstOrNull ?? all.where((c) => c.kind == k).firstOrNull),
  ];
}

List<Coupon> _buildCoupons(DateTime day, List<(MatchSummary, Prediction)> open, DateTime now) {
  final coupons = <Coupon>[];
  Coupon make(CouponKind k, Iterable<CouponLeg> legs) =>
      Coupon(day: day, kind: k, created: now, legs: legs.toList()..sort((a, b) => a.date.compareTo(b.date)));

  // Sûr: the three safest picks (75 % or more each).
  final safe = safestPicks(open).take(3).toList();
  if (safe.length >= 2) coupons.add(make(CouponKind.safe, [for (final (m, p) in safe) _leg(m, p.safest)]));

  // Équilibré: confident main picks with real value, best chance first.
  final balanced = open.where((x) => x.$2.confidence != Confidence.low && x.$2.main.p >= 0.58).toList()
    ..sort((a, b) => b.$2.main.p.compareTo(a.$2.main.p));
  final b = balanced.take(4).toList();
  if (b.length >= 3) coupons.add(make(CouponKind.balanced, [for (final (m, p) in b) _leg(m, p.main)]));

  // Audacieux: outright wins (1 or 2) between 45 and 70 %, the best value first, five legs.
  Pick? win(Prediction p) {
    final w = p.home >= p.away ? p.pick('1') : p.pick('2');
    return w.p >= 0.45 && w.p <= 0.7 ? w : null;
  }

  final bold = [
    for (final (m, p) in open)
      if (win(p) case final w?) (m, w),
  ]..sort((x, y) => (y.$2.p * (y.$2.odds ?? 0.94 / y.$2.p)).compareTo(x.$2.p * (x.$2.odds ?? 0.94 / x.$2.p)));
  final bl = bold.take(5).toList();
  if (bl.length >= 4) coupons.add(make(CouponKind.bold, [for (final (m, w) in bl) _leg(m, w)]));
  return coupons;
}

/// Settles one leg from the final score of its match (90 minutes plus extra time as ESPN counts it);
/// a postponed or cancelled match is void. Null while the match is not over.
CouponLeg? settleLeg(CouponLeg leg, MatchSummary m) {
  if (m.isCancelled) return leg.settled(LegResult.void_, null);
  if (m.state != MatchState.post) return null;
  final h = int.tryParse(m.home.score ?? ''), a = int.tryParse(m.away.score ?? '');
  if (h == null || a == null) return null;
  final won = switch (leg.code) {
    '1' => h > a,
    'X' => h == a,
    '2' => a > h,
    '1X' => h >= a,
    'X2' => a >= h,
    '12' => h != a,
    '+1.5' => h + a >= 2,
    '+2.5' => h + a >= 3,
    '-2.5' => h + a <= 2,
    '-3.5' => h + a <= 3,
    'BTTS' => h > 0 && a > 0,
    'NOBTTS' => h == 0 || a == 0,
    _ => false,
  };
  return leg.settled(won ? LegResult.won : LegResult.lost, '$h-$a');
}

String oddsText(Coupon c) => '${c.estimated ? '≈ ' : ''}${oddsFr(c.odds)}';

/// "Coupon Sûr gagné" or "perdu", with its odds.
Alert couponAlert(Coupon c) {
  final won = c.status == CouponStatus.won;
  final lostLeg = c.legs.where((l) => l.result == LegResult.lost).firstOrNull;
  return Alert(
    'coupon:${c.id}',
    AlertKind.coupons,
    won ? tr('✅ Coupon {0} gagné · cote {1}', [c.kind.label, oddsText(c)]) : tr('❌ Coupon {0} perdu', [c.kind.label]),
    won
        ? tr('{0} paris sur {1} passés', [c.legs.length, c.legs.length])
        : lostLeg == null
        ? ''
        : '${lostLeg.home} – ${lostLeg.away} ${lostLeg.score ?? ''} : ${lostLeg.label}',
    route: '/coupons',
  );
}

/// The simulated stake on every coupon, for the record (no real money).
const couponStake = 1000;

/// "+4 300 FBu", "−2 000 FBu".
String fbu(num v, {bool sign = true}) {
  final n = v.round().abs().toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => ' ');
  return '${!sign || v.round() == 0
      ? ''
      : v > 0
      ? '+'
      : '−'}$n FBu';
}

/// Monday 00:00 of the week of [d].
DateTime weekStart(DateTime d) => DateTime(d.year, d.month, d.day - (d.weekday - 1));

/// The record of a set of coupons: results, per kind, simulated gain at [couponStake] each, streak, days.
class CouponStats {
  CouponStats(Iterable<Coupon> coupons) {
    final settled = coupons.where((c) => c.status != CouponStatus.pending).toList()
      ..sort((a, b) => a.day != b.day ? a.day.compareTo(b.day) : a.kind.index.compareTo(b.kind.index));
    pending = coupons.length - settled.length;
    for (final c in settled) {
      final w = c.status == CouponStatus.won;
      if (w) {
        won++;
        gain += couponStake * (c.odds - 1);
      } else {
        lost++;
        gain -= couponStake;
      }
      final k = perKind[c.kind] ?? (0, 0);
      perKind[c.kind] = w ? (k.$1 + 1, k.$2) : (k.$1, k.$2 + 1);
      final d = days[c.day] ?? (0, 0);
      days[c.day] = w ? (d.$1 + 1, d.$2) : (d.$1, d.$2 + 1);
    }
    for (final c in settled.reversed) {
      final w = c.status == CouponStatus.won;
      if (streak == 0) {
        streak = w ? 1 : -1;
      } else if (w == streak > 0) {
        streak += w ? 1 : -1;
      } else {
        break;
      }
    }
  }

  int won = 0, lost = 0, pending = 0;

  /// Simulated gain in FBu.
  double gain = 0;

  /// Won (positive) or lost (negative) coupons in a row, latest first.
  int streak = 0;

  /// (won, lost) per kind and per day.
  final perKind = <CouponKind, (int, int)>{};
  final days = <DateTime, (int, int)>{};

  int get settled => won + lost;
  double? get rate => settled == 0 ? null : won / settled;
}

/// The Monday summary of the week before [now] (null when no coupon of that week was settled).
Alert? weekAlert(List<Coupon> coupons, DateTime now) {
  final end = weekStart(now), start = end.subtract(const Duration(days: 7));
  final s = CouponStats(coupons.where((c) => !c.day.isBefore(start) && c.day.isBefore(end)));
  if (s.settled == 0) return null;
  return Alert(
    'couponweek:${dayKey(start)}',
    AlertKind.coupons,
    s.won > 1
        ? tr('Ta semaine JoSport : {0} coupons gagnés sur {1}', [s.won, s.settled])
        : tr('Ta semaine JoSport : {0} coupon gagné sur {1}', [s.won, s.settled]),
    tr('Gain simulé ({0} par coupon) : {1}', [fbu(couponStake, sign: false), fbu(s.gain)]),
    route: '/coupons',
  );
}
