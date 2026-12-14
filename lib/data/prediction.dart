import 'dart:math' as math;

import 'models.dart';
import '../core/i18n.dart';

/// A bet with its probability and, when ESPN shows it, the bookmaker's decimal odds.
class Pick {
  const Pick(this.code, this.label, this.p, {this.odds});

  /// 1, X, 2, 1X, X2, 12, +1.5, +2.5, -2.5, -3.5, BTTS or NOBTTS.
  final String code;
  final String label;
  final double p;
  final double? odds;
}

enum Confidence { high, medium, low }

/// Where the numbers come from, from the most to the least reliable.
enum PredictionBasis { statsAndOdds, odds, stats, form }

class Prediction {
  const Prediction({
    required this.home,
    required this.draw,
    required this.away,
    required this.modelHome,
    required this.modelAway,
    required this.marketHome,
    required this.marketAway,
    required this.xgHome,
    required this.xgAway,
    required this.over15,
    required this.over25,
    required this.over35,
    required this.btts,
    required this.scores,
    required this.picks,
    required this.main,
    required this.safest,
    required this.confidence,
    required this.basis,
    required this.analysis,
  });

  /// Final chances of a home win, a draw and an away win (they add up to 1).
  final double home, draw, away;

  /// The statistical model alone, and the bookmaker alone (margin removed), for the home and away wins.
  final double modelHome, modelAway;
  final double? marketHome, marketAway;

  /// Goals each team should score.
  final double xgHome, xgAway;
  final double over15, over25, over35, btts;

  /// Most likely scores: (home goals, away goals, probability).
  final List<(int, int, double)> scores;
  final List<Pick> picks;

  /// The pick that says the most about the match.
  final Pick main;

  /// The likeliest pick, for low-odds tickets ("paliers").
  final Pick safest;
  final Confidence confidence;
  final PredictionBasis basis;

  /// Plain French sentences explaining the numbers.
  final List<String> analysis;

  Pick pick(String code) => picks.firstWhere((p) => p.code == code);
}

/// Goals per team per match in the competition, from its table (1.35 when the season is too young).
double leagueGoalRate(List<StandingGroup> table) {
  var goals = 0, played = 0;
  for (final g in table) {
    for (final r in g.rows) {
      goals += r.goalsFor;
      played += r.played;
    }
  }
  return played < 20 ? 1.35 : goals / played;
}

StandingRow? standingRow(List<StandingGroup> table, String teamId) {
  for (final g in table) {
    for (final r in g.rows) {
      if (r.team.id == teamId) return r;
    }
  }
  return null;
}

/// Pre-match prediction. A Poisson model of the goals each team should score: attack and defence from the
/// table (pulled towards the league average while few matches are played), recent form, home advantage and
/// the Dixon-Coles correction of low scores. When ESPN has bookmaker odds they are blended in: the market
/// knows injuries, suspensions and line-ups that a table does not.
Prediction predictMatch(
  MatchSummary m, {
  List<StandingGroup> table = const [],
  List<TeamForm> form = const [],
  List<PastGame> h2h = const [],
}) {
  final rate = leagueGoalRate(table);
  final hr = standingRow(table, m.home.team.id), ar = standingRow(table, m.away.team.id);
  // Five matches of league-average play are added to each team: three games say little.
  const prior = 5;
  double strength(int goals, int played) => (goals + rate * prior) / (played + prior) / rate;
  final attH = hr == null ? 1.0 : strength(hr.goalsFor, hr.played);
  final defH = hr == null ? 1.0 : strength(hr.goalsAgainst, hr.played);
  final attA = ar == null ? 1.0 : strength(ar.goalsFor, ar.played);
  final defA = ar == null ? 1.0 : strength(ar.goalsAgainst, ar.played);
  final fH = _formFactor(m.home.form), fA = _formFactor(m.away.form);
  const homeAdvantage = 1.12;
  final lh = (rate * attH * defA * homeAdvantage * fH / fA).clamp(0.15, 4.5).toDouble();
  final la = (rate * attA * defH / homeAdvantage * fA / fH).clamp(0.15, 4.5).toDouble();
  final model = _markets(_grid(lh, la));

  // Bookmaker probabilities, without their margin.
  final o = m.odds;
  double? mh, md, ma, mOver;
  if (o != null && o.has1x2) {
    final ih = 1 / o.home!, id = 1 / o.draw!, ia = 1 / o.away!;
    final sum = ih + id + ia;
    mh = ih / sum;
    md = id / sum;
    ma = ia / sum;
  }
  final total = o != null && o.hasTotal && o.totalLine == 2.5;
  if (total) {
    final io = 1 / o.over!, iu = 1 / o.under!;
    mOver = io / (io + iu);
  }
  final hasStats = hr != null && ar != null && hr.played >= 3 && ar.played >= 3;
  final hasOdds = mh != null;
  final basis = hasStats && hasOdds
      ? PredictionBasis.statsAndOdds
      : hasOdds
      ? PredictionBasis.odds
      : hasStats
      ? PredictionBasis.stats
      : PredictionBasis.form;
  // The market is the better guide; the table still corrects it a little.
  final w = hasStats ? 0.6 : 0.85;
  double blend(double model, double? market) => market == null ? model : w * market + (1 - w) * model;
  var pH = blend(model.home, mh), pD = blend(model.draw, md), pA = blend(model.away, ma);
  final sum = pH + pD + pA;
  pH /= sum;
  pD /= sum;
  pA /= sum;
  final overTarget = mOver == null ? null : blend(model.over25, mOver);

  // Fit the goals to the blended chances (and over 2.5 when priced), so every market tells the same story.
  var gh = lh, ga = la;
  if (hasOdds || overTarget != null) {
    var ratio = 1.0, scale = 1.0;
    for (var round = 0; round < 5; round++) {
      ratio = _solve(0.2, 5, (r) {
        final g = _markets(_grid(lh * scale * r, la * scale / r));
        return g.home - g.away;
      }, pH - pA);
      if (overTarget != null) {
        scale = _solve(0.3, 3, (s) => _markets(_grid(lh * s * ratio, la * s / ratio)).over25, overTarget);
      }
    }
    gh = (lh * scale * ratio).clamp(0.1, 5).toDouble();
    ga = (la * scale / ratio).clamp(0.1, 5).toDouble();
  }
  final grid = _grid(gh, ga);
  final g = _markets(grid);
  final scores = <(int, int, double)>[
    for (var i = 0; i < grid.length; i++)
      for (var j = 0; j < grid.length; j++) (i, j, grid[i][j]),
  ]..sort((a, b) => b.$3.compareTo(a.$3));

  final home = m.home.team.short, away = m.away.team.short;
  final picks = [
    Pick('1', tr('Victoire {0}', [home]), pH, odds: o?.home),
    Pick('X', tr('Match nul'), pD, odds: o?.draw),
    Pick('2', tr('Victoire {0}', [away]), pA, odds: o?.away),
    Pick('1X', tr('{0} ou nul', [home]), pH + pD),
    Pick('X2', tr('{0} ou nul', [away]), pA + pD),
    Pick('12', tr('Pas de match nul'), pH + pA),
    Pick('+1.5', tr('Plus de 1,5 but'), g.over15),
    Pick('+2.5', tr('Plus de 2,5 buts'), g.over25, odds: total ? o.over : null),
    Pick('-2.5', tr('Moins de 2,5 buts'), 1 - g.over25, odds: total ? o.under : null),
    Pick('-3.5', tr('Moins de 3,5 buts'), 1 - g.over35),
    Pick('BTTS', tr('Les deux équipes marquent'), g.btts),
    Pick('NOBTTS', tr('Une équipe ne marque pas'), 1 - g.btts),
  ];
  Pick byCode(String c) => picks.firstWhere((p) => p.code == c);

  // The pick that says the most: a clear winner, else a double chance, else the goals.
  final favourite = pH >= pA ? byCode('1') : byCode('2');
  final cover = pH >= pA ? byCode('1X') : byCode('X2');
  final Pick main;
  final double edge; // above what such a pick usually has
  if (favourite.p >= 0.55) {
    main = favourite;
    edge = favourite.p - 0.45;
  } else if (cover.p >= 0.72) {
    main = cover;
    edge = cover.p - 0.66;
  } else if (g.over25 >= 0.58 || 1 - g.over25 >= 0.6 || g.btts >= 0.6) {
    main = g.over25 >= 0.58 ? byCode('+2.5') : (1 - g.over25 >= 0.6 ? byCode('-2.5') : byCode('BTTS'));
    edge = main.p - 0.5;
  } else {
    main = cover;
    edge = 0;
  }
  var confidence = edge >= 0.2 ? Confidence.high : (edge >= 0.1 ? Confidence.medium : Confidence.low);
  if (basis == PredictionBasis.form) confidence = Confidence.low;
  // A table alone, early in the season: never "high".
  if (basis == PredictionBasis.stats &&
      confidence == Confidence.high &&
      ((hr?.played ?? 0) < 8 || (ar?.played ?? 0) < 8)) {
    confidence = Confidence.medium;
  }
  const safeCodes = {'1', '2', '1X', 'X2', '12', '+1.5', '-3.5'};
  final safest = picks.where((p) => safeCodes.contains(p.code)).reduce((a, b) => b.p > a.p ? b : a);

  return Prediction(
    home: pH,
    draw: pD,
    away: pA,
    modelHome: model.home,
    modelAway: model.away,
    marketHome: mh,
    marketAway: ma,
    xgHome: gh,
    xgAway: ga,
    over15: g.over15,
    over25: g.over25,
    over35: g.over35,
    btts: g.btts,
    scores: scores.take(3).toList(),
    picks: picks,
    main: main,
    safest: safest,
    confidence: confidence,
    basis: basis,
    analysis: _analysis(m, hr, ar, form, h2h, (pH, pD, pA), (model.home, model.away), (mh, ma), gh, ga, scores),
  );
}

/// Recent form (ESPN "WDLWW", latest first) against 1.35 points a match: 8 % up or down at most.
double _formFactor(String? form) {
  final f = (form ?? '').toUpperCase().replaceAll(RegExp('[^WDL]'), '');
  if (f.isEmpty) return 1;
  var points = 0;
  for (final c in f.split('')) {
    points += c == 'W' ? 3 : (c == 'D' ? 1 : 0);
  }
  return (1 + 0.06 * (points / f.length - 1.35)).clamp(0.92, 1.08).toDouble();
}

List<double> _poisson(double lambda, int n) {
  var p = math.exp(-lambda);
  final out = <double>[];
  for (var k = 0; k < n; k++) {
    out.add(p);
    p *= lambda / (k + 1);
  }
  return out;
}

/// Chances of every score up to 10-10, with the Dixon-Coles correction (0-0 and 1-1 happen more often
/// than two independent Poisson laws say, 1-0 and 0-1 a little less).
List<List<double>> _grid(double lh, double la) {
  const n = 11, rho = -0.08;
  final ph = _poisson(lh, n), pa = _poisson(la, n);
  final g = [
    for (var i = 0; i < n; i++) [for (var j = 0; j < n; j++) ph[i] * pa[j]],
  ];
  g[0][0] *= 1 - lh * la * rho;
  g[0][1] *= 1 + lh * rho;
  g[1][0] *= 1 + la * rho;
  g[1][1] *= 1 - rho;
  var total = 0.0;
  for (final row in g) {
    for (final v in row) {
      total += v;
    }
  }
  return [
    for (final row in g) [for (final v in row) v / total],
  ];
}

({double home, double draw, double away, double over15, double over25, double over35, double btts}) _markets(
  List<List<double>> g,
) {
  var h = 0.0, d = 0.0, a = 0.0, o15 = 0.0, o25 = 0.0, o35 = 0.0, bt = 0.0;
  for (var i = 0; i < g.length; i++) {
    for (var j = 0; j < g.length; j++) {
      final p = g[i][j];
      if (i > j) {
        h += p;
      } else if (i == j) {
        d += p;
      } else {
        a += p;
      }
      if (i + j > 1) o15 += p;
      if (i + j > 2) o25 += p;
      if (i + j > 3) o35 += p;
      if (i > 0 && j > 0) bt += p;
    }
  }
  return (home: h, draw: d, away: a, over15: o15, over25: o25, over35: o35, btts: bt);
}

/// x in [lo, hi] where the increasing function f reaches target (bisection).
double _solve(double lo, double hi, double Function(double) f, double target) {
  for (var i = 0; i < 26; i++) {
    final mid = (lo + hi) / 2;
    if (f(mid) < target) {
      lo = mid;
    } else {
      hi = mid;
    }
  }
  return (lo + hi) / 2;
}

/// The safest picks of a day for low-odds tickets, safest first: 75 % or more, and not a low-confidence
/// prediction.
List<(MatchSummary, Prediction)> safestPicks(Iterable<(MatchSummary, Prediction)> list) =>
    list.where((x) => x.$2.safest.p >= 0.75 && x.$2.confidence != Confidence.low).toList()
      ..sort((a, b) => b.$2.safest.p.compareTo(a.$2.safest.p));

String pct(double p) => Lang.current == AppLang.en ? '${(p * 100).round()}%' : '${(p * 100).round()}\u00a0%';
String _dec(double v) => decimal(v, 1);
String oddsFr(double v) => decimal(v, 2);
String _rank(int r) => switch (Lang.current) {
  AppLang.fr => r == 1 ? '1er' : '${r}e',
  AppLang.es => '$r.º',
  AppLang.en =>
    '$r${r % 100 ~/ 10 == 1 ? 'th' : switch (r % 10) {
            1 => 'st',
            2 => 'nd',
            3 => 'rd',
            _ => 'th',
          }}',
};
String _n(int n, String word) => n > 1 ? tr('{0} ${word}s', [n]) : tr('{0} $word', [n]);
String _goals(double v) => v >= 2 ? tr('{0} buts', [_dec(v)]) : tr('{0} but', [_dec(v)]);

/// A short French sentence about a run of results (ESPN form, latest first), or null when nothing stands out.
String? formStreak(String team, String? form) {
  final f = (form ?? '').toUpperCase().replaceAll(RegExp('[^WDL]'), '');
  if (f.length < 3) return null;
  final wins = RegExp('^W+').firstMatch(f)?.group(0)?.length ?? 0;
  if (wins >= 3) return tr('{0} reste sur {1} victoires de suite.', [team, wins]);
  final losses = RegExp('^L+').firstMatch(f)?.group(0)?.length ?? 0;
  if (losses >= 2) return tr('{0} reste sur {1} défaites.', [team, losses]);
  final noWin = RegExp('^[DL]+').firstMatch(f)?.group(0)?.length ?? 0;
  if (noWin >= 4) return tr('{0} n’a plus gagné depuis {1} matchs.', [team, noWin]);
  if (!f.contains('L') && f.length >= 5) return tr('{0} est invaincu sur ses {1} derniers matchs.', [team, f.length]);
  return null;
}

List<String> _analysis(
  MatchSummary m,
  StandingRow? hr,
  StandingRow? ar,
  List<TeamForm> form,
  List<PastGame> h2h,
  (double, double, double) final1x2,
  (double, double) model,
  (double?, double?) market,
  double xgH,
  double xgA,
  List<(int, int, double)> scores,
) {
  final home = m.home.team.short, away = m.away.team.short;
  final lines = <String>[];
  if (hr != null && ar != null) {
    lines.add(
      tr('{0} ({1}, {2} pts) reçoit {3} ({4}, {5} pts).', [
        home,
        _rank(hr.rank),
        hr.points,
        away,
        _rank(ar.rank),
        ar.points,
      ]),
    );
    if (hr.played > 0 && ar.played > 0) {
      lines.add(
        tr(
          '{0} marque {1} et en encaisse {2} par match ({3} V, {4} N, {5} D) ; {6} : {7} et {8} ({9} V, {10} N, {11} D).',
          [
            home,
            _goals(hr.goalsFor / hr.played),
            _dec(hr.goalsAgainst / hr.played),
            hr.won,
            hr.drawn,
            hr.lost,
            away,
            _dec(ar.goalsFor / ar.played),
            _dec(ar.goalsAgainst / ar.played),
            ar.won,
            ar.drawn,
            ar.lost,
          ],
        ),
      );
    }
    final notes = [
      if (hr.noteText != null) tr('{0} est en zone « {1} »', [home, standingNoteFr(hr.noteText!)]),
      if (ar.noteText != null) tr('{0} en zone « {1} »', [away, standingNoteFr(ar.noteText!)]),
    ];
    if (notes.isNotEmpty) lines.add(tr('Enjeu : {0}.', [notes.join(', ')]));
  }
  for (final (team, f) in [(home, m.home.form), (away, m.away.form)]) {
    final streak = formStreak(team, f);
    if (streak != null) lines.add(streak);
  }
  for (final tf in form) {
    var gf = 0, gaSum = 0, n = 0;
    for (final g in tf.games) {
      final hs = int.tryParse(g.homeScore ?? ''), as_ = int.tryParse(g.awayScore ?? '');
      if (hs == null || as_ == null) continue;
      final atHome = g.atVs != '@';
      gf += atHome ? hs : as_;
      gaSum += atHome ? as_ : hs;
      n++;
    }
    if (n >= 3) {
      lines.add(
        tr('Sur ses {0} derniers matchs, {1} a marqué {2} et en a encaissé {3}.', [
          n,
          tf.team.short,
          _n(gf, 'but'),
          gaSum,
        ]),
      );
    }
  }
  if (h2h.isNotEmpty) {
    var w = 0, d = 0, l = 0;
    for (final g in h2h) {
      final hs = int.tryParse(g.homeScore ?? ''), as_ = int.tryParse(g.awayScore ?? '');
      if (hs == null || as_ == null) continue;
      final ours = g.home?.id == m.home.team.id ? hs : as_, theirs = g.home?.id == m.home.team.id ? as_ : hs;
      if (ours > theirs) {
        w++;
      } else if (ours == theirs) {
        d++;
      } else {
        l++;
      }
    }
    if (w + d + l > 0) {
      lines.add(
        tr('Face-à-face récents : {0} pour {1}, {2}, {3} pour {4}.', [
          _n(w, 'victoire'),
          home,
          _n(d, 'nul'),
          _n(l, 'victoire'),
          away,
        ]),
      );
    }
  }
  final top = scores.first;
  lines.add(
    tr('Buts attendus : {0} pour {1}, {2} pour {3}. Score le plus probable : {4}-{5} ({6}).', [
      _dec(xgH),
      home,
      _dec(xgA),
      away,
      top.$1,
      top.$2,
      pct(top.$3),
    ]),
  );
  final o = m.odds;
  if (o != null && o.has1x2 && market.$1 != null && market.$2 != null) {
    lines.add(
      tr('Cotes {0} : 1 à {1}, nul à {2}, 2 à {3}.', [
        o.provider ?? tr('du marché'),
        oddsFr(o.home!),
        oddsFr(o.draw!),
        oddsFr(o.away!),
      ]),
    );
    // Where the table and the bookmaker disagree, say so: it is where a bet can be worth it, or a trap.
    final (mh, ma) = (market.$1!, market.$2!);
    if (hr != null && ar != null) {
      if (model.$1 - mh > 0.08) {
        lines.add(tr('Les stats donnent {0} plus fort ({1}) que le marché ({2}).', [home, pct(model.$1), pct(mh)]));
      } else if (model.$2 - ma > 0.08) {
        lines.add(tr('Les stats donnent {0} plus fort ({1}) que le marché ({2}).', [away, pct(model.$2), pct(ma)]));
      } else if (mh - model.$1 > 0.08) {
        lines.add(
          tr('Le marché croit plus en {0} ({1}) que les stats ({2}) : absences adverses ?', [
            home,
            pct(mh),
            pct(model.$1),
          ]),
        );
      } else if (ma - model.$2 > 0.08) {
        lines.add(
          tr('Le marché croit plus en {0} ({1}) que les stats ({2}) : absences adverses ?', [
            away,
            pct(ma),
            pct(model.$2),
          ]),
        );
      }
    }
  }
  return lines;
}
