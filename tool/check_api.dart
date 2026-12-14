// Checks every online source the app uses, against live data.
// Run from the project root: dart run tool/check_api.dart
// ignore_for_file: avoid_print
import 'dart:convert';

import 'package:josport/data/alerts.dart';
import 'package:josport/data/api.dart';
import 'package:josport/data/coupons.dart';
import 'package:josport/data/formation.dart';
import 'package:josport/data/highlights.dart';
import 'package:josport/data/leagues.dart';
import 'package:josport/data/models.dart';
import 'package:josport/data/prediction.dart';

var _failures = 0;

Future<void> check(String name, Future<void> Function() body) async {
  final sw = Stopwatch()..start();
  try {
    await body();
    print('OK  $name (${sw.elapsedMilliseconds} ms)\n');
  } catch (e, st) {
    _failures++;
    print('KO  $name: $e\n$st\n');
  }
}

Future<void> main() async {
  final api = Api.instance;

  await check('Matchs du jour (toutes compétitions)', () async {
    final list = await api.matchesOfDay(DateTime(2026, 12, 6));
    if (list.isEmpty) throw 'aucun match';
    final known = list.where((x) => leagueByEspnId(x.leagueId) != null).length;
    print('  06/12 : ${list.length} matchs, $known dans les ligues suivies');
    for (final x in list.take(4)) {
      print(
        '  [${x.leagueName}] ${x.home.team.name} ${x.home.score}-${x.away.score} ${x.away.team.name} '
        '${x.statusLabel} slug=${x.leagueSlug} buts=${x.goals.map((g) => '${g.player} ${g.minute}').join(', ')}',
      );
    }
    final today = await api.matchesOfDay(DateTime.now());
    print("  aujourd'hui : ${today.length} matchs, en direct=${today.where((x) => x.isLive).length}");
  });

  await check('Détail de match', () async {
    final d = await api.matchDetail('401879212', 'eng.1');
    print(
      '  ${d.match.home.team.name} ${d.match.home.score}-${d.match.away.score} ${d.match.away.team.name} | ${d.match.leagueName}',
    );
    print(
      '  chrono=${d.timeline.length} stats=${d.stats.length} compos=${d.lineups.length} h2h=${d.h2h.length} '
      'forme=${d.form.length} commentaire=${d.commentary.length} stade=${d.match.venue} ville=${d.city}',
    );
    print('  buteurs : ${d.match.goals.map((g) => "${g.minute} ${g.player}${g.ownGoal ? ' (csc)' : ''}").join(', ')}');
    if (d.match.goals.any((g) => g.player.isEmpty)) throw 'buteur sans nom';
    print(
      '  diffuseurs : ${d.broadcasts.map((b) => '${b.name}${b.streaming ? ' (streaming)' : ''} [${b.region}]').join(', ')}',
    );
    final ucl = await api.leagueMonth('uefa.champions', DateTime(2026, 12));
    print('  phases LDC : ${ucl.map((x) => x.round).toSet()}');
    for (final t in d.timeline.take(5)) {
      print('  ${t.minute} ${t.kind.name} ${t.primary} / ${t.secondary}');
    }
    for (final s in d.stats.take(3)) {
      print('  ${s.label}: ${s.home} - ${s.away}');
    }
    if (d.lineups.length != 2) throw 'compos manquantes';
    for (final lu in d.lineups) {
      final lines = formationLines(lu);
      print(
        '  ${lu.team.name} ${lu.formation}: '
        '${lines.map((l) => l.map((p) => '${p.shortName}(${p.position})').join(', ')).join('  |  ')}',
      );
      if (lines.length != (lu.formation?.split('-').length ?? 0) + 1) throw 'formation mal découpée';
    }
    print(
      '  h2h : ${d.h2h.take(2).map((g) => '${g.home?.name} ${g.homeScore}-${g.awayScore} ${g.away?.name}').join(' ; ')}',
    );
    print('  forme : ${d.form.map((f) => '${f.team.name} ${f.games.map((g) => g.result).join()}').join(' ; ')}');
  });

  await check('Classements', () async {
    for (final slug in ['eng.1', 'uefa.champions', 'caf.champions']) {
      final g = await api.standings(slug);
      final first = g.isEmpty ? null : g.first.rows.first;
      print(
        '  $slug : ${g.length} groupe(s), ${g.isEmpty ? 0 : g.first.rows.length} équipes, '
        '1er=${first == null ? '-' : '${first.team.name} ${first.points} pts (${first.noteText})'}',
      );
    }
  });

  await check('Matchs du mois (Ligue 1)', () async {
    final list = await api.leagueMonth('fra.1', DateTime(2026, 12));
    if (list.isEmpty) throw 'vide';
    print(
      '  ${list.length} matchs, ex : ${list.first.home.team.name} - ${list.first.away.team.name} [${list.first.leagueName}]',
    );
  });

  await check('Équipe, calendrier, effectif', () async {
    final t = await api.team('359', 'eng.1');
    print('  ${t.team.name} | ${t.standingSummary} | ${t.record} | ligue=${t.leagueSlug}');
    final past = await api.teamSchedule('359', upcoming: false);
    final next = await api.teamSchedule('359', upcoming: true);
    final pastAll = await api.teamSchedule('359', upcoming: false);
    print('  résultats eng.1=${past.length} all=${pastAll.length} ; à venir=${next.length}');
    print(
      '  dernier : ${past.first.home.team.name} ${past.first.home.score}-${past.first.away.score} '
      '${past.first.away.team.name} [${past.first.leagueName}] ${past.first.statusLabel}',
    );
    print('  compétitions (all) : ${pastAll.map((x) => x.leagueName).toSet()}');
    if (next.isNotEmpty) {
      print('  prochain : ${next.first.home.team.name} - ${next.first.away.team.name} ${next.first.date}');
    }
    final r = await api.roster('359', 'eng.1');
    print(
      '  effectif : ${r.length}, ex : ${r.first.name} ${r.first.position} ${r.first.age} ans ${r.first.nationality}',
    );
    final rAll = await api.roster('359', null);
    print('  effectif (all) : ${rAll.length}');
  });

  await check('Joueur + recherche', () async {
    final p = await api.player('231388');
    print(
      '  ${p.name} | ${p.team?.name} | ${p.position} | ${p.heightCm} cm ${p.weightKg} kg | '
      '${p.stats.map((s) => '${s.label}=${s.value}').join(', ')}',
    );
    final res = await api.search('mazembe');
    print('  "mazembe" : ${res.map((r) => '${r.kind.name}:${r.name}(${r.leagueSlug})').join(', ')}');
    final res2 = await api.search('salah');
    print('  "salah" : ${res2.map((r) => '${r.kind.name}:${r.name}').join(', ')}');
  });

  await check('Vidéos officielles', () async {
    final v = await api.videos(officialChannels.map((c) => c.id));
    print(
      '  ${v.length} vidéos, dont ${v.where((x) => x.isShort).length} Shorts ; dernière : ${v.first.channel} - ${v.first.title}',
    );
    final kinds = <String, int>{};
    for (final x in v) {
      kinds[x.kind.name] = (kinds[x.kind.name] ?? 0) + 1;
    }
    print('  types : $kinds');
    for (final x in v.where((x) => x.kind == VideoKind.live || x.kind == VideoKind.fullMatch).take(6)) {
      print('   [${x.kind.name}] ${x.channel} - ${x.title}');
    }
    final mv = await api.matchVideos('esp.1', ['Real Madrid', 'Real Madrid', 'Barcelona', 'Barcelona']);
    print('  vidéos liées Real/Barça : ${mv.length}');
  });

  await check('Directs officiels reliés aux matchs (Bundesliga)', () async {
    // Same logic as officialLivesProvider.
    final lives = (await api.channelVideos('UC6UL29enLNe4mqwTfAyeNuw')).where((v) => v.kind == VideoKind.live);
    final fixtures = [
      for (final slug in ['ger.1', 'ger.2']) ...await api.leagueMonth(slug, DateTime.now()),
    ];
    var linked = 0;
    for (final v in lives) {
      final m = fixtures.where(v.isAboutMatch).firstOrNull;
      if (m != null) linked++;
      final st = OfficialLive(v, m).state.name;
      print(
        '   [$st, vues ${v.views}] ${v.title.split('|').first.trim()}'
        '${m == null ? '  -> AUCUN MATCH' : '  -> ${m.home.team.name} - ${m.away.team.name} ${m.date}'}',
      );
    }
    if (lives.isNotEmpty && linked == 0) throw 'aucun direct relié à un match';
    print('  $linked/${lives.length} directs reliés à leur match');
    if (!titleMentions('LIVE 🔴 VfL Osnabrück vs. FC St. Pauli', 'VfL Osnabruck')) throw 'accents';
    if (titleMentions('TSG Hoffenheim vs. FC Bayern München', 'Bayer Leverkusen')) throw 'Bayer != Bayern';
    if (!titleMentions('1. FC Köln vs. RB Leipzig', 'FC Cologne')) throw 'alias Cologne';
  });

  await check('Directs gratuits des playlists « UULV » (ISL, J.League, A-Leagues, CAF…)', () async {
    // Same logic as officialLivesProvider, on the channels that stream whole matches.
    const channels = {
      'UCJk-aQ7NZtqYtpcqKDt_vZg': ['ind.1'],
      'UCmQp6ZaAejJKKkXc_Y_lh1A': ['jpn.1'],
      'UCzRogd_oK3bzKvAW-4aLuPQ': ['aus.1', 'aus.w.1'],
      'UC6UL29enLNe4mqwTfAyeNuw': ['ger.1', 'ger.2'],
      'UCr5K057x3mHroPHsNk9OiwA': <String>[],
    };
    final now = DateTime.now();
    final fixtures = [
      for (final slugs in channels.values)
        for (final slug in slugs) ...await api.leagueMonth(slug, now),
    ];
    final streams = await api.lives(channels.keys);
    if (streams.isEmpty) throw 'aucune playlist de directs lisible';
    final matches = streams.where((v) => v.isMatchLive).toList();
    final shows = streams.where((v) => v.kind == VideoKind.live && !v.isMatchLive).toList();
    print('  ${streams.length} directs lus, ${matches.length} matchs, ${shows.length} émissions écartées');
    for (final v in shows.take(4)) {
      print('   écarté : ${v.title}');
    }
    var linked = 0;
    final best = <String, OfficialLive>{};
    for (final v in matches) {
      final l = OfficialLive(v, streamFixture(v, fixtures, now));
      if (l.match != null) linked++;
      final key = l.match?.id ?? l.video.versionlessTitle;
      if (best[key] == null || v.versionScore > best[key]!.video.versionScore) best[key] = l;
    }
    for (final l in best.values.take(14)) {
      final m = l.match;
      print(
        '   [${l.state.name}${l.video.liveNow ? ', en cours' : ''}] ${l.video.title.split('|').first.trim()}'
        '${m == null ? '' : '  -> ${m.home.team.name} - ${m.away.team.name} (${m.leagueSlug}) ${m.date}'}',
      );
    }
    print('  $linked/${matches.length} directs reliés à un match, ${best.length} après fusion des versions');
    if (linked == 0) throw 'aucun direct relié à un match';
    // Title rules.
    if (!titleNamesTwoSides('England - Spain: UEFA Friendship Cup 2026 ¦ Final')) throw 'Home - Away';
    if (titleNamesTwoSides('Qui est le MEILLEUR ? - Le SAV de la Ligue 1 avec Swann')) throw 'talk show';
    VideoItem stream(String title) => VideoItem(id: 'x', title: title, channel: '', published: now, stream: true);
    if (stream('🔴 RAYO VALLECANO vs ATHLETIC CLUB - PREVIA DEL PARTIDO').isMatchLive) throw 'avant-match';
    if (stream('🔴 PRE-MATCH LIVE | NAPOLI-MILAN | Serie A Enilive 2026/27').isMatchLive) throw 'pre-match';
    if (!stream('Perth Glory v Melbourne City - A-League Men 2026/27 - Matchweek 8').isMatchLive) throw 'A-League';
    if (stream('FULL REPLAY (English): Odisha FC vs FC Goa (3-5) | MG ISL 2026-27').kind != VideoKind.fullMatch) {
      throw 'full replay';
    }
    if (!titleIsWomen('Perth Glory v Melbourne City - Ninja A-League 2026/27')) throw 'féminines';
    if (titleIsWomen('Perth Glory v Melbourne City - A-League Men 2026/27')) throw 'masculins';
    if (!leagueIsWomen('aus.w.1') || leagueIsWomen('fifa.worldq.caf') || leagueIsWomen('aus.1')) throw 'slugs';
    // One word cannot name both teams; a derby still matches.
    MatchSummary fixture(String home, String away) => MatchSummary.fromEvent({
      'id': '1',
      'date': '2026-12-19T10:40Z',
      'competitions': [
        {
          'competitors': [
            {
              'homeAway': 'home',
              'team': {'displayName': home, 'shortDisplayName': home},
            },
            {
              'homeAway': 'away',
              'team': {'displayName': away, 'shortDisplayName': away},
            },
          ],
        },
      ],
    });
    final macarthur = stream('Macarthur Bulls v Melbourne City - A-League Men 2026/27 - Matchweek 6');
    if (macarthur.isAboutMatch(fixture('Melbourne City FC', 'Melbourne Victory'))) throw 'un mot pour deux équipes';
    if (!macarthur.isAboutMatch(fixture('Macarthur FC', 'Melbourne City FC'))) throw 'Macarthur - Melbourne City';
    final derby = stream('Melbourne City v Melbourne Victory - A-League Men 2026/27');
    if (!derby.isAboutMatch(fixture('Melbourne City FC', 'Melbourne Victory'))) throw 'derby';
    final wsw = stream('Western Sydney Wanderers v Newcastle Jets - A-League Men');
    if (wsw.matchScore(fixture('Western Sydney Wanderers FC', 'Newcastle Jets FC')) <=
        wsw.matchScore(fixture('Sydney FC', 'Newcastle Jets FC'))) {
      throw 'Western Sydney / Sydney FC';
    }
    final victory = stream('Melbourne Victory v Perth Glory - A-League Men 2026/27 - Matchweek 6');
    final round = [fixture('Perth Glory FC', 'Melbourne City FC'), fixture('Melbourne Victory', 'Sydney FC')];
    if (streamFixture(victory, round, now) != null) throw 'Melbourne Victory pris pour Melbourne City';
    if (streamFixture(wsw, [
          fixture('Sydney FC', 'Newcastle Jets FC'),
          fixture('Western Sydney Wanderers FC', 'Adelaide United FC'),
        ], now) !=
        null) {
      throw 'Sydney FC pris pour Western Sydney';
    }
    if (!stream('LIVE (English): Churchill Brothers SC vs FC Goa | MG ISL')
        .isAboutMatch(fixture('Churchill Brothers', 'FC GOA'))) {
      throw 'FC GOA';
    }
  });

  await check('Pronos d’avant-match (classement, forme, cotes)', () async {
    final day = DateTime.now().add(const Duration(days: 2));
    final matches = (await api.matchesOfDay(DateTime(day.year, day.month, day.day)))
        .where((m) => m.state == MatchState.pre && !m.isCancelled)
        .toList();
    final tables = <String, List<StandingGroup>>{};
    for (final slug in {
      for (final m in matches)
        if (m.leagueSlug != null && leagueRank(m.leagueId) < 999) m.leagueSlug!,
    }) {
      try {
        tables[slug] = await api.standings(slug);
      } on Object {
        // cup without a table
      }
    }
    final withOdds = matches.where((m) => m.odds?.has1x2 ?? false).length;
    print('  ${matches.length} matchs à venir, $withOdds avec cotes, ${tables.length} classements');
    var shown = 0;
    for (final m in matches.where((m) => leagueRank(m.leagueId) < 999)) {
      final p = predictMatch(m, table: tables[m.leagueSlug] ?? const []);
      final sum = p.home + p.draw + p.away;
      if ((sum - 1).abs() > 0.001) throw '1N2 ne fait pas 100 % (${m.home.team.name})';
      for (final x in [...p.picks.map((k) => k.p), p.xgHome, p.xgAway]) {
        if (x.isNaN || x < 0) throw 'valeur invalide pour ${m.home.team.name}';
      }
      if (shown++ < 4) {
        print(
          '   ${m.home.team.short} - ${m.away.team.short} [${p.basis.name}] '
          '1 ${pct(p.home)} N ${pct(p.draw)} 2 ${pct(p.away)} · ${p.main.label} (${p.confidence.name}) '
          '· sûr : ${p.safest.label} ${pct(p.safest.p)} · +2,5 ${pct(p.over25)}',
        );
        if (shown == 1) {
          for (final line in p.analysis) {
            print('     - $line');
          }
        }
      }
    }
    if (withOdds > 0) {
      final o = matches.firstWhere((m) => m.odds?.has1x2 ?? false).odds!;
      if (o.home! <= 1 || o.draw! <= 1 || o.away! <= 1) throw 'cotes illisibles';
    }
    if (MarketOdds.decimal('-160')!.toStringAsFixed(2) != '1.63' || MarketOdds.decimal('+450') != 5.5) {
      throw 'conversion des cotes';
    }
    if (formStreak('Arsenal', 'WWWDL') != 'Arsenal reste sur 3 victoires de suite.') throw 'série';
  });

  await check('Coupons : création, cote, chance, résultats', () async {
    final now = DateTime.now();
    final d = DateTime(now.year, now.month, now.day).add(const Duration(days: 1));
    final preds = [
      for (final m in await api.matchesOfDay(d))
        if (m.state == MatchState.pre && !m.isCancelled) (m, predictMatch(m)),
    ];
    final coupons = buildCoupons(d, preds, now);
    print('  ${preds.length} matchs demain, ${coupons.length} coupons');
    for (final c in coupons) {
      if (c.legs.map((l) => l.matchId).toSet().length != c.legs.length) throw 'match en double (${c.kind.label})';
      if (c.chance <= 0 || c.chance > 1 || c.odds < 1) throw 'chiffres invalides (${c.kind.label})';
      final back = Coupon.fromJson(jsonDecode(jsonEncode(c.toJson())) as Map<String, dynamic>);
      if (back.id != c.id || back.legs.length != c.legs.length || back.odds != c.odds) throw 'JSON';
      print('   ${c.kind.label} : ${c.legs.length} paris, cote ${oddsText(c)}, chance ${pct(c.chance)}');
      for (final l in c.legs) {
        print('     ${l.home} – ${l.away} : ${l.label} (${pct(l.p)})');
      }
    }
    final y = DateTime(now.year, now.month, now.day).subtract(const Duration(days: 1));
    final done = (await api.matchesOfDay(y)).where((m) => m.state == MatchState.post).take(3);
    for (final m in done) {
      final h = int.parse(m.home.score!), a = int.parse(m.away.score!);
      CouponLeg leg(String code) => CouponLeg(
        matchId: m.id,
        home: m.home.team.name,
        away: m.away.team.name,
        date: m.date,
        code: code,
        label: code,
        p: .5,
      );
      final r1 = settleLeg(leg('1'), m)!, rx = settleLeg(leg('X'), m)!, r2 = settleLeg(leg('2'), m)!;
      final wins = [r1, rx, r2].where((r) => r.result == LegResult.won).length;
      if (wins != 1) throw '1N2 mal réglé ($h-$a)';
      if ((settleLeg(leg('+2.5'), m)!.result == LegResult.won) != (h + a >= 3)) throw '+2,5 mal réglé';
      final c = Coupon(day: y, kind: CouponKind.safe, created: y, legs: [r1, rx]);
      if (c.status != CouponStatus.lost) throw 'statut';
      print(
        '   ${m.home.team.short} ${m.home.score}-${m.away.score} ${m.away.team.short} : '
        '${couponAlert(c).title} · ${couponAlert(c).body}',
      );
    }
    final won = Coupon(day: y, kind: CouponKind.bold, created: y, legs: []);
    if (won.status != CouponStatus.won) throw 'coupon vide';
    // Record: a won coupon at 2,00, a won one at 1,50, then a lost one.
    CouponLeg l(String r, double odds) => CouponLeg(
      matchId: '1',
      home: 'A',
      away: 'B',
      date: y,
      code: '1',
      label: '1',
      p: .5,
      odds: odds,
      result: LegResult.values.byName(r),
    );
    final d1 = DateTime(2026, 12, 7), d2 = DateTime(2026, 12, 8);
    final rec = CouponStats([
      Coupon(day: d1, kind: CouponKind.safe, created: d1, legs: [l('won', 2)]),
      Coupon(day: d1, kind: CouponKind.bold, created: d1, legs: [l('won', 1.5)]),
      Coupon(day: d2, kind: CouponKind.safe, created: d2, legs: [l('lost', 3)]),
      Coupon(day: d2, kind: CouponKind.balanced, created: d2, legs: [l('pending', 3)]),
    ]);
    if (rec.won != 2 || rec.lost != 1 || rec.pending != 1 || rec.gain.round() != 500 || rec.streak != -1) {
      throw 'bilan : ${rec.won}/${rec.lost}/${rec.pending} ${rec.gain} série ${rec.streak}';
    }
    if (fbu(4300) != '+4\u202f300 FBu' ||
        fbu(-1000) != '−1\u202f000 FBu' ||
        fbu(1000, sign: false) != '1\u202f000 FBu') {
      throw 'format FBu : ${fbu(4300)}';
    }
    if (weekStart(DateTime(2026, 12, 14, 10)) != DateTime(2026, 12, 14) ||
        weekStart(DateTime(2026, 12, 13)) != DateTime(2026, 12, 7)) {
      throw 'début de semaine';
    }
    final wa = weekAlert([
      Coupon(day: d1, kind: CouponKind.safe, created: d1, legs: [l('won', 2)]),
    ], DateTime(2026, 12, 14, 10))!;
    print('   ${wa.title} · ${wa.body}');
  });

  await check('Notifications : match seul, buts, score final, textes', () async {
    // A finished match from the day before: the one-match endpoint and the alerts it makes.
    final y = DateTime.now().subtract(const Duration(days: 1));
    final done = (await api.matchesOfDay(DateTime(y.year, y.month, y.day)))
        .where((m) => m.state == MatchState.post && m.goals.isNotEmpty)
        .toList();
    if (done.isEmpty) throw StateError('aucun match fini hier');
    final m = await api.event(done.first.id);
    if (m.id != done.first.id || m.state != MatchState.post) throw StateError('event() ${m.id} ${m.state}');
    print('  ${trackerLine(m)} · ${m.leagueName} · ${m.goals.length} buteur(s)');
    MatchSummary at(String h, String a, MatchState st, {List<GoalInfo>? goals}) => MatchSummary(
      id: m.id,
      date: m.date,
      state: st,
      statusName: st == MatchState.post ? 'STATUS_FULL_TIME' : 'STATUS_IN_PROGRESS',
      shortDetail: '',
      clock: "67'",
      home: MatchSide(team: m.home.team, score: h),
      away: MatchSide(team: m.away.team, score: a),
      leagueName: m.leagueName,
      leagueSlug: m.leagueSlug,
      goals: goals ?? const [],
    );
    final pre = at('0', '0', MatchState.pre);
    final g1 = GoalInfo(teamId: m.home.team.id, minute: "12'", player: 'Buteur', penalty: true);
    final goal = scoreAlert(pre, at('1', '0', MatchState.live, goals: [g1]))!;
    final noScorer = scoreAlert(at('1', '0', MatchState.live), at('1', '1', MatchState.live))!;
    final undone = scoreAlert(at('1', '1', MatchState.live), at('1', '0', MatchState.live))!;
    final end = scoreAlert(at('1', '0', MatchState.live), at('1', '0', MatchState.post))!;
    for (final a in [goal, noScorer, undone, end]) {
      print('  ${a.title} | ${a.body} | ${a.route}');
    }
    if (!goal.body.startsWith("Buteur 12' (pen.)")) throw StateError(goal.body);
    if (!noScorer.title.contains('1-1')) throw StateError(noScorer.title);
    if (!end.title.startsWith('Terminé')) {
      throw StateError(end.body);
    }
    if (scoreAlert(at('1', '0', MatchState.live), at('1', '0', MatchState.live)) != null) throw StateError('rien');
    if (goal.id != end.id || goal.id == notifId('kickoff:${m.id}')) throw StateError('ids');
    final k = kickoffAlert(id: m.id, home: 'A', away: 'B', date: m.date, league: m.leagueName, slug: m.leagueSlug);
    if (m.date.difference(k.at!) != const Duration(minutes: 15) || kindOfRoute(k.route) != AlertKind.kickoff) {
      throw StateError('kickoff ${k.at} ${k.route}');
    }
    print('  ${k.title} | ${k.body}');
    if (kindOfRoute('/live') != AlertKind.lives || kindOfRoute('/predictions') != AlertKind.picks) {
      throw StateError('routes');
    }
    // Tomorrow's digest.
    final t = DateTime.now().add(const Duration(days: 1));
    final tenAm = DateTime(t.year, t.month, t.day, 10);
    final day = (await api.matchesOfDay(tenAm)).where((x) => x.state == MatchState.pre && !x.isCancelled).toList();
    final preds = [for (final x in day.where((x) => x.odds?.has1x2 ?? false)) (x, predictMatch(x))];
    final digest = picksAlert(tenAm, preds);
    print('  ${preds.length} matchs cotés demain → ${digest?.title}\n    ${digest?.body.replaceAll('\n', '\n    ')}');
  });

  await check('Résumés officiels d’hier (recherche filtrée)', () async {
    final y = DateTime.now().subtract(const Duration(days: 1));
    final done =
        (await api.matchesOfDay(DateTime(y.year, y.month, y.day)))
            .where((m) => m.state == MatchState.post && leagueRank(m.leagueId) < 999)
            .toList()
          ..sort((a, b) => leagueRank(a.leagueId).compareTo(leagueRank(b.leagueId)));
    // The filter itself: broadcasters and the clubs pass; fan channels, re-uploads and interviews do not.
    final ref = done.first;
    final h = ref.home.team.name, a = ref.away.team.name;
    FoundVideo f(String title, String channel, {bool verified = true}) =>
        FoundVideo('x$channel$title', title, channel, '', verified, 300, const Duration(hours: 3));
    final kept = highlightsIn(
      [
        f('$h vs $a | Highlights', 'CBS Sports Golazo'),
        f('$h v $a - Highlights', h),
        f('$h vs $a 2-1 HIGHLIGHTS', 'Dollar VFX'),
        f('REACTION: $h v $a highlights', 'Back of the Net - The $h Fan Channel'),
        f('$h $a highlights', 'TNT Sports', verified: false),
        f('Press conference $h v $a', 'TNT Sports'),
      ],
      ref,
      DateTime.now(),
      officialOnly: true,
    ).map((v) => v.channel).toList();
    if (kept.length != 2 || !kept.contains('CBS Sports Golazo') || !kept.contains(h)) throw StateError('filtre: $kept');
    var hits = 0;
    for (final m in done.take(6)) {
      final v = await api.matchHighlights(m).onError<Object>((_, _) => <VideoItem>[]);
      if (v.isNotEmpty) hits++;
      print(
        '  ${m.home.team.name} – ${m.away.team.name}: ${v.map((x) => '${x.channel} « ${x.title} »').take(2).join(' / ')}',
      );
    }
    print('  $hits/${done.take(6).length} avec un résumé officiel');
  });

  await check('Toutes les compétitions répondent', () async {
    final ko = <String>[];
    await Future.wait(
      leagues.map((lg) async {
        try {
          await api.leagueMonth(lg.slug, DateTime.now());
        } catch (e) {
          ko.add('${lg.slug} ($e)');
        }
      }),
    );
    if (ko.isNotEmpty) throw ko.join(', ');
    print('  ${leagues.length}/${leagues.length} compétitions OK');
  });

  print(_failures == 0 ? 'Tout est OK' : '$_failures vérification(s) en échec');
}
