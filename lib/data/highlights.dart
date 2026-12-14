import 'dart:convert';

import 'models.dart';

/// YouTube channels allowed to show a match's highlights: broadcasters, leagues and federations (by name,
/// verified channels only), plus the two clubs' own channels. Re-uploads by anyone else are left out.
const _broadcasters = [
  'cbs sports golazo',
  'tnt sports',
  'bein sports',
  'canal+',
  'canal plus',
  'dazn',
  'sky sports',
  'sky sport',
  'espn',
  'movistar',
  'rmc sport',
  'prime video',
  'supersport',
  'nbc sports',
  'fox soccer',
  'fox sports',
  'tudn',
  'telemundo',
  'univision',
  'optus sport',
  'sportv',
  'bbc sport',
  'itv sport',
  'rai sport',
  'sport tv',
  'dsports',
  'onefootball',
  'paramount+',
  'viaplay',
  'eleven sports',
  'polsat sport',
  'nova sport',
  'arena sport',
  'premier league',
  'laliga',
  'ligue 1',
  'serie a',
  'bundesliga',
  'uefa',
  'fifa',
  'caf',
  'conmebol',
  'concacaf',
  'mls',
  'liga mx',
  'eredivisie',
  'liga portugal',
  'super lig',
  'spfl',
  'efl',
  'saudi pro league',
  'roshn',
  'j.league',
  'isl',
  'a-leagues',
  'afc',
  'k league',
  'jupiler pro league',
  'championship',
];

/// One search result.
class FoundVideo {
  const FoundVideo(this.id, this.title, this.channel, this.channelId, this.verified, this.seconds, this.ago);
  final String id, title, channel, channelId;
  final bool verified;
  final int? seconds;
  final Duration? ago;
}

/// The videos of a YouTube search page (runs on another thread: the page is over 1 MB).
List<FoundVideo> parseSearch(String html) {
  const marker = 'var ytInitialData = ';
  final start = html.indexOf(marker);
  if (start < 0) return const [];
  final end = html.indexOf(';</script>', start);
  if (end < 0) return const [];
  final Object? data;
  try {
    data = jsonDecode(html.substring(start + marker.length, end));
  } on FormatException {
    return const [];
  }
  final out = <FoundVideo>[];
  void walk(Object? o) {
    if (o is Map) {
      final v = o['videoRenderer'];
      if (v is Map) {
        final owner = ((v['ownerText'] as Map?)?['runs'] as List?)?.firstOrNull as Map?;
        final badges = (v['ownerBadges'] as List?) ?? const [];
        out.add(
          FoundVideo(
            '${v['videoId']}',
            '${((v['title'] as Map?)?['runs'] as List?)?.firstOrNull?['text'] ?? ''}',
            '${owner?['text'] ?? ''}',
            '${((owner?['navigationEndpoint'] as Map?)?['browseEndpoint'] as Map?)?['browseId'] ?? ''}',
            badges.any((b) => '${(b as Map)['metadataBadgeRenderer']?['style']}'.contains('VERIFIED')),
            _seconds('${(v['lengthText'] as Map?)?['simpleText'] ?? ''}'),
            _ago('${(v['publishedTimeText'] as Map?)?['simpleText'] ?? ''}'),
          ),
        );
      }
      o.values.forEach(walk);
    } else if (o is List) {
      o.forEach(walk);
    }
  }

  walk(data);
  return out;
}

int? _seconds(String t) {
  final parts = t.split(':').map(int.tryParse).toList();
  if (parts.isEmpty || parts.contains(null)) return null;
  return parts.fold<int>(0, (acc, p) => acc * 60 + p!);
}

/// "17 hours ago", "il y a 17 h", "Streamed 2 days ago", "il y a 1 j".
Duration? _ago(String t) {
  final m = RegExp(r'(\d+)\s*(\p{L}+)', unicode: true).firstMatch(t.toLowerCase());
  if (m == null) return null;
  final n = int.parse(m.group(1)!);
  final u = m.group(2)!;
  if (u.startsWith('min')) return Duration(minutes: n);
  if (u.startsWith('h')) return Duration(hours: n);
  if (u.startsWith('d') || u.startsWith('j')) return Duration(days: n);
  if (u.startsWith('w') || u.startsWith('sem')) return Duration(days: 7 * n);
  if (u.startsWith('mo') || u == 'm') return Duration(days: 30 * n);
  if (u.startsWith('y') || u.startsWith('an')) return Duration(days: 365 * n);
  return null;
}

/// The highlights of [m] among search results: naming both teams, under half an hour, published after the
/// match, without game simulations, reactions or score "streams". Broadcasters, leagues and the clubs first.
List<VideoItem> highlightsIn(List<FoundVideo> found, MatchSummary m, DateTime now, {bool officialOnly = false}) {
  bool names(String text, MatchSide s) => titleMentions(text, s.team.name) || titleMentions(text, s.team.short);
  // A club's own channel is named after the club ("Arsenal", "AC Milan", "Sunderland AFC", "Olympique de
  // Marseille TV"), not "Back of the Net - The AFC Bournemouth Fan Channel".
  bool club(String channel, MatchSide s) {
    final c = foldName(channel).replaceAll(RegExp(r'\b(official|tv|channel|oficial|officiel)\b'), ' ').trim();
    final words = c.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
    return names(channel, s) && words <= foldName(s.team.name).split(' ').length + 1 && !c.contains('fan');
  }

  bool allowed(FoundVideo v) {
    if (!v.verified) return false;
    final owner = foldName(v.channel);
    return _broadcasters.any((b) => owner.contains(foldName(b))) || club(v.channel, m.home) || club(v.channel, m.away);
  }

  final kind = RegExp(
    r'highlight|resume|resumen|sintesi|samenvatting|melhores momentos|goals|buts|all goals',
    caseSensitive: false,
  );
  final noise = RegExp(
    r'reaction|press conference|conference|interview|preview|predict|vlog|fancam|fan cam|fifa \d|efootball|pes \d',
    caseSensitive: false,
  );
  final fake = RegExp(
    r'live score|score en direct|en vivo|watchalong|simulation|gameplay|ps5|fc 2\d|fifa 2\d',
    caseSensitive: false,
  );
  final since = now.difference(m.date) + const Duration(hours: 2);
  final picked = [
    for (final v in found)
      if ((!officialOnly || allowed(v)) &&
          kind.hasMatch(foldName(v.title)) &&
          !noise.hasMatch(foldName(v.title)) &&
          !fake.hasMatch(foldName(v.title)) &&
          names(v.title, m.home) &&
          names(v.title, m.away) &&
          (v.seconds == null || (v.seconds! >= 45 && v.seconds! <= 30 * 60)) &&
          (v.ago == null || v.ago! <= since))
        v,
  ];
  // Official sources first, then the most viewed order YouTube gave.
  final ranked = [...picked.where(allowed), ...picked.where((v) => !allowed(v))];
  return [
    for (final v in ranked)
      VideoItem(
        id: v.id,
        title: v.title,
        channel: v.channel,
        channelId: v.channelId,
        published: now.subtract(v.ago ?? Duration.zero),
      ),
  ];
}
