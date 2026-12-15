import '../core/i18n.dart';

class League {
  const League({
    required this.slug,
    required this.espnId,
    required String name,
    required this.region,
    this.logoId,
    this.youtubeChannelId,
  }) : _name = name;

  /// ESPN slug used in URLs, e.g. `eng.1`.
  final String slug;

  /// ESPN league id found in event uids (`s:600~l:700`).
  final String espnId;
  final String _name;

  /// In the app's language.
  String get name => tr(_name);

  /// French region name (grouping key): show it with tr().
  final String region;
  final String? logoId;
  final String? youtubeChannelId;

  String? get logo => logoId == null ? null : 'https://a.espncdn.com/i/leaguelogos/soccer/500/$logoId.png';
}

class YoutubeChannel {
  const YoutubeChannel(this.id, this.name, {this.embeddable = true});
  final String id;
  final String name;

  /// False when the channel forbids its videos in other apps' players (checked with oEmbed: 401).
  final bool embeddable;
}

/// Official YouTube channels (public RSS feeds, no key needed).
const officialChannels = [
  YoutubeChannel('UCG5qGWdu8nIRZqJ_GgDwQ-w', 'Premier League'),
  YoutubeChannel('UCTv-XvfzLX3i4IGWAm4sbmA', 'LaLiga'),
  YoutubeChannel('UCQsH5XtIc9hONE1BQjucM0g', 'Ligue 1'),
  YoutubeChannel('UCBJeMCIeLQos7wacox4hmLQ', 'Serie A'),
  YoutubeChannel(_bundesliga, 'Bundesliga', embeddable: false),
  YoutubeChannel('UCyGa1YEx9ST66rYrJTGIKOw', 'UEFA'),
  YoutubeChannel(_caf, 'CAF TV'),
  YoutubeChannel(_fifa, 'FIFA'),
  YoutubeChannel('UCXTRFt1vLvZpahQtiKJjLaQ', 'AFC'),
  YoutubeChannel(_isl, 'ISL'),
  YoutubeChannel(_jleague, 'J.League'),
  YoutubeChannel(_aleagues, 'A-Leagues'),
  YoutubeChannel('UCzU8-lZlRfkV3nj0RzAZdrQ', 'CONMEBOL'),
];

const _uefa = 'UCyGa1YEx9ST66rYrJTGIKOw';

/// Also streams whole Bundesliga 2 (and some Bundesliga) matches live for free, announced in advance.
const _bundesliga = 'UC6UL29enLNe4mqwTfAyeNuw';
const _caf = 'UCr5K057x3mHroPHsNk9OiwA';
const _fifa = 'UCpcTrCXblq78GZrTUTLWeBw';

// These channels stream their league's matches live, free and worldwide (checked in December 2026:
// playable in 196 to 249 countries, also inside other apps).
/// MG Indian Super League: all 163 matches of 2026-27, in English, Hindi and vertical versions.
const _isl = 'UCJk-aQ7NZtqYtpcqKDt_vZg';

/// J.League International: J1 matches ("Home v Away - Live Match | J.League").
const _jleague = 'UCmQp6ZaAejJKKkXc_Y_lh1A';

/// A-Leagues: A-League Men and Ninja A-League (women) matches.
const _aleagues = 'UCzRogd_oK3bzKvAW-4aLuPQ';

YoutubeChannel? channelById(String? id) => officialChannels.where((c) => c.id == id).firstOrNull;

/// Ordered by importance: this order is used on the home screen.
const leagues = <League>[
  League(
    slug: 'uefa.champions',
    espnId: '775',
    logoId: '2',
    name: 'Ligue des champions',
    region: 'Europe',
    youtubeChannelId: _uefa,
  ),
  League(
    slug: 'eng.1',
    espnId: '700',
    logoId: '23',
    name: 'Premier League',
    region: 'Europe',
    youtubeChannelId: 'UCG5qGWdu8nIRZqJ_GgDwQ-w',
  ),
  League(
    slug: 'esp.1',
    espnId: '740',
    logoId: '15',
    name: 'LaLiga',
    region: 'Europe',
    youtubeChannelId: 'UCTv-XvfzLX3i4IGWAm4sbmA',
  ),
  League(
    slug: 'fra.1',
    espnId: '710',
    logoId: '9',
    name: 'Ligue 1',
    region: 'Europe',
    youtubeChannelId: 'UCQsH5XtIc9hONE1BQjucM0g',
  ),
  League(
    slug: 'ita.1',
    espnId: '730',
    logoId: '12',
    name: 'Serie A',
    region: 'Europe',
    youtubeChannelId: 'UCBJeMCIeLQos7wacox4hmLQ',
  ),
  League(
    slug: 'ger.1',
    espnId: '720',
    logoId: '10',
    name: 'Bundesliga',
    region: 'Europe',
    youtubeChannelId: _bundesliga,
  ),
  League(
    slug: 'uefa.europa',
    espnId: '776',
    logoId: '2310',
    name: 'Ligue Europa',
    region: 'Europe',
    youtubeChannelId: _uefa,
  ),
  League(
    slug: 'uefa.europa.conf',
    espnId: '20296',
    logoId: '20296',
    name: 'Ligue Conférence',
    region: 'Europe',
    youtubeChannelId: _uefa,
  ),
  League(
    slug: 'caf.nations',
    espnId: '3908',
    logoId: '76',
    name: "Coupe d'Afrique des Nations",
    region: 'Afrique',
    youtubeChannelId: _caf,
  ),
  League(
    slug: 'caf.champions',
    espnId: '2391',
    logoId: '2391',
    name: 'Ligue des champions CAF',
    region: 'Afrique',
    youtubeChannelId: _caf,
  ),
  League(
    slug: 'caf.confed',
    espnId: '18000',
    name: 'Coupe de la Confédération CAF',
    region: 'Afrique',
    youtubeChannelId: _caf,
  ),
  League(
    slug: 'fifa.worldq.caf',
    espnId: '790',
    logoId: '63',
    name: 'Qualifs Mondial · Afrique',
    region: 'Afrique',
    youtubeChannelId: _caf,
  ),
  League(slug: 'rsa.1', espnId: '3937', name: 'Premiership (Afrique du Sud)', region: 'Afrique'),
  League(
    slug: 'fifa.world',
    espnId: '606',
    logoId: '4',
    name: 'Coupe du monde',
    region: 'Monde',
    youtubeChannelId: _fifa,
  ),
  League(slug: 'por.1', espnId: '715', logoId: '14', name: 'Liga Portugal', region: 'Europe'),
  League(slug: 'ned.1', espnId: '725', logoId: '11', name: 'Eredivisie', region: 'Europe'),
  League(slug: 'bel.1', espnId: '3901', logoId: '6', name: 'Pro League (Belgique)', region: 'Europe'),
  League(slug: 'tur.1', espnId: '3946', logoId: '18', name: 'Süper Lig', region: 'Europe'),
  League(slug: 'eng.2', espnId: '3914', logoId: '24', name: 'Championship', region: 'Europe'),
  League(
    slug: 'ger.2',
    espnId: '3927',
    logoId: '97',
    name: '2. Bundesliga',
    region: 'Europe',
    youtubeChannelId: _bundesliga,
  ),
  League(slug: 'ksa.1', espnId: '21231', logoId: '2488', name: 'Saudi Pro League', region: 'Asie'),
  League(
    slug: 'ind.1',
    espnId: '8316',
    logoId: '2334',
    name: 'Indian Super League',
    region: 'Asie',
    youtubeChannelId: _isl,
  ),
  League(slug: 'jpn.1', espnId: '750', logoId: '2199', name: 'J1 League', region: 'Asie', youtubeChannelId: _jleague),
  League(slug: 'aus.1', espnId: '3906', logoId: '1308', name: 'A-League', region: 'Asie', youtubeChannelId: _aleagues),
  League(
    slug: 'aus.w.1',
    espnId: '18992',
    logoId: '2402',
    name: 'A-League féminine',
    region: 'Asie',
    youtubeChannelId: _aleagues,
  ),
  League(slug: 'usa.1', espnId: '770', logoId: '19', name: 'MLS', region: 'Amériques'),
  League(slug: 'bra.1', espnId: '630', logoId: '85', name: 'Brasileirão', region: 'Amériques'),
  League(slug: 'mex.1', espnId: '760', logoId: '22', name: 'Liga MX', region: 'Amériques'),
];

const regionOrder = ['Europe', 'Afrique', 'Monde', 'Amériques', 'Asie'];

final _byId = {for (final l in leagues) l.espnId: l};
final _bySlug = {for (final l in leagues) l.slug: l};

League? leagueByEspnId(String? id) => id == null ? null : _byId[id];
League? leagueBySlug(String? slug) => slug == null ? null : _bySlug[slug];
int leagueRank(String? espnId) {
  final l = leagueByEspnId(espnId);
  return l == null ? 999 : leagues.indexOf(l);
}

/// The biggest competitions, which coupons and picks use first: Europe's top leagues and cups, the
/// World Cup and the Africa Cup of Nations.
const _topSlugs = {
  'uefa.champions', 'eng.1', 'esp.1', 'fra.1', 'ita.1', 'ger.1', 'uefa.europa', 'uefa.europa.conf', //
  'caf.nations', 'fifa.world',
};

/// The big cups by ESPN id (not in [leagues]): FA Cup, Carabao Cup, Copa del Rey, Coppa Italia,
/// Coupe de France, DFB-Pokal, UEFA Super Cup, Club World Cup, Intercontinental Cup, Spanish and Italian
/// super cups, Community Shield.
const _topCups = {'3918', '3920', '3951', '3956', '3952', '3954', '5462', '5501', '22902', '8102', '8103', '5329'};

/// 0: the biggest competitions, 1: the app's other competitions, 2: the rest.
int leagueTier(String? espnId) {
  if (_topCups.contains(espnId)) return 0;
  final l = leagueByEspnId(espnId);
  return l == null ? 2 : (_topSlugs.contains(l.slug) ? 0 : 1);
}
