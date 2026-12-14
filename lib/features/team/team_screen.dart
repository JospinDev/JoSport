import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/router.dart';
import '../../app/theme.dart';
import '../../data/leagues.dart';
import '../../data/models.dart';
import '../../state/favorites.dart';
import '../../state/providers.dart';
import '../../widgets/common.dart';
import '../../widgets/match_tile.dart';
import '../match/match_tabs.dart';
import '../../core/i18n.dart';

/// "3rd in English Premier League" -> "3e · Premier League" (league name in French when known).
String standingFr(String? s, {String? leagueName}) {
  if (s == null) return '';
  final m = RegExp(r'^(\d+)(st|nd|rd|th) in (.+)$').firstMatch(s);
  if (m == null) return s;
  final n = int.parse(m.group(1)!);
  final league =
      leagueName ??
      m
          .group(3)!
          .replaceFirst(
            RegExp(
              r'^(English|Spanish|Italian|German|French|Turkish|Portuguese|Dutch|Belgian|Saudi|Brazilian|Mexican) ',
            ),
            '',
          );
  return '${n == 1 ? '1er' : '${n}e'} · $league';
}

String recordFr(String? r) {
  final p = (r ?? '').split('-');
  if (p.length != 3) return r ?? '';
  return '${p[0]} V · ${p[1]} N · ${p[2]} D';
}

class TeamScreen extends ConsumerWidget {
  const TeamScreen({super.key, required this.id, this.leagueSlug});
  final String id;
  final String? leagueSlug;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = (id, leagueSlug);
    final info = ref.watch(teamProvider(key));
    final favs = ref.watch(favoritesProvider);
    final isFav = favs.any((f) => f.id == id);
    final team = info.hasValue ? info.requireValue : null;
    final top = MediaQuery.paddingOf(context).top;
    final color = teamTint(team?.team.color, AppColors.blue);

    return Scaffold(
      body: DefaultTabController(
        length: 3,
        child: NestedScrollView(
          headerSliverBuilder: (context, _) => [
            SliverOverlapAbsorber(
              handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context),
              sliver: SliverAppBar(
                pinned: true,
                expandedHeight: 250,
                title: team == null ? null : Text(team.team.name),
                actions: [
                  if (team != null)
                    IconButton(
                      tooltip: isFav ? tr('Retirer des favoris') : tr('Ajouter aux favoris'),
                      onPressed: () {
                        ref
                            .read(favoritesProvider.notifier)
                            .toggle(
                              FavoriteTeam(
                                id: id,
                                name: team.team.name,
                                logo: team.team.logo,
                                leagueSlug: leagueSlug ?? team.leagueSlug,
                              ),
                            );
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            duration: const Duration(seconds: 2),
                            content: Text(
                              isFav
                                  ? tr('{0} retiré des favoris', [team.team.name])
                                  : tr('{0} ajouté aux favoris ⭐', [team.team.name]),
                            ),
                          ),
                        );
                      },
                      icon: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 250),
                        transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
                        child: Icon(
                          isFav ? Icons.star_rounded : Icons.star_outline_rounded,
                          key: ValueKey(isFav),
                          color: isFav ? AppColors.yellow : AppColors.text,
                          size: 28,
                        ),
                      ),
                    ),
                ],
                flexibleSpace: FlexibleSpaceBar(
                  collapseMode: CollapseMode.parallax,
                  background: Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [color.withValues(alpha: 0.45), AppColors.bg],
                      ),
                    ),
                    padding: EdgeInsets.only(top: top + 40, bottom: 56),
                    child: team == null
                        ? const Center(child: CircularProgressIndicator(color: AppColors.accent))
                        : Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Hero(tag: 'team-$id', child: TeamLogo(team.team.logo, size: 76)),
                              const SizedBox(height: 10),
                              Text(team.team.name, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
                              const SizedBox(height: 4),
                              Text(
                                [
                                  standingFr(team.standingSummary, leagueName: leagueBySlug(team.leagueSlug)?.name),
                                  recordFr(team.record),
                                ].where((x) => x.isNotEmpty).join('   ·   '),
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: AppColors.textDim,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 12.5,
                                ),
                              ),
                            ],
                          ),
                  ),
                ),
                bottom: TabBar(
                  indicatorPadding: const EdgeInsets.symmetric(vertical: 7),
                  tabs: [
                    Tab(text: tr('Résultats')),
                    Tab(text: tr('À venir')),
                    Tab(text: tr('Effectif')),
                  ],
                ),
              ),
            ),
          ],
          body: info.hasError && team == null
              ? MessageView(
                  icon: Icons.wifi_off_rounded,
                  title: tr('Équipe indisponible'),
                  message: info.error.toString(),
                  action: tr('Réessayer'),
                  onAction: () => ref.invalidate(teamProvider(key)),
                )
              : TabBarView(
                  children: [
                    _ScheduleTab(name: 'results', teamKey: key, upcoming: false),
                    _ScheduleTab(name: 'fixtures', teamKey: key, upcoming: true),
                    _SquadTab(teamKey: key),
                  ],
                ),
        ),
      ),
    );
  }
}

class _ScheduleTab extends ConsumerWidget {
  const _ScheduleTab({required this.name, required this.teamKey, required this.upcoming});
  final String name;
  final (String, String?) teamKey;
  final bool upcoming;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(upcoming ? teamFixturesProvider(teamKey) : teamResultsProvider(teamKey));
    return async.when(
      skipLoadingOnRefresh: true,
      loading: () => const TabScroll(
        name: 'loading',
        children: [SizedBox(height: 500, child: ShimmerList())],
      ),
      error: (e, _) => TabScroll(
        name: name,
        children: [
          MessageView(icon: Icons.wifi_off_rounded, title: tr('Chargement impossible'), message: e.toString()),
        ],
      ),
      data: (matches) => TabScroll(
        name: name,
        children: [
          if (matches.isEmpty)
            MessageView(icon: Icons.event_busy_rounded, title: tr('Aucun match'))
          else
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (var k = 0; k < matches.length; k++) ...[
                    if (k > 0) const Divider(indent: 14, endIndent: 14),
                    MatchTile(matches[k], showDate: true, showLeague: true),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

const _positionFr = {
  'Goalkeeper': 'Gardiens',
  'Defender': 'Défenseurs',
  'Midfielder': 'Milieux',
  'Forward': 'Attaquants',
};

class _SquadTab extends ConsumerWidget {
  const _SquadTab({required this.teamKey});
  final (String, String?) teamKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(rosterProvider(teamKey));
    return async.when(
      loading: () => const TabScroll(
        name: 'squad-loading',
        children: [SizedBox(height: 500, child: ShimmerList())],
      ),
      error: (e, _) => TabScroll(
        name: 'squad',
        children: [
          MessageView(icon: Icons.wifi_off_rounded, title: tr('Effectif indisponible'), message: e.toString()),
        ],
      ),
      data: (players) {
        final groups = <String, List<SquadPlayer>>{};
        for (final p in players) {
          groups.putIfAbsent(_positionFr[p.position] ?? p.position ?? tr('Autres'), () => []).add(p);
        }
        final order = [..._positionFr.values, ...groups.keys.where((k) => !_positionFr.containsValue(k))];
        return TabScroll(
          name: 'squad',
          children: [
            if (players.isEmpty) MessageView(icon: Icons.groups_outlined, title: tr('Effectif non disponible')),
            for (final g in order)
              if (groups[g] != null) ...[
                SectionTitle('$g · ${groups[g]!.length}', padding: const EdgeInsets.fromLTRB(4, 16, 4, 8)),
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      for (final p in groups[g]!)
                        ListTile(
                          onTap: () => context.openPlayer(p.id),
                          leading: PlayerAvatar(url: p.headshot, name: p.name, size: 40),
                          title: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: Text(
                            [if (p.age != null) '${p.age} ans', ?p.nationality].join(' · '),
                            style: const TextStyle(color: AppColors.textDim, fontSize: 12.5),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (p.flag != null)
                                Padding(
                                  padding: const EdgeInsets.only(right: 10),
                                  child: CachedNetworkImage(
                                    imageUrl: p.flag!,
                                    width: 22,
                                    errorWidget: (_, _, _) => const SizedBox(),
                                  ),
                                ),
                              SizedBox(
                                width: 28,
                                child: Text(
                                  p.jersey ?? '',
                                  textAlign: TextAlign.right,
                                  style: scoreStyle(15, color: AppColors.textDim),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
          ],
        );
      },
    );
  }
}
