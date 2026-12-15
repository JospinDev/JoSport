import 'dart:isolate';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/api.dart';
import '../data/leagues.dart';
import '../data/models.dart';
import '../data/prediction.dart';

final api = Api.instance;

DateTime dayOnly(DateTime d) => DateTime(d.year, d.month, d.day);

final matchesOfDayProvider = FutureProvider.autoDispose.family<List<MatchSummary>, DateTime>(
  (ref, day) => api.matchesOfDay(day),
);

final matchDetailProvider = FutureProvider.autoDispose.family<MatchDetail, (String, String?)>(
  (ref, args) => api.matchDetail(args.$1, args.$2),
);

/// Key: (league slug, home name, home short name, away name, away short name, kick-off of a finished match).
typedef MatchVideosKey = (String?, String, String, String, String, DateTime?);

MatchVideosKey matchVideosKey(MatchSummary m) => (
  m.leagueSlug,
  m.home.team.name,
  m.home.team.short,
  m.away.team.name,
  m.away.team.short,
  m.state == MatchState.post ? m.date : null,
);

/// The competition channel's clips of the match and, once it is over, its highlights from broadcasters
/// or the clubs when that channel has none.
final matchVideosProvider = FutureProvider.autoDispose.family<List<VideoItem>, MatchVideosKey>((ref, k) async {
  final own = await api.matchVideos(k.$1, [k.$2, k.$3, k.$4, k.$5]);
  final ended = k.$6;
  if (ended == null || own.any((v) => v.kind == VideoKind.highlights || v.kind == VideoKind.fullMatch)) return own;
  MatchSide side(String name, String short) => MatchSide(
    team: TeamRef(id: '', name: name, shortName: short),
  );
  final m = MatchSummary(
    id: '',
    date: ended,
    state: MatchState.post,
    statusName: '',
    shortDetail: '',
    clock: '',
    home: side(k.$2, k.$3),
    away: side(k.$4, k.$5),
  );
  final found = await api.matchHighlights(m).onError<Object>((_, _) => <VideoItem>[]);
  final seen = {for (final v in own) v.id};
  return [...found.where((v) => seen.add(v.id)).take(6), ...own];
});

/// Highlights of the main matches played yesterday and today, most important competitions first.
final yesterdayHighlightsProvider = FutureProvider.autoDispose<List<VideoItem>>((ref) async {
  final now = DateTime.now();
  final days = [DateTime(now.year, now.month, now.day), DateTime(now.year, now.month, now.day - 1)];
  final played = [
    for (final list in await Future.wait(days.map((d) => api.matchesOfDay(d).onError<Object>((_, _) => []))))
      ...list.where((m) => m.state == MatchState.post && leagueRank(m.leagueId) < 999),
  ]..sort((a, b) => leagueRank(a.leagueId).compareTo(leagueRank(b.leagueId)));
  final lists = await Future.wait(
    played.take(10).map((m) => api.matchHighlights(m).onError<Object>((_, _) => <VideoItem>[])),
  );
  return [for (final l in lists) ?l.firstOrNull];
});

final standingsProvider = FutureProvider.autoDispose.family<List<StandingGroup>, String>(
  (ref, slug) => api.standings(slug),
);

final leagueMonthProvider = FutureProvider.autoDispose.family<List<MatchSummary>, (String, DateTime)>(
  (ref, args) => api.leagueMonth(args.$1, args.$2),
);

final teamProvider = FutureProvider.autoDispose.family<TeamInfo, (String, String?)>(
  (ref, args) => api.team(args.$1, args.$2),
);

final teamResultsProvider = FutureProvider.autoDispose.family<List<MatchSummary>, (String, String?)>(
  (ref, args) => api.teamSchedule(args.$1, upcoming: false),
);

final teamFixturesProvider = FutureProvider.autoDispose.family<List<MatchSummary>, (String, String?)>(
  (ref, args) => api.teamSchedule(args.$1, upcoming: true),
);

final rosterProvider = FutureProvider.autoDispose.family<List<SquadPlayer>, (String, String?)>(
  (ref, args) => api.roster(args.$1, args.$2),
);

final playerProvider = FutureProvider.autoDispose.family<PlayerProfile, String>((ref, id) => api.player(id));

final searchProvider = FutureProvider.autoDispose.family<List<SearchResult>, String>(
  (ref, q) => q.trim().length < 2 ? Future.value(const []) : api.search(q),
);

/// Pre-match predictions of a day's matches (ESPN tables, recent form, bookmaker odds), most important
/// competitions first. Matches with neither a table nor odds are left out: there is nothing to go on.
final predictionsProvider = FutureProvider.autoDispose.family<List<(MatchSummary, Prediction)>, DateTime>(
  (ref, day) async => predictionsOf(await ref.watch(matchesOfDayProvider(day).future)),
);

/// See [predictionsProvider].
Future<List<(MatchSummary, Prediction)>> predictionsOf(List<MatchSummary> matches) async {
  final upcoming = matches.where((m) => m.state == MatchState.pre && !m.isCancelled).toList();
  final tables = <String, List<StandingGroup>>{};
  await Future.wait(
    {
      for (final m in upcoming)
        if (m.leagueSlug != null) m.leagueSlug!,
    }.map((slug) async {
      try {
        tables[slug] = await api.standings(slug);
      } on Object {
        // No table (cup, friendly): odds and form only.
      }
    }),
  );
  // A hundred matches of score grids and fits: on another thread, so the screen stays smooth.
  return Isolate.run(
    () =>
        [for (final m in upcoming) (m, predictMatch(m, table: tables[m.leagueSlug] ?? const []))]
            .where((x) => x.$2.basis != PredictionBasis.form)
            .toList()
          ..sort((a, b) {
            final t = leagueTier(a.$1.leagueId).compareTo(leagueTier(b.$1.leagueId));
            if (t != 0) return t;
            final r = leagueRank(a.$1.leagueId).compareTo(leagueRank(b.$1.leagueId));
            return r != 0 ? r : a.$1.date.compareTo(b.$1.date);
          }),
  );
}

/// null = every official channel.
final videosProvider = FutureProvider.autoDispose.family<List<VideoItem>, String?>(
  (ref, channelId) => api.videos(channelId == null ? officialChannels.map((c) => c.id) : [channelId]),
);

/// Official live streams of every channel (on air, scheduled, replays), each linked to its fixture in the
/// schedule of the competitions the channel covers, so we know the kick-off time and whether it is live.
final officialLivesProvider = FutureProvider.autoDispose<List<OfficialLive>>(
  (ref) => officialLives(ref.watch(videosProvider(null).future).onError<Object>((_, _) => <VideoItem>[])),
);

/// See [officialLivesProvider]; [uploads] are the channels' latest uploads (lives show there too).
Future<List<OfficialLive>> officialLives(Future<List<VideoItem>> uploads) async {
  final streams = await api.lives(officialChannels.map((c) => c.id));
  // The live playlists first: their entries know whether they are on air.
  final seen = <String>{};
  final lives = [
    for (final v in [...streams, ...await uploads])
      if (v.isMatchLive && seen.add(v.id)) v,
  ];
  final now = DateTime.now();
  final months = {DateTime(now.year, now.month), if (now.day > 23) DateTime(now.year, now.month + 1)};
  final slugs = {for (final v in lives) ...leagues.where((l) => l.youtubeChannelId == v.channelId).map((l) => l.slug)};
  final fixtures = <MatchSummary>[];
  Future<void> load(String slug, DateTime month) async {
    try {
      fixtures.addAll(await api.leagueMonth(slug, month));
    } on Object {
      // Schedule unavailable: the video's own data is used.
    }
  }

  await Future.wait([
    for (final s in slugs)
      for (final m in months) load(s, m),
  ]);
  OfficialLive link(VideoItem v) => OfficialLive(v, streamFixture(v, fixtures, now));

  DateTime when(OfficialLive l) => l.match?.date ?? l.video.published;
  // One entry per match: of its versions (English, Hindi, vertical…), the best one.
  final best = <String, OfficialLive>{};
  for (final l in lives.map(link)) {
    final key = l.match?.id ?? l.video.versionlessTitle;
    final kept = best[key];
    if (kept == null || l.video.versionScore > kept.video.versionScore) best[key] = l;
  }
  // Streams that are over stay two days, as replays.
  final list = best.values
      .where((l) => l.state != LiveStreamState.replay || now.difference(when(l)) < const Duration(days: 2))
      .toList();
  int rank(OfficialLive l) => l.state.index; // on air, then scheduled, then replays
  list.sort((a, b) {
    final r = rank(a).compareTo(rank(b));
    if (r != 0) return r;
    // Scheduled: soonest first. Others: most recent first.
    return a.state == LiveStreamState.upcoming ? when(a).compareTo(when(b)) : when(b).compareTo(when(a));
  });
  return list.take(24).toList();
}
