import 'dart:isolate';

import 'package:intl/intl.dart';
import 'package:xml/xml.dart';

import '../core/http_json.dart';
import 'highlights.dart';
import 'leagues.dart';
import 'models.dart';
import '../core/i18n.dart';

/// Public ESPN JSON endpoints (no key, no quota) + official YouTube RSS feeds.
class Api {
  Api._();
  static final instance = Api._();

  final _http = HttpJson.instance;
  static const _site = 'https://site.api.espn.com/apis/site/v2/sports/soccer';
  static const _v2 = 'https://site.api.espn.com/apis/v2/sports/soccer';
  static const _web = 'https://site.web.api.espn.com/apis';

  static final _dayFmt = DateFormat('yyyyMMdd');

  // ---------------- Matches ----------------

  /// Every match (all competitions) played on the given local calendar day.
  Future<List<MatchSummary>> matchesOfDay(DateTime day) async {
    final start = DateTime(day.year, day.month, day.day);
    final end = start.add(const Duration(days: 1));
    // ESPN groups days by US time; ask every ESPN day that overlaps the local day.
    final keys = <String>{};
    for (final offset in const [0, -4, -5]) {
      for (var t = start.toUtc(); t.isBefore(end.toUtc()); t = t.add(const Duration(hours: 1))) {
        keys.add(_dayFmt.format(t.add(Duration(hours: offset))));
      }
      keys.add(_dayFmt.format(end.toUtc().subtract(const Duration(minutes: 1)).add(Duration(hours: offset))));
    }
    final now = DateTime.now();
    final isToday = now.isAfter(start) && now.isBefore(end);
    final ttl = isToday
        ? const Duration(seconds: 20)
        : (end.isBefore(now) ? const Duration(minutes: 10) : const Duration(minutes: 3));

    final results = await Future.wait(
      keys.map((k) async {
        try {
          final j = m(await _http.json('$_site/all/scoreboard?dates=$k&limit=500', ttl: ttl));
          return l(j['events']).map((e) => MatchSummary.fromEvent(m(e))).toList();
        } on ApiException {
          return <MatchSummary>[];
        }
      }),
    );
    final byId = <String, MatchSummary>{};
    for (final list in results) {
      for (final match in list) {
        byId[match.id] = match;
      }
    }
    if (byId.isEmpty && results.every((r) => r.isEmpty)) {
      // Distinguish "no matches" from "no network": retry one key to surface the error.
      await _http.json('$_site/all/scoreboard?dates=${keys.first}&limit=500', ttl: ttl);
    }
    return byId.values.where((x) => !x.date.isBefore(start) && x.date.isBefore(end)).toList()
      ..sort((a, b) => a.date.compareTo(b.date));
  }

  /// Matches of one competition for a whole month.
  Future<List<MatchSummary>> leagueMonth(String slug, DateTime month) async {
    final key = DateFormat('yyyyMM').format(month);
    final j = m(await _http.json('$_site/$slug/scoreboard?dates=$key', ttl: const Duration(minutes: 2)));
    final league = m(l(j['leagues']).firstOrNull);
    return l(j['events'])
        .map((e) => MatchSummary.fromEvent(m(e), leagueSlug: slug, leagueNameOverride: s(league['name'])))
        .toList()
      ..sort((a, b) => a.date.compareTo(b.date));
  }

  /// One match as the scoreboard has it (score, status, scorers): about 2 KB, for live alerts.
  Future<MatchSummary> event(String id) async =>
      MatchSummary.fromEvent(m(await _http.json('$_site/all/scoreboard/$id', ttl: const Duration(seconds: 20))));

  Future<MatchDetail> matchDetail(String id, String? slug) async {
    final j = m(await _http.json('$_site/${slug ?? 'all'}/summary?event=$id', ttl: const Duration(seconds: 15)));
    return MatchDetail.fromJson(j, leagueSlug: slug);
  }

  // ---------------- Competitions ----------------

  Future<List<StandingGroup>> standings(String slug) async {
    final j = m(await _http.json('$_v2/$slug/standings', ttl: const Duration(minutes: 10)));
    return StandingGroup.parse(j);
  }

  // ---------------- Teams ----------------

  Future<TeamInfo> team(String id, String? slug) async {
    final j = m(await _http.json('$_site/${slug ?? 'all'}/teams/$id', ttl: const Duration(minutes: 10)));
    return TeamInfo.fromJson(j);
  }

  /// Past results (fixture=false) or upcoming matches (fixture=true), every competition
  /// (league, cups, Europe…): the `all` schedule is richer than a single league's.
  Future<List<MatchSummary>> teamSchedule(String id, {required bool upcoming}) async {
    final url = '$_site/all/teams/$id/schedule${upcoming ? '?fixture=true' : ''}';
    final j = m(await _http.json(url, ttl: const Duration(minutes: 5)));
    final list = l(j['events']).map((e) => MatchSummary.fromEvent(m(e))).toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    return upcoming ? list : list.reversed.toList();
  }

  Future<List<SquadPlayer>> roster(String id, String? slug) async {
    // The roster endpoint needs a real league: fall back to the team's default league.
    final league = slug ?? (await team(id, null)).leagueSlug;
    if (league == null) return [];
    final j = m(await _http.json('$_site/$league/teams/$id/roster', ttl: const Duration(hours: 1)));
    return l(j['athletes']).map((a) => SquadPlayer.fromJson(m(a))).toList();
  }

  // ---------------- Players ----------------

  Future<PlayerProfile> player(String id) async {
    final j = m(await _http.json('$_web/common/v3/sports/soccer/athletes/$id', ttl: const Duration(minutes: 30)));
    return PlayerProfile.fromJson(j);
  }

  // ---------------- Search ----------------

  Future<List<SearchResult>> search(String query) async {
    final q = Uri.encodeQueryComponent(query.trim());
    final j = m(await _http.json('$_web/search/v2?query=$q&limit=12', ttl: const Duration(minutes: 5)));
    final out = <SearchResult>[];
    for (final group in l(j['results']).map(m)) {
      final type = s(group['type']);
      if (type != 'team' && type != 'player') continue;
      for (final c in l(group['contents']).map(m)) {
        final uid = s(c['uid']) ?? '';
        if (!uid.startsWith('s:600')) continue; // football only
        final id = RegExp(type == 'team' ? r't:(\d+)' : r'a:(\d+)').firstMatch(uid)?.group(1);
        if (id == null) continue;
        final slug = s(c['defaultLeagueSlug']);
        // Teams: the subtitle is the league name in English ("Turkish Super Lig"), use ours when known.
        final subtitle = type == 'team' ? (leagueBySlug(slug)?.name ?? s(c['subtitle'])) : s(c['subtitle']);
        out.add(
          SearchResult(
            kind: type == 'team' ? SearchKind.team : SearchKind.player,
            id: id,
            name: s(c['displayName']) ?? '',
            subtitle: subtitle,
            image: s(m(c['image'])['default']),
            leagueSlug: slug,
          ),
        );
      }
    }
    return out;
  }

  // ---------------- Videos (official YouTube channels) ----------------

  Future<List<VideoItem>> channelVideos(String channelId) =>
      _feed('https://www.youtube.com/feeds/videos.xml?channel_id=$channelId', channelId);

  /// The channel's live streams, on air, scheduled or over (15 at most), from YouTube's automatic "UULV"
  /// playlist. The uploads feed misses them when shorts and clips push them out of its 15 entries.
  Future<List<VideoItem>> channelLives(String channelId) => _feed(
    'https://www.youtube.com/feeds/videos.xml?playlist_id=UULV${channelId.substring(2)}',
    channelId,
    streams: true,
  );

  /// Live streams of several channels; a channel that fails is skipped.
  Future<List<VideoItem>> lives(Iterable<String> channelIds) async {
    final lists = await Future.wait(channelIds.map((id) => _orEmpty(channelLives(id))));
    return lists.expand((x) => x).toList();
  }

  static Future<List<VideoItem>> _orEmpty(Future<List<VideoItem>> f) async {
    try {
      return await f;
    } on Object {
      return [];
    }
  }

  Future<List<VideoItem>> _feed(String url, String channelId, {bool streams = false}) async {
    final body = await _http.text(url, ttl: Duration(minutes: streams ? 2 : 10));
    final doc = XmlDocument.parse(body);
    final channel = doc.rootElement.getElement('title')?.innerText ?? '';
    final embeddable = channelById(channelId)?.embeddable ?? true;
    final entries = doc.findAllElements('entry').toList();
    DateTime published(XmlElement e) =>
        DateTime.tryParse(e.findAllElements('published', namespaceUri: '*').firstOrNull?.innerText ?? '')?.toLocal() ??
        DateTime(2000);
    int? views(XmlElement e) =>
        int.tryParse(e.findAllElements('statistics', namespaceUri: '*').firstOrNull?.getAttribute('views') ?? '');

    // The playlist puts the streams on air first, above newer entries, while they keep the date they
    // were announced: the leading entries older than one listed below them are live now.
    final onAir = <int>{};
    if (streams) {
      for (var i = 0; i < entries.length; i++) {
        final below = entries.skip(i + 1).map(published).fold(DateTime(2000), (a, b) => b.isAfter(a) ? b : a);
        if (!published(entries[i]).isBefore(below)) break;
        if ((views(entries[i]) ?? 0) > 0) onAir.add(i);
      }
    }
    return [
      for (final (i, e) in entries.indexed)
        VideoItem(
          shortLink: (e.findElements('link').firstOrNull?.getAttribute('href') ?? '').contains('/shorts/'),
          embeddable: embeddable,
          channelId: channelId,
          views: views(e),
          stream: streams,
          liveNow: onAir.contains(i),
          id: e.findAllElements('videoId', namespaceUri: '*').firstOrNull?.innerText ?? '',
          title: e.getElement('title')?.innerText ?? '',
          channel: e.getElement('author')?.getElement('name')?.innerText ?? channel,
          published: published(e),
          description: e.findAllElements('description', namespaceUri: '*').firstOrNull?.innerText,
        ),
    ].where((v) => v.id.isNotEmpty).toList();
  }

  Future<List<VideoItem>> videos(Iterable<String> channelIds) async {
    final lists = await Future.wait(
      channelIds.map((id) async {
        try {
          return await channelVideos(id);
        } on Object {
          return <VideoItem>[];
        }
      }),
    );
    final all = lists.expand((x) => x).toList()..sort((a, b) => b.published.compareTo(a.published));
    if (all.isEmpty) throw ApiException(tr('Impossible de charger les vidéos.'));
    return all;
  }

  /// A photo of a player from Wikipedia (Wikimedia Commons) when ESPN has none, which is most of the time.
  Future<String?> wikiPhoto(String name) async {
    final q = Uri.encodeQueryComponent('$name footballer');
    final j = m(
      await _http.json(
        'https://en.wikipedia.org/w/api.php?action=query&generator=search&gsrsearch=$q&gsrlimit=1'
        '&prop=pageimages&piprop=thumbnail&pithumbsize=320&format=json',
        ttl: const Duration(days: 7),
      ),
    );
    final page = m(m(j['query'])['pages']).values.map(m).firstOrNull;
    if (page == null) return null;
    // The page must be about this player: one of their names in its title.
    final title = foldName(s(page['title']) ?? '');
    final words = foldName(name).split(RegExp(r'\s+')).where((w) => w.length > 2);
    if (!words.any(title.contains)) return null;
    return s(m(page['thumbnail'])['source']);
  }

  /// Highlights of a finished match found by a YouTube search (broadcasters, leagues and the clubs first):
  /// the leagues' own channels no longer post every match.
  Future<List<VideoItem>> matchHighlights(MatchSummary m) async {
    final q = '${m.home.team.name} ${m.away.team.name} highlights';
    final hit = _searches[q];
    if (hit != null && DateTime.now().difference(hit.$1) < const Duration(minutes: 30)) {
      return highlightsIn(hit.$2, m, DateTime.now());
    }
    final html = await _http.page(
      'https://www.youtube.com/results?search_query=${Uri.encodeQueryComponent(q)}&sp=EgIQAQ%253D%253D',
    );
    final found = await Isolate.run(() => parseSearch(html));
    _searches[q] = (DateTime.now(), found);
    return highlightsIn(found, m, DateTime.now());
  }

  final _searches = <String, (DateTime, List<FoundVideo>)>{};

  /// Official clips about the match from the competition's channel: videos naming both teams first
  /// (the match's own live stream, full match or highlights), then other clips of either team.
  /// [teamNames] = home name, home short name, away name, away short name.
  Future<List<VideoItem>> matchVideos(String? leagueSlug, List<String> teamNames) async {
    final channel = leagueBySlug(leagueSlug)?.youtubeChannelId;
    if (channel == null) return [];
    final feeds = await Future.wait([_orEmpty(channelLives(channel)), channelVideos(channel)]);
    final seen = <String>{};
    final list = [
      for (final feed in feeds)
        for (final v in feed)
          if (seen.add(v.id)) v,
    ];
    bool names(VideoItem v, String a, String b) => titleMentions(v.title, a) || titleMentions(v.title, b);
    bool home(VideoItem v) => names(v, teamNames[0], teamNames[1]);
    bool away(VideoItem v) => names(v, teamNames[2], teamNames[3]);
    // English before Hindi or vertical versions of the same stream; otherwise the feeds' order.
    final both = list.where((v) => home(v) && away(v) && !(v.kind == VideoKind.live && !v.isMatchLive)).toList();
    final rank = {for (final (i, v) in both.indexed) v.id: i};
    both.sort((a, b) {
      final s = b.versionScore.compareTo(a.versionScore);
      return s != 0 ? s : rank[a.id]!.compareTo(rank[b.id]!);
    });
    // A live stream naming only one of the teams is another match.
    final either = list.where((v) => v.kind != VideoKind.live && (home(v) != away(v)));
    return [...both, ...either].take(6).toList();
  }
}
