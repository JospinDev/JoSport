import 'countries.dart';
import 'leagues.dart';
import '../core/i18n.dart';

// ---------- JSON helpers (ESPN data is loosely typed) ----------
Map<String, dynamic> m(Object? o) => o is Map ? o.cast<String, dynamic>() : const {};
List<dynamic> l(Object? o) => o is List ? o : const [];
String? s(Object? o) => o == null ? null : (o is String ? (o.isEmpty ? null : htmlDecode(o)) : o.toString());

/// ESPN sometimes sends names with HTML entities ("Alk&#305;s"): decode them.
String htmlDecode(String v) {
  if (!v.contains('&')) return v;
  return v.replaceAllMapped(RegExp(r'&(#x[0-9a-fA-F]+|#\d+|amp|quot|apos|lt|gt|nbsp);'), (mt) {
    final e = mt.group(1)!;
    if (e.startsWith('#x')) return String.fromCharCode(int.parse(e.substring(2), radix: 16));
    if (e.startsWith('#')) return String.fromCharCode(int.parse(e.substring(1)));
    return const {'amp': '&', 'quot': '"', 'apos': "'", 'lt': '<', 'gt': '>', 'nbsp': ' '}[e]!;
  });
}

double? d(Object? o) => o is num ? o.toDouble() : double.tryParse('${o ?? ''}'.replaceAll('%', ''));
int? i(Object? o) => d(o)?.round();
DateTime? parseDate(Object? o) => o == null ? null : DateTime.tryParse(o.toString())?.toLocal();

String? firstLogo(Map<String, dynamic> team) => s(team['logo']) ?? s(m(l(team['logos']).firstOrNull)['href']);

/// Score can be a string ("2") or an object ({displayValue: "2"}).
String? scoreOf(Object? v) => v is Map ? s(v['displayValue']) : s(v);

String? leagueIdFromUid(String? uid) {
  if (uid == null) return null;
  final match = RegExp(r'l:(\d+)').firstMatch(uid);
  return match?.group(1);
}

// ---------- Teams ----------
class TeamRef {
  const TeamRef({required this.id, required this.name, this.shortName, this.abbr, this.logo, this.color});

  factory TeamRef.fromJson(Map<String, dynamic> t) => TeamRef(
    id: s(t['id']) ?? '',
    name: s(t['displayName']) ?? s(t['name']) ?? '—',
    shortName: s(t['shortDisplayName']),
    abbr: s(t['abbreviation']),
    logo: firstLogo(t),
    color: s(t['color']),
  );

  final String id;
  final String name;
  final String? shortName;
  final String? abbr;
  final String? logo;
  final String? color;

  String get short => shortName ?? name;
}

class MatchSide {
  const MatchSide({required this.team, this.score, this.winner = false, this.form, this.shootout});
  final TeamRef team;
  final String? score;
  final bool winner;
  final String? form;
  final String? shootout;
}

enum MatchState { pre, live, post }

/// French label for an ESPN round / stage name ("League Phase", "Group B - Matchday 3"…).
String roundFr(String round) {
  const exact = <String, String>{
    'league phase': 'Phase de ligue',
    'group stage': 'Phase de groupes',
    'knockout round playoffs': 'Barrages',
    'knockout playoffs': 'Barrages',
    'knockout round play-offs': 'Barrages',
    'playoff round': 'Barrages',
    'playoffs': 'Barrages',
    'play-offs': 'Barrages',
    'preliminary round': 'Tour préliminaire',
    'qualifying round': 'Tour de qualification',
    'round of 64': '32es de finale',
    'round of 32': '16es de finale',
    'round of 16': '8es de finale',
    'quarterfinals': 'Quarts de finale',
    'quarter-finals': 'Quarts de finale',
    'quarterfinal': 'Quart de finale',
    'semifinals': 'Demi-finales',
    'semi-finals': 'Demi-finales',
    'semifinal': 'Demi-finale',
    'final': 'Finale',
    '3rd place': '3e place',
    'third place': '3e place',
    'first leg': 'Aller',
    '1st leg': 'Aller',
    'second leg': 'Retour',
    '2nd leg': 'Retour',
    'regular season': 'Saison régulière',
  };
  String one(String part) {
    final p = part.trim();
    final key = p.toLowerCase();
    if (exact.containsKey(key)) return tr(exact[key]!);
    final group = RegExp(r'^group\s+(\w+)$', caseSensitive: false).firstMatch(p);
    if (group != null) return tr('Groupe {0}', [group.group(1)]);
    final day = RegExp(r'^(?:matchday|round|week)\s+(\d+)$', caseSensitive: false).firstMatch(p);
    if (day != null) return tr('Journée {0}', [day.group(1)]);
    final nth = RegExp(r'^(\d+)(?:st|nd|rd|th)\s+round$', caseSensitive: false).firstMatch(p);
    if (nth != null) return tr('{0}e tour', [nth.group(1)]);
    final agg = RegExp(r'^(.*)\s+wins?\s+(.+)\s+on aggregate$', caseSensitive: false).firstMatch(p);
    if (agg != null) return tr('{0} qualifié ({1} cumulé)', [agg.group(1), agg.group(2)]);
    final aggLead = RegExp(r'^aggregate[:\s]+(.+)$', caseSensitive: false).firstMatch(p);
    if (aggLead != null) return tr('Cumul {0}', [aggLead.group(1)]);
    return p;
  }

  return round.split(RegExp(r'\s+-\s+')).map(one).join(' · ');
}

class GoalInfo {
  const GoalInfo({
    required this.teamId,
    required this.minute,
    required this.player,
    this.penalty = false,
    this.ownGoal = false,
  });
  final String teamId;
  final String minute;
  final String player;
  final bool penalty;
  final bool ownGoal;
}

/// Bookmaker odds ESPN shows with a fixture (DraftKings), as decimal odds: "-160" is 1.63, "+450" is 5.50.
class MarketOdds {
  const MarketOdds({this.home, this.draw, this.away, this.totalLine, this.over, this.under, this.provider});
  final double? home, draw, away;

  /// Goals line of [over] and [under], usually 2.5.
  final double? totalLine;
  final double? over, under;
  final String? provider;

  bool get has1x2 => home != null && draw != null && away != null;
  bool get hasTotal => totalLine != null && over != null && under != null;

  /// American odds ("-160", "+450", 310, "EVEN") to decimal odds.
  static double? decimal(Object? american) {
    final t = '${american ?? ''}'.trim().toUpperCase();
    if (t == 'EVEN' || t == 'EV') return 2;
    final v = double.tryParse(t.replaceAll('+', ''));
    if (v == null || v.abs() < 100) return null;
    return v > 0 ? 1 + v / 100 : 1 + 100 / v.abs();
  }

  /// From a scoreboard competition's or a summary's `odds` entry; null when it has no price.
  static MarketOdds? fromJson(Map<String, dynamic> o) {
    if (o.isEmpty) return null;
    double? price(Map<String, dynamic> side) => decimal(m(side['close'])['odds']) ?? decimal(m(side['open'])['odds']);
    final moneyline = m(o['moneyline']), total = m(o['total']);
    final home = price(m(moneyline['home'])) ?? decimal(m(o['homeTeamOdds'])['moneyLine']);
    final away = price(m(moneyline['away'])) ?? decimal(m(o['awayTeamOdds'])['moneyLine']);
    final draw = price(m(moneyline['draw'])) ?? decimal(m(o['drawOdds'])['moneyLine']);
    final over = price(m(total['over'])) ?? decimal(o['overOdds']);
    final under = price(m(total['under'])) ?? decimal(o['underOdds']);
    final line = o['overUnder'];
    final totalLine = line is num
        ? line.toDouble()
        : double.tryParse((s(m(m(total['over'])['close'])['line']) ?? '').replaceAll(RegExp('[^0-9.]'), ''));
    if (home == null && over == null) return null;
    return MarketOdds(
      home: home,
      draw: draw,
      away: away,
      totalLine: totalLine,
      over: over,
      under: under,
      provider: s(m(o['provider'])['name']),
    );
  }
}

class MatchSummary {
  const MatchSummary({
    required this.id,
    required this.date,
    required this.state,
    required this.statusName,
    required this.shortDetail,
    required this.clock,
    required this.home,
    required this.away,
    this.leagueId,
    this.leagueSlug,
    this.leagueName,
    this.round,
    this.venue,
    this.goals = const [],
    this.homeRed = 0,
    this.awayRed = 0,
    this.odds,
  });

  /// Works for scoreboard events, team schedule events and summary headers.
  factory MatchSummary.fromEvent(Map<String, dynamic> e, {String? leagueSlug, String? leagueNameOverride}) {
    final comp = m(l(e['competitions']).firstOrNull);
    final status = m(comp['status']).isNotEmpty ? m(comp['status']) : m(e['status']);
    final type = m(status['type']);
    final competitors = l(comp['competitors']).map(m).toList();
    Map<String, dynamic> side(String ha) => competitors.firstWhere(
      (c) => c['homeAway'] == ha,
      orElse: () => competitors.isNotEmpty ? competitors[ha == 'home' ? 0 : competitors.length - 1] : const {},
    );
    MatchSide toSide(Map<String, dynamic> c) => MatchSide(
      team: TeamRef.fromJson(m(c['team'])),
      score: scoreOf(c['score']),
      winner: c['winner'] == true,
      form: s(c['form']),
      shootout: scoreOf(c['shootoutScore']),
    );

    final home = toSide(side('home'));
    final away = toSide(side('away'));

    final goals = <GoalInfo>[];
    var homeRed = 0, awayRed = 0;
    for (final det in l(comp['details']).map(m)) {
      final teamId = s(m(det['team'])['id']) ?? '';
      if (det['redCard'] == true) {
        teamId == home.team.id ? homeRed++ : awayRed++;
      }
      if (det['scoringPlay'] == true && det['shootout'] != true) {
        final athlete = m(l(det['athletesInvolved']).firstOrNull);
        goals.add(
          GoalInfo(
            teamId: det['ownGoal'] == true ? (teamId == home.team.id ? away.team.id : home.team.id) : teamId,
            minute: s(m(det['clock'])['displayValue']) ?? '',
            player: s(athlete['shortName']) ?? s(athlete['displayName']) ?? '',
            penalty: det['penaltyKick'] == true,
            ownGoal: det['ownGoal'] == true,
          ),
        );
      }
    }

    final uidLeague = leagueIdFromUid(s(e['uid']));
    final eventLeague = m(e['league']);
    final slug = leagueSlug ?? s(eventLeague['slug']) ?? leagueByEspnId(uidLeague)?.slug;
    final note = s(comp['altGameNote']);
    String? leagueName = leagueNameOverride ?? s(eventLeague['name']);
    String? round;
    if (note != null) {
      final parts = note.split(', ');
      leagueName ??= parts.first;
      if (parts.length > 1) round = roundFr(parts.sublist(1).join(', '));
    }
    final venue = m(comp['venue']).isNotEmpty ? m(comp['venue']) : m(e['venue']);

    final stateStr = s(type['state']);
    return MatchSummary(
      id: s(e['id']) ?? s(comp['id']) ?? '',
      date: parseDate(e['date'] ?? comp['date']) ?? DateTime.now(),
      state: stateStr == 'in' ? MatchState.live : (stateStr == 'post' ? MatchState.post : MatchState.pre),
      statusName: s(type['name']) ?? '',
      shortDetail: s(type['shortDetail']) ?? '',
      clock: s(status['displayClock']) ?? '',
      home: home,
      away: away,
      leagueId: uidLeague ?? s(eventLeague['id']),
      leagueSlug: slug,
      leagueName: leagueBySlug(slug)?.name ?? leagueName,
      round: round,
      venue: s(venue['fullName']) ?? s(venue['displayName']),
      goals: goals,
      homeRed: homeRed,
      awayRed: awayRed,
      odds: MarketOdds.fromJson(m(l(comp['odds']).firstOrNull)),
    );
  }

  final String id;
  final DateTime date;
  final MatchState state;
  final String statusName;
  final String shortDetail;
  final String clock;
  final MatchSide home;
  final MatchSide away;
  final String? leagueId;
  final String? leagueSlug;
  final String? leagueName;
  final String? round;
  final String? venue;
  final List<GoalInfo> goals;
  final int homeRed;
  final int awayRed;

  /// Bookmaker odds before the match, when ESPN has them.
  final MarketOdds? odds;

  bool get isLive => state == MatchState.live;
  bool get hasScore => state != MatchState.pre && home.score != null;
  bool get isCancelled => const {
    'STATUS_POSTPONED',
    'STATUS_CANCELED',
    'STATUS_ABANDONED',
    'STATUS_SUSPENDED',
    'STATUS_FORFEIT',
  }.contains(statusName);

  bool involves(String teamId) => home.team.id == teamId || away.team.id == teamId;

  MatchSummary withGoals(List<GoalInfo> goals) => MatchSummary(
    id: id,
    date: date,
    state: state,
    statusName: statusName,
    shortDetail: shortDetail,
    clock: clock,
    home: home,
    away: away,
    leagueId: leagueId,
    leagueSlug: leagueSlug,
    leagueName: leagueName,
    round: round,
    venue: venue,
    goals: goals,
    homeRed: homeRed,
    awayRed: awayRed,
    odds: odds,
  );

  /// Short French label for the status column.
  String get statusLabel {
    switch (statusName) {
      case 'STATUS_HALFTIME':
        return 'MT';
      case 'STATUS_FULL_TIME':
      case 'STATUS_FINAL':
        return 'FIN';
      case 'STATUS_FINAL_AET':
      case 'STATUS_FINAL_ET':
        return 'AP';
      case 'STATUS_FINAL_PEN':
      case 'STATUS_FINAL_PENALTIES':
        return 'TAB';
      case 'STATUS_POSTPONED':
        return tr('Reporté');
      case 'STATUS_CANCELED':
        return tr('Annulé');
      case 'STATUS_ABANDONED':
        return tr('Arrêté');
      case 'STATUS_SUSPENDED':
        return tr('Suspendu');
      case 'STATUS_DELAYED':
        return tr('Retardé');
      case 'STATUS_END_OF_REGULATION':
        return tr('Fin TR');
      case 'STATUS_SHOOTOUT':
        return 'TAB';
    }
    if (state == MatchState.live) return clock.isNotEmpty ? clock : shortDetail;
    if (state == MatchState.post) return 'FIN';
    return '';
  }

  String get leagueKey => leagueId ?? leagueName ?? 'other';
}

// ---------- Match detail ----------
enum TimelineKind { goal, penaltyGoal, ownGoal, penaltyMissed, yellow, red, sub, period }

class TimelineEvent {
  const TimelineEvent({required this.kind, required this.minute, this.teamId, this.primary, this.secondary, this.text});
  final TimelineKind kind;
  final String minute;
  final String? teamId;
  final String? primary;
  final String? secondary;
  final String? text;
}

class StatRow {
  const StatRow(this.label, this.home, this.away, {this.percent = false});
  final String label;
  final double home;
  final double away;
  final bool percent;
}

class LineupPlayer {
  const LineupPlayer({
    required this.id,
    required this.name,
    required this.shortName,
    this.jersey,
    this.position,
    this.formationPlace,
    this.subbedIn = false,
    this.subbedOut = false,
    this.goals = 0,
    this.yellow = 0,
    this.red = 0,
  });
  final String id;
  final String name;
  final String shortName;
  final String? jersey;
  final String? position;
  final int? formationPlace;
  final bool subbedIn;
  final bool subbedOut;
  final int goals;
  final int yellow;
  final int red;
}

class Lineup {
  const Lineup({required this.team, this.formation, this.starters = const [], this.subs = const []});
  final TeamRef team;
  final String? formation;
  final List<LineupPlayer> starters;
  final List<LineupPlayer> subs;
}

class PastGame {
  const PastGame({
    required this.id,
    required this.date,
    this.home,
    this.away,
    this.homeScore,
    this.awayScore,
    this.result,
    this.competition,
    this.opponent,
    this.atVs,
  });
  final String id;
  final DateTime? date;
  final TeamRef? home;
  final TeamRef? away;
  final String? homeScore;
  final String? awayScore;
  final String? result; // W / D / L (form games)
  final String? competition;
  final TeamRef? opponent;
  final String? atVs;
}

class TeamForm {
  const TeamForm({required this.team, required this.games});
  final TeamRef team;
  final List<PastGame> games;
}

class CommentaryLine {
  const CommentaryLine(this.minute, this.text);
  final String minute;
  final String text;
}

class MatchDetail {
  const MatchDetail({
    required this.match,
    this.timeline = const [],
    this.stats = const [],
    this.lineups = const [],
    this.h2h = const [],
    this.h2hSummary,
    this.form = const [],
    this.commentary = const [],
    this.broadcasts = const [],
    this.attendance,
    this.city,
  });

  final MatchSummary match;
  final List<TimelineEvent> timeline;
  final List<StatRow> stats;
  final List<Lineup> lineups;
  final List<PastGame> h2h;
  final String? h2hSummary;
  final List<TeamForm> form;
  final List<CommentaryLine> commentary;
  final List<Broadcast> broadcasts;
  final int? attendance;
  final String? city;

  static const _statLabels = <String, String>{
    'possessionPct': 'Possession',
    'totalShots': 'Tirs',
    'shotsOnTarget': 'Tirs cadrés',
    'blockedShots': 'Tirs contrés',
    'wonCorners': 'Corners',
    'offsides': 'Hors-jeu',
    'foulsCommitted': 'Fautes',
    'yellowCards': 'Cartons jaunes',
    'redCards': 'Cartons rouges',
    'saves': 'Arrêts',
    'totalPasses': 'Passes',
    'accuratePasses': 'Passes réussies',
    'totalCrosses': 'Centres',
    'totalTackles': 'Tacles',
    'interceptions': 'Interceptions',
    'totalClearance': 'Dégagements',
  };

  factory MatchDetail.fromJson(Map<String, dynamic> j, {String? leagueSlug}) {
    final header = m(j['header']);
    final league = m(header['league']);
    final comp = m(l(header['competitions']).firstOrNull);
    final info = m(j['gameInfo']);
    var match = MatchSummary.fromEvent({
      'id': header['id'],
      'uid': header['uid'],
      'date': comp['date'],
      'competitions': [comp],
      'league': league,
      'venue': info['venue'],
    }, leagueSlug: s(league['slug']) ?? leagueSlug);
    final homeId = match.home.team.id;

    // Timeline
    final timeline = <TimelineEvent>[];
    for (final k in l(j['keyEvents']).map(m)) {
      final type = (s(m(k['type'])['type']) ?? '').toLowerCase();
      final parts = l(k['participants']).map((p) => s(m(m(p)['athlete'])['displayName'])).whereType<String>().toList();
      final minute = s(m(k['clock'])['displayValue']) ?? '';
      final teamId = s(m(k['team'])['id']);
      TimelineKind? kind;
      if (k['scoringPlay'] == true) {
        kind = type.contains('own')
            ? TimelineKind.ownGoal
            : (type.contains('penalty') ? TimelineKind.penaltyGoal : TimelineKind.goal);
      } else if (type.contains('red')) {
        kind = TimelineKind.red;
      } else if (type.contains('yellow')) {
        kind = TimelineKind.yellow;
      } else if (type.contains('substitution')) {
        kind = TimelineKind.sub;
      } else if (type.contains('penalty')) {
        kind = TimelineKind.penaltyMissed;
      } else if (type == 'halftime') {
        timeline.add(const TimelineEvent(kind: TimelineKind.period, minute: 'MT', text: 'Mi-temps'));
        continue;
      } else if (type == 'end-regular-time') {
        timeline.add(TimelineEvent(kind: TimelineKind.period, minute: minute, text: tr('Fin du temps réglementaire')));
        continue;
      }
      if (kind == null) continue;
      timeline.add(
        TimelineEvent(
          kind: kind,
          minute: minute,
          teamId: teamId,
          primary: parts.firstOrNull,
          secondary: parts.length > 1 ? parts[1] : null,
          text: s(k['text']),
        ),
      );
    }

    // The summary header lists goals without scorer names: take them from the timeline,
    // matching on the minute (the header keeps the right team for own goals).
    final scoring = timeline
        .where((t) => const {TimelineKind.goal, TimelineKind.penaltyGoal, TimelineKind.ownGoal}.contains(t.kind))
        .toList();
    if (match.goals.any((g) => g.player.isEmpty) && scoring.isNotEmpty) {
      final used = <TimelineEvent>{};
      match = match.withGoals([
        for (final g in match.goals)
          if (g.player.isNotEmpty)
            g
          else
            () {
              final t = scoring.where((t) => !used.contains(t) && t.minute == g.minute).firstOrNull;
              if (t != null) used.add(t);
              return GoalInfo(
                teamId: g.teamId,
                minute: g.minute,
                player: t?.primary ?? '',
                penalty: g.penalty,
                ownGoal: g.ownGoal,
              );
            }(),
      ]);
    }
    if (match.goals.isEmpty && scoring.isNotEmpty) {
      match = match.withGoals([
        for (final t in scoring)
          GoalInfo(
            teamId: t.teamId ?? '',
            minute: t.minute,
            player: t.primary ?? '',
            penalty: t.kind == TimelineKind.penaltyGoal,
            ownGoal: t.kind == TimelineKind.ownGoal,
          ),
      ]);
    }

    // Stats
    final teamsStats = l(m(j['boxscore'])['teams']).map(m).toList();
    Map<String, double> statsFor(Map<String, dynamic> t) => {
      for (final st in l(t['statistics']).map(m))
        if (s(st['name']) != null) s(st['name'])!: d(st['displayValue']) ?? 0,
    };
    final stats = <StatRow>[];
    if (teamsStats.length == 2) {
      final homeT = teamsStats.firstWhere((t) => s(m(t['team'])['id']) == homeId, orElse: () => teamsStats[0]);
      final awayT = identical(homeT, teamsStats[0]) ? teamsStats[1] : teamsStats[0];
      final hs = statsFor(homeT), aws = statsFor(awayT);
      _statLabels.forEach((key, label) {
        if (hs.containsKey(key) && aws.containsKey(key)) {
          stats.add(StatRow(tr(label), hs[key]!, aws[key]!, percent: key == 'possessionPct'));
        }
      });
      stats.removeWhere((r) => r.home == 0 && r.away == 0 && r.label != tr('Cartons rouges') && r.label != tr('Tirs'));
    }

    // Lineups
    final lineups = <Lineup>[];
    for (final r in l(j['rosters']).map(m)) {
      final players = l(r['roster']).map(m).map((p) {
        final a = m(p['athlete']);
        final st = {for (final x in l(p['stats']).map(m)) s(x['name']): i(x['value']) ?? i(x['displayValue']) ?? 0};
        return (
          p['starter'] == true,
          LineupPlayer(
            id: s(a['id']) ?? '',
            name: s(a['displayName']) ?? '',
            shortName: s(a['shortName']) ?? s(a['displayName']) ?? '',
            jersey: s(p['jersey']),
            position: s(m(p['position'])['abbreviation']),
            formationPlace: i(p['formationPlace']),
            subbedIn: p['subbedIn'] == true,
            subbedOut: p['subbedOut'] == true,
            goals: st['totalGoals'] ?? 0,
            yellow: st['yellowCards'] ?? 0,
            red: st['redCards'] ?? 0,
          ),
        );
      }).toList();
      lineups.add(
        Lineup(
          team: TeamRef.fromJson(m(r['team'])),
          formation: s(r['formation']),
          starters: players.where((p) => p.$1).map((p) => p.$2).toList(),
          subs: players.where((p) => !p.$1).map((p) => p.$2).toList(),
        ),
      );
    }
    if (lineups.length == 2 && lineups[0].team.id != homeId) {
      lineups.insert(0, lineups.removeAt(1));
    }

    // Head to head
    final series = l(j['seasonseries'])
        .map(m)
        .firstWhere((x) => x['type'] == 'head-to-head', orElse: () => m(l(j['seasonseries']).firstOrNull));
    final h2h = l(series['events']).map(m).map((e) {
      final cs = l(e['competitors']).map(m).toList();
      final h = cs.firstWhere((c) => c['homeAway'] == 'home', orElse: () => cs.isEmpty ? const {} : cs.first);
      final a = cs.firstWhere((c) => c['homeAway'] == 'away', orElse: () => cs.isEmpty ? const {} : cs.last);
      return PastGame(
        id: s(e['id']) ?? '',
        date: parseDate(e['date']),
        home: TeamRef.fromJson(m(h['team'])),
        away: TeamRef.fromJson(m(a['team'])),
        homeScore: scoreOf(h['score']),
        awayScore: scoreOf(a['score']),
        competition: s(e['competitionName']),
      );
    }).toList();

    // Recent form
    final form = l(j['lastFiveGames'])
        .map(m)
        .map(
          (t) => TeamForm(
            team: TeamRef.fromJson(m(t['team'])),
            games: l(t['events'])
                .map(m)
                .map(
                  (e) => PastGame(
                    id: s(e['id']) ?? '',
                    date: parseDate(e['gameDate']),
                    homeScore: s(e['homeTeamScore']),
                    awayScore: s(e['awayTeamScore']),
                    result: s(e['gameResult']),
                    competition: s(e['leagueAbbreviation']) ?? s(e['leagueName']),
                    opponent: TeamRef.fromJson(m(e['opponent'])),
                    atVs: s(e['atVs']),
                  ),
                )
                .toList(),
          ),
        )
        .toList();
    if (form.length == 2 && form[0].team.id != homeId) {
      form.insert(0, form.removeAt(1));
    }

    final commentary = l(j['commentary'])
        .map(m)
        .map((c) => CommentaryLine(s(m(c['time'])['displayValue']) ?? '', s(c['text']) ?? ''))
        .where((c) => c.text.isNotEmpty)
        .toList()
        .reversed
        .toList();

    return MatchDetail(
      match: match,
      timeline: timeline,
      stats: stats,
      lineups: lineups,
      h2h: h2h,
      h2hSummary: s(series['summary']),
      form: form,
      commentary: commentary,
      broadcasts: [
        for (final b in l(j['broadcasts']).map(m))
          if (s(m(b['media'])['shortName']) != null)
            Broadcast(
              name: s(m(b['media'])['shortName'])!,
              streaming: s(m(b['type'])['shortName']) == 'STREAMING',
              region: s(b['region']),
            ),
      ],
      attendance: i(info['attendance']),
      city: s(m(m(info['venue'])['address'])['city']),
    );
  }
}

// ---------- Standings ----------
/// French label of an ESPN table note ("Champions League", "Relegation"…).
String standingNoteFr(String text) {
  final t = text.toLowerCase();
  if (t.contains('champions league qualifying') || t.contains('champions league qualification')) {
    return tr('Qualifs Ligue des champions');
  }
  if (t.contains('champions league')) return tr('Ligue des champions');
  if (t.contains('europa league qualifying')) return tr('Qualifs Ligue Europa');
  if (t.contains('europa league')) return tr('Ligue Europa');
  if (t.contains('conference league')) return tr('Ligue Conférence');
  if (t.contains('relegation playoff') || t.contains('relegation play-off')) return tr('Barrage de relégation');
  if (t.contains('relegation')) return tr('Relégation');
  if (t.contains('promotion playoff')) return tr('Barrages de promotion');
  if (t.contains('promotion')) return tr('Promotion');
  if (t.contains('knockout') || t.contains('round of 16')) return tr('Phase à élimination directe');
  if (t.contains('playoff') || t.contains('play-off')) return tr('Barrages');
  if (t.contains('next round') || t.contains('advance')) return tr('Qualifié');
  return text;
}

class StandingRow {
  const StandingRow({
    required this.team,
    required this.rank,
    required this.played,
    required this.won,
    required this.drawn,
    required this.lost,
    required this.goalsFor,
    required this.goalsAgainst,
    required this.goalDiff,
    required this.points,
    this.noteColor,
    this.noteText,
  });
  final TeamRef team;
  final int rank, played, won, drawn, lost, goalsFor, goalsAgainst, points;
  final String goalDiff;
  final String? noteColor;
  final String? noteText;
}

class StandingGroup {
  const StandingGroup(this.name, this.rows);
  final String? name;
  final List<StandingRow> rows;

  static List<StandingGroup> parse(Map<String, dynamic> j) {
    final children = l(j['children']).map(m).toList();
    final groups = children.isEmpty ? [j] : children;
    return groups
        .map((g) {
          final entries = l(m(g['standings'])['entries']).map(m).map((e) {
            final st = {for (final x in l(e['stats']).map(m)) s(x['name']): x};
            int v(String k) => i(m(st[k])['value']) ?? 0;
            final note = m(e['note']);
            return StandingRow(
              team: TeamRef.fromJson(m(e['team'])),
              rank: v('rank'),
              played: v('gamesPlayed'),
              won: v('wins'),
              drawn: v('ties'),
              lost: v('losses'),
              goalsFor: v('pointsFor'),
              goalsAgainst: v('pointsAgainst'),
              goalDiff: s(m(st['pointDifferential'])['displayValue']) ?? '0',
              points: v('points'),
              noteColor: s(note['color']),
              noteText: s(note['description']),
            );
          }).toList()..sort((a, b) => a.rank.compareTo(b.rank));
          return StandingGroup(children.isEmpty ? null : s(g['name']), entries);
        })
        .where((g) => g.rows.isNotEmpty)
        .toList();
  }
}

// ---------- Team ----------
class TeamInfo {
  const TeamInfo({required this.team, this.standingSummary, this.record, this.leagueSlug});
  final TeamRef team;
  final String? standingSummary;
  final String? record;
  final String? leagueSlug;

  factory TeamInfo.fromJson(Map<String, dynamic> j) {
    final t = m(j['team']);
    final items = l(m(t['record'])['items']).map(m).toList();
    return TeamInfo(
      team: TeamRef.fromJson(t),
      standingSummary: s(t['standingSummary']),
      record: s(m(items.firstOrNull)['summary']),
      leagueSlug: s(m(t['defaultLeague'])['slug']),
    );
  }
}

class SquadPlayer {
  const SquadPlayer({
    required this.id,
    required this.name,
    this.jersey,
    this.position,
    this.age,
    this.nationality,
    this.flag,
    this.headshot,
  });
  final String id;
  final String name;
  final String? jersey;
  final String? position;
  final int? age;
  final String? nationality;
  final String? flag;
  final String? headshot;

  factory SquadPlayer.fromJson(Map<String, dynamic> a) => SquadPlayer(
    id: s(a['id']) ?? '',
    name: s(a['displayName']) ?? '',
    jersey: s(a['jersey']),
    position: s(m(a['position'])['displayName']),
    age: i(a['age']),
    nationality: countryFr(s(a['citizenship'])),
    flag: s(m(a['flag'])['href']),
    headshot: s(m(a['headshot'])['href']),
  );
}

// ---------- Player ----------
class PlayerStat {
  const PlayerStat(this.label, this.value);
  final String label;
  final String value;
}

class PlayerProfile {
  const PlayerProfile({
    required this.id,
    required this.name,
    this.team,
    this.position,
    this.jersey,
    this.age,
    this.birthDate,
    this.nationality,
    this.flag,
    this.heightCm,
    this.weightKg,
    this.statsTitle,
    this.stats = const [],
    this.leagueSlug,
  });

  final String id;
  final String name;
  final TeamRef? team;
  final String? position;
  final String? jersey;
  final int? age;
  final String? birthDate;
  final String? nationality;
  final String? flag;
  final int? heightCm;
  final int? weightKg;
  final String? statsTitle;
  final List<PlayerStat> stats;
  final String? leagueSlug;

  String get headshot => 'https://a.espncdn.com/i/headshots/soccer/players/full/$id.png';

  static const _statFr = {
    'Starts-Substitute Appearances': 'Titularisations (entrées)',
    'Total Goals': 'Buts',
    'Assists': 'Passes décisives',
    'Shots': 'Tirs',
    'Saves': 'Arrêts',
    'Goals Conceded': 'Buts encaissés',
    'Clean Sheet': 'Clean sheets',
    'Clean Sheets': 'Clean sheets',
    'Yellow Cards': 'Cartons jaunes',
    'Red Cards': 'Cartons rouges',
    'Fouls Committed': 'Fautes',
    'Appearances': 'Matchs',
    'Tackles': 'Tacles',
    'Total Tackles': 'Tacles',
    'Interceptions': 'Interceptions',
    'Shots On Target': 'Tirs cadrés',
    'Shots on Target': 'Tirs cadrés',
    'Fouls Suffered': 'Fautes subies',
    'Offsides': 'Hors-jeu',
    'Minutes': 'Minutes jouées',
    'Clearances': 'Dégagements',
    'Blocked Shots': 'Tirs contrés',
    'Penalty Kick Saves': 'Penalties arrêtés',
  };

  factory PlayerProfile.fromJson(Map<String, dynamic> j) {
    final a = m(j['athlete']);
    final summary = m(a['statsSummary']);
    final team = m(a['team']);
    int? height, weight;
    final h = RegExp(r"(\d+)'\s*(\d+)").firstMatch(s(a['displayHeight']) ?? '');
    if (h != null) {
      height = ((int.parse(h.group(1)!) * 12 + int.parse(h.group(2)!)) * 2.54).round();
    }
    final w = RegExp(r'(\d+)').firstMatch(s(a['displayWeight']) ?? '');
    if (w != null) weight = (int.parse(w.group(1)!) * 0.4536).round();
    return PlayerProfile(
      id: s(a['id']) ?? '',
      name: s(a['displayName']) ?? '',
      team: team.isEmpty ? null : TeamRef.fromJson(team),
      position: s(m(a['position'])['displayName']),
      jersey: s(a['jersey']),
      age: i(a['age']),
      birthDate: s(a['displayDOB']),
      nationality: countryFr(s(a['citizenship'])),
      flag: s(m(a['flag'])['href']),
      heightCm: height,
      weightKg: weight,
      statsTitle: s(summary['displayName']),
      stats: l(summary['statistics'])
          .map(m)
          .map(
            (x) => PlayerStat(
              _statFr[s(x['displayName'])] != null ? tr(_statFr[s(x['displayName'])]!) : s(x['displayName']) ?? '',
              s(x['displayValue']) ?? '-',
            ),
          )
          .toList(),
      leagueSlug: s(m(j['league'])['slug']),
    );
  }
}

// ---------- Search ----------
enum SearchKind { team, player }

class SearchResult {
  const SearchResult({
    required this.kind,
    required this.id,
    required this.name,
    this.subtitle,
    this.image,
    this.leagueSlug,
  });
  final SearchKind kind;
  final String id;
  final String name;
  final String? subtitle;
  final String? image;
  final String? leagueSlug;
}

// ---------- Videos ----------
enum VideoKind { live, fullMatch, highlights, short, other }

enum LiveStreamState { onAir, upcoming, replay }

/// An official live stream, linked to its ESPN fixture when the title names both teams.
class OfficialLive {
  const OfficialLive(this.video, this.match);
  final VideoItem video;
  final MatchSummary? match;

  /// The fixture knows best: live now, not started, or over.
  LiveStreamState get state {
    final m = match;
    if (m == null) return video.liveState;
    if (m.isLive) return LiveStreamState.onAir;
    return m.state == MatchState.pre ? LiveStreamState.upcoming : LiveStreamState.replay;
  }
}

/// The fixture a stream is about, among [fixtures]: both teams named in the title, in the right
/// competition (the A-Leagues channel streams men's and women's matches of the same clubs), and no other
/// club of these fixtures named more precisely ("Melbourne Victory v Perth Glory" is not Perth Glory -
/// Melbourne City). The most precise fixture wins, then the closest to [now].
MatchSummary? streamFixture(VideoItem v, Iterable<MatchSummary> fixtures, DateTime now) {
  final women = titleIsWomen(v.title);
  final pool = fixtures.where((m) => leagueIsWomen(m.leagueSlug) == women).toList();
  int named(MatchSide s) {
    final a = titleMentionScore(v.title, s.team.name), b = titleMentionScore(v.title, s.team.short);
    return a > b ? a : b;
  }

  final others = {
    for (final m in pool) ...[m.home, m.away],
  };
  bool fits(MatchSummary m) {
    if (!v.isAboutMatch(m)) return false;
    final h = named(m.home), a = named(m.away);
    final weakest = h < a ? h : a;
    return !others.any((o) => o.team.name != m.home.team.name && o.team.name != m.away.team.name && named(o) > weakest);
  }

  final candidates = pool.where(fits).toList()
    ..sort((a, b) {
      final s = v.matchScore(b).compareTo(v.matchScore(a));
      return s != 0 ? s : a.date.difference(now).abs().compareTo(b.date.difference(now).abs());
    });
  return candidates.firstOrNull;
}

/// Lower case without accents, so "Fürth" (YouTube) matches "Furth" (ESPN).
String foldName(String s) {
  const from = 'àáâãäåçèéêëìíîïñòóôõöøùúûüýÿışğ';
  const to = 'aaaaaaceeeeiiiinoooooouuuuyyisg';
  final b = StringBuffer();
  for (final r in s.toLowerCase().runes) {
    final c = String.fromCharCode(r);
    final k = from.indexOf(c);
    b.write(k < 0 ? c : to[k]);
  }
  return b.toString().replaceAll('ß', 'ss');
}

/// Words too common in club names to identify one club.
const _genericWords = {
  'united',
  'city',
  'real',
  'club',
  'sporting',
  'athletic',
  'atletico',
  'inter',
  'olympique',
  'borussia',
  'eintracht',
  'dynamo',
  'union',
  'racing',
  'stade',
  'deportivo',
  'saint',
  'sport',
  'bayer',
  'football',
};

/// English names used by ESPN -> names used by the clubs' own channels.
const _nameAliases = {'cologne': 'koln', 'munich': 'munchen', 'nuremberg': 'nurnberg', 'milan': 'milano'};

/// Distinctive words of a team name, e.g. "SpVgg Greuther Fürth" -> {spvgg greuther furth, spvgg, greuther, furth}.
Set<String> teamKeys(String name) {
  final n = foldName(name).trim();
  // Without the club type: "Melbourne City FC" is "Melbourne City" in titles, "FC GOA" is "Goa".
  final bare = n.replaceAll(RegExp(r'(^|\s)(fc|sc|cf|afc|ac|sv|fk|sk|cd|ud|bk)(?=\s|$)'), ' ').trim();
  return {
    if (n.isNotEmpty) n,
    if (bare.length > 2 && bare != n && !_genericWords.contains(bare)) bare.replaceAll(RegExp(r'\s+'), ' '),
    for (final w in n.split(RegExp(r'[^a-z0-9]+')))
      if (w.length > 3 && !_genericWords.contains(w)) _nameAliases[w] ?? w,
  };
}

/// Where the folded [title] names the team: start and end of every name key found, whole words only
/// ("Bayer" is not "Bayern").
List<(int, int)> _mentions(String title, String teamName) => [
  for (final k in teamKeys(teamName))
    for (final m in RegExp('(^|[^a-z0-9])${RegExp.escape(k)}(?=\$|[^a-z0-9])').allMatches(title))
      (m.start + m.group(1)!.length, m.end),
];

/// How precisely [title] names the team: length of the longest name key found; 0 when the team is not
/// named. "Western Sydney Wanderers" names Western Sydney (9: "wanderers") better than Sydney FC (6: "sydney").
int titleMentionScore(String title, String teamName) =>
    _mentions(foldName(title), teamName).fold(0, (best, m) => m.$2 - m.$1 > best ? m.$2 - m.$1 : best);

/// Whether [title] names the team (whole words only: "Bayer" is not "Bayern").
bool titleMentions(String title, String teamName) => titleMentionScore(title, teamName) > 0;

/// Women's football in a title ("A-League Women", "Ninja A-League", "Frauen"…).
bool titleIsWomen(String title) =>
    RegExp(r'women|ninja a-league|feminin|frauen|femenil|femminile|liga f\b|\bwsl\b|nwsl|\bw-league|uwcl|ladies')
        .hasMatch(foldName(title));

/// Women's competition from its ESPN slug (`aus.w.1`, `usa.nwsl`, `uefa.wchampions`).
bool leagueIsWomen(String? slug) =>
    slug != null && (slug.contains('nwsl') || (slug.contains('.w') && !slug.contains('.world')));

/// Whether a title names two sides: "Home vs Away", "Home v Away", "HOME X AWAY", or a short "Home - Away"
/// ("England - Spain: UEFA Friendship Cup"), but not a talk show title with a dash in it.
bool titleNamesTwoSides(String title) {
  final t = ' ${title.toLowerCase()} ';
  if (RegExp(r'\svs?\.?\s|\s[x×]\s').hasMatch(t)) return true;
  int words(String s) => s.split(RegExp(r'\s+')).where((w) => RegExp(r'\p{L}', unicode: true).hasMatch(w)).length;
  for (final segment in t.split(RegExp(r'[|¦:]'))) {
    final sides = segment.split(RegExp(r'\s[-–]\s'));
    if (sides.length == 2 && sides.every((s) => words(s) > 0 && words(s) <= 4)) return true;
  }
  return false;
}

/// Shows around a match (preview, press conference, draw, fantasy…), not the match itself.
final _showWords = RegExp(
  r'previa|pre-?match|post-?match|pre-?game|warm[ -]?up|rueda de prensa|press conference|conference de presse|'
  r'conferenza|sorteo|\bdraw\b|tirage|countdown|fantasy|podcast|\bshow\b|watchalong|\breact|awards|media ?day|'
  r'studio|ask fabrizio|q&a|calendario|calendar|training|entrenamiento|allenamento|le sav\b',
);

final _liveWords = RegExp(
  r'(^|[^a-z])live([^a-z]|$)|en direct|en vivo|en directo|in diretta|ao vivo|🔴|livestream|live stream',
);
final _replayWords = RegExp(
  r'replay|rediffusion|repeticion|full match|match complet|partido completo|'
  r'jogo completo|full game|90 minutes',
);
final _highlightWords = RegExp(
  r'highlight|résumé|resume|resumen|melhores momentos|all goals|every goal|goals|buts|extended',
);

/// Where a match is shown officially (from ESPN; mostly US broadcasters).
class Broadcast {
  const Broadcast({required this.name, required this.streaming, this.region});
  final String name;
  final bool streaming;
  final String? region;
}

class VideoItem {
  const VideoItem({
    required this.id,
    required this.title,
    required this.channel,
    required this.published,
    this.description,
    this.shortLink = false,
    this.embeddable = true,
    this.views,
    this.channelId = '',
    this.stream = false,
    this.liveNow = false,
  });
  final String id;
  final String title;
  final String channel;
  final DateTime published;
  final String? description;

  /// False when the channel only allows its videos on YouTube itself.
  final bool embeddable;

  /// View count from the RSS feed; 0 for a live that is only scheduled.
  final int? views;
  final String channelId;

  /// True when the RSS entry links to youtube.com/shorts/.
  final bool shortLink;

  /// From the channel's live streams playlist: a stream on air, scheduled or over. Some channels
  /// (A-Leagues, CAF, UEFA) title their match streams without any "live" word.
  final bool stream;

  /// On air now: YouTube lists the streams on air above newer entries of the live playlist.
  final bool liveNow;

  String get thumbnail => 'https://i.ytimg.com/vi/$id/hqdefault.jpg';

  /// What the title says the video is (official channels label lives and full matches clearly).
  VideoKind get kind {
    final t = foldName(title);
    if (isShort) return VideoKind.short;
    final replay = _replayWords.hasMatch(t);
    // "Full Match LIVE 🔴" is a live; "FULL REPLAY: …" or "FULL MATCH: Final …" is a stream that is over.
    if (_liveWords.hasMatch(t) && !t.contains('replay') || stream && !replay) return VideoKind.live;
    if (replay) return VideoKind.fullMatch;
    if (_highlightWords.hasMatch(t)) return VideoKind.highlights;
    return VideoKind.other;
  }

  /// A live of a match itself, not a show around it (preview, press conference, draw…).
  bool get isMatchLive => kind == VideoKind.live && titleNamesTwoSides(title) && !_showWords.hasMatch(foldName(title));

  /// A live announced in advance: channels publish it days before, and nobody has watched it yet.
  bool get isUpcoming => kind == VideoKind.live && views == 0 && !liveNow;

  /// On air: the live playlist says so; for a "LIVE" title of the uploads feed, published in the last few hours
  /// and already watched. (A stream that is over is dated by its end in the live playlist.)
  bool get isRecentLive =>
      kind == VideoKind.live &&
      !isUpcoming &&
      (stream ? liveNow : DateTime.now().difference(published) < const Duration(hours: 6));

  /// What the title and view count alone say about a live (see [OfficialLive] for the fixture-based answer).
  LiveStreamState get liveState =>
      isUpcoming ? LiveStreamState.upcoming : (isRecentLive ? LiveStreamState.onAir : LiveStreamState.replay);

  /// How well the title names both teams of [m]; 0 when one of them is missing. Several fixtures can match
  /// ("Sydney" is in Sydney FC and Western Sydney): the highest score is the right one.
  int matchScore(MatchSummary m) {
    final t = foldName(title);
    List<(int, int)> side(MatchSide s) => [..._mentions(t, s.team.name), ..._mentions(t, s.team.short)];
    final away = side(m.away);
    var best = 0;
    for (final h in side(m.home)) {
      for (final a in away) {
        // One word cannot name both teams: "Melbourne" in "Macarthur v Melbourne City" is not Melbourne Victory.
        if (h.$1 < a.$2 && a.$1 < h.$2) continue;
        final score = (h.$2 - h.$1) + (a.$2 - a.$1);
        if (score > best) best = score;
      }
    }
    return best;
  }

  /// True when the title names both teams (official live streams are titled "Home vs. Away | …").
  bool isAboutMatch(MatchSummary m) => matchScore(m) > 0;

  /// Channels stream one match several times (English, Hindi, vertical…): the higher, the better here.
  int get versionScore {
    final t = title.toLowerCase();
    var s = embeddable ? 1 : 0;
    if (t.contains('vertical')) s -= 4;
    if (RegExp(r'english|french|français|\((en|fr)\)').hasMatch(t)) s += 2;
    // Hindi, Arabic, Japanese, Chinese or Korean commentary.
    if (RegExp(r'[ऀ-ॿ؀-ۿ぀-ヿ一-鿿가-힯]').hasMatch(title)) s -= 1;
    return s;
  }

  /// The title without its version tags, so the versions of one stream group together.
  String get versionlessTitle =>
      foldName(title)
          .replaceAll(RegExp(r'\([^)]*\)'), ' ')
          .replaceAll(RegExp(r'vertical|live|🔴'), ' ')
          .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
          .trim();
  bool get isShort => shortLink || title.toLowerCase().contains('#short');
  String get url => isShort ? 'https://www.youtube.com/shorts/$id' : 'https://www.youtube.com/watch?v=$id';
}
