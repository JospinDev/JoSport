import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app/intro.dart';
import '../../app/theme.dart';
import '../../data/leagues.dart';
import '../../data/models.dart';
import '../../state/favorites.dart';
import '../../state/providers.dart';
import '../../widgets/common.dart';
import '../../widgets/match_tile.dart';
import '../live/live_screen.dart';
import '../../core/i18n.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});
  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  static const _range = 10; // days before/after today in the strip
  DateTime _day = dayOnly(DateTime.now());
  bool _liveOnly = false;
  Timer? _timer;
  final _strip = ScrollController(initialScrollOffset: (_range - 2) * 62.0);

  @override
  void initState() {
    super.initState();
    // Live scores refresh every 30 s while the selected day is today.
    _timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (_day == dayOnly(DateTime.now())) ref.invalidate(matchesOfDayProvider(_day));
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _strip.dispose();
    super.dispose();
  }

  bool get _isToday => _day == dayOnly(DateTime.now());

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null) setState(() => _day = dayOnly(picked));
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(matchesOfDayProvider(_day));
    final favorites = ref.watch(favoritesProvider);
    final liveCount = async.hasValue ? async.requireValue.where((x) => x.isLive).length : 0;

    return Scaffold(
      body: RefreshIndicator(
        color: AppColors.accent,
        backgroundColor: AppColors.surface2,
        onRefresh: () => ref.refresh(matchesOfDayProvider(_day).future),
        child: CustomScrollView(
          slivers: [
            SliverAppBar(
              pinned: true,
              floating: true,
              titleSpacing: 20,
              title: const BrandTitle(),
              actions: [
                IconButton(onPressed: _pickDate, icon: const Icon(Icons.calendar_month_rounded)),
                IconButton(onPressed: () => context.push('/search'), icon: const Icon(Icons.search_rounded)),
                IconButton(
                  tooltip: tr('Paramètres'),
                  onPressed: () => context.push('/settings'),
                  icon: const Icon(Icons.settings_outlined),
                ),
                const SizedBox(width: 6),
              ],
              bottom: PreferredSize(
                preferredSize: const Size.fromHeight(124),
                child: Column(
                  children: [
                    _DateStrip(
                      controller: _strip,
                      selected: _day,
                      range: _range,
                      onSelect: (d) => setState(() => _day = d),
                    ),
                    SizedBox(
                      height: 52,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                        children: [
                          Pill(
                            label: tr('Tous les matchs'),
                            selected: !_liveOnly,
                            onTap: () => setState(() => _liveOnly = false),
                          ),
                          const SizedBox(width: 8),
                          Pill(
                            label: liveCount > 0 ? tr('En direct · {0}', [liveCount]) : tr('En direct'),
                            selected: _liveOnly,
                            color: AppColors.live,
                            icon: liveCount > 0 ? const LiveDot(size: 6) : null,
                            onTap: () => setState(() => _liveOnly = true),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            ...async.when(
              skipLoadingOnRefresh: true,
              skipLoadingOnReload: true,
              loading: () => [const SliverFillRemaining(child: ShimmerList(count: 7, itemHeight: 120))],
              error: (e, _) => [
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: MessageView(
                    icon: Icons.wifi_off_rounded,
                    title: tr('Impossible de charger les matchs'),
                    message: e.toString(),
                    action: tr('Réessayer'),
                    onAction: () => ref.invalidate(matchesOfDayProvider(_day)),
                  ),
                ),
              ],
              data: (all) => _buildContent(all, favorites),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 24)),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildContent(List<MatchSummary> all, List<FavoriteTeam> favorites) {
    final matches = _liveOnly ? all.where((x) => x.isLive).toList() : all;
    if (matches.isEmpty) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: MessageView(
            icon: _liveOnly ? Icons.live_tv_rounded : Icons.event_busy_rounded,
            title: _liveOnly ? tr('Aucun match en direct') : tr('Aucun match ce jour'),
            message: _liveOnly
                ? tr('Reviens plus tard ou regarde le programme du jour.')
                : tr('Choisis une autre date.'),
            action: _liveOnly ? tr('Voir tous les matchs') : null,
            onAction: () => setState(() => _liveOnly = false),
          ),
        ),
      ];
    }

    final favIds = favorites.map((f) => f.id).toSet();
    final favMatches = matches
        .where((x) => favIds.contains(x.home.team.id) || favIds.contains(x.away.team.id))
        .toList();

    // Featured: top competitions, live first, then upcoming, then finished.
    int stateOrder(MatchSummary x) => x.isLive ? 0 : (x.state == MatchState.pre ? 1 : 2);
    final liveNow = matches.where((x) => x.isLive).toList()
      ..sort((a, b) => leagueRank(a.leagueId).compareTo(leagueRank(b.leagueId)));
    final featured = matches.where((x) => leagueRank(x.leagueId) < 8 && !x.isCancelled && !x.isLive).toList()
      ..sort((a, b) {
        final s = stateOrder(a).compareTo(stateOrder(b));
        if (s != 0) return s;
        final r = leagueRank(a.leagueId).compareTo(leagueRank(b.leagueId));
        return r != 0 ? r : a.date.compareTo(b.date);
      });

    final groups = <String, List<MatchSummary>>{};
    for (final x in matches) {
      groups.putIfAbsent(x.leagueKey, () => []).add(x);
    }
    final keys = groups.keys.toList()
      ..sort((a, b) {
        final ma = groups[a]!.first, mb = groups[b]!.first;
        final r = leagueRank(ma.leagueId).compareTo(leagueRank(mb.leagueId));
        if (r != 0) return r;
        final la = ma.isLive ? 0 : 1, lb = mb.isLive ? 0 : 1;
        if (la != lb) return la.compareTo(lb);
        return (ma.leagueName ?? '').compareTo(mb.leagueName ?? '');
      });

    return [
      if (liveNow.isNotEmpty && _isToday) ...[
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 10),
            child: Row(
              children: [
                const LiveDot(),
                const SizedBox(width: 8),
                Text(
                  tr('EN DIRECT MAINTENANT · {0}', [liveNow.length]),
                  style: const TextStyle(
                    color: AppColors.live,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.8,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: SizedBox(
            height: 196,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              scrollDirection: Axis.horizontal,
              itemCount: liveNow.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (_, k) => LiveMatchCard(
                match: liveNow[k],
                width: liveNow.length == 1 ? MediaQuery.sizeOf(context).width - 32 : 310,
              ),
            ),
          ),
        ),
      ],
      if (featured.isNotEmpty && !_liveOnly) ...[
        SliverToBoxAdapter(child: SectionTitle(_isToday ? tr('À la une aujourd\'hui') : tr('À la une'))),
        SliverToBoxAdapter(
          child: SizedBox(
            height: 168,
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              scrollDirection: Axis.horizontal,
              itemCount: featured.length.clamp(0, 10),
              itemBuilder: (_, k) => FeaturedMatchCard(featured[k]),
            ),
          ),
        ),
      ],
      if (favMatches.isNotEmpty) ...[
        SliverToBoxAdapter(child: SectionTitle(tr('Mes équipes'))),
        SliverToBoxAdapter(
          child: LeagueMatchesCard(
            title: tr('Favoris'),
            subtitle: '${favMatches.length} match(s)',
            matches: favMatches,
          ),
        ),
      ],
      SliverToBoxAdapter(child: SectionTitle(tr('{0} matchs · {1} compétitions', [matches.length, groups.length]))),
      SliverList.builder(
        itemCount: keys.length,
        itemBuilder: (_, k) {
          final list = groups[keys[k]]!;
          final first = list.first;
          final league = leagueByEspnId(first.leagueId) ?? leagueBySlug(first.leagueSlug);
          return LeagueMatchesCard(
            title: league?.name ?? first.leagueName ?? tr('Autres compétitions'),
            subtitle: first.round ?? (league == null ? null : tr(league.region)),
            logo: league?.logo,
            slug: league?.slug,
            matches: list,
          );
        },
      ),
    ];
  }
}

class BrandTitle extends StatelessWidget {
  const BrandTitle({super.key});
  @override
  Widget build(BuildContext context) {
    // The logo opens "À propos" (version, updates).
    return GestureDetector(
      onTap: () => context.push('/about'),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const LogoMark(size: 30),
          const SizedBox(width: 6),
          Text(tr('Jo'), style: TextStyle(fontWeight: FontWeight.w900, fontSize: 22)),
          ShaderMask(
            shaderCallback: (r) => AppColors.brandGradient.createShader(r),
            child: Text(
              tr('Sport'),
              style: TextStyle(fontWeight: FontWeight.w900, fontSize: 22, color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }
}

class _DateStrip extends StatelessWidget {
  const _DateStrip({required this.controller, required this.selected, required this.range, required this.onSelect});
  final ScrollController controller;
  final DateTime selected;
  final int range;
  final ValueChanged<DateTime> onSelect;

  static DateFormat get _wd => DateFormat(tr('EEE'), Lang.date);
  static DateFormat get _month => DateFormat(tr('MMM'), Lang.date);

  @override
  Widget build(BuildContext context) {
    final today = dayOnly(DateTime.now());
    return SizedBox(
      height: 72,
      child: ListView.builder(
        controller: controller,
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        itemCount: range * 2 + 1,
        itemBuilder: (_, k) {
          final d = DateTime(today.year, today.month, today.day + k - range);
          final sel = d == selected;
          final isToday = d == today;
          final label = isToday
              ? tr('AUJ.')
              : (k - range == -1
                    ? tr('HIER')
                    : (k - range == 1 ? tr('DEM.') : _wd.format(d).toUpperCase().replaceAll('.', '')));
          return GestureDetector(
            onTap: () => onSelect(d),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOut,
              width: 54,
              margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
              decoration: BoxDecoration(
                gradient: sel ? AppColors.brandGradient : null,
                color: sel ? null : AppColors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: sel
                      ? Colors.transparent
                      : (isToday ? AppColors.accent.withValues(alpha: 0.5) : AppColors.border),
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.4,
                      color: sel ? AppColors.bg : (isToday ? AppColors.accent : AppColors.textDim),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text('${d.day}', style: scoreStyle(18, color: sel ? AppColors.bg : AppColors.text)),
                  if (d.day == 1 || sel)
                    Text(
                      _month.format(d).replaceAll('.', ''),
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        color: sel ? AppColors.bg.withValues(alpha: 0.8) : AppColors.textFaint,
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
