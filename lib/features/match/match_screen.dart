import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app/router.dart';
import '../../app/theme.dart';
import '../../data/models.dart';
import '../../state/providers.dart';
import '../../widgets/common.dart';
import '../share/share_card.dart';
import '../alerts/follow_button.dart';
import '../predictions/prediction_tab.dart';
import 'lineup_pitch.dart';
import 'match_tabs.dart';
import '../../core/i18n.dart';

class MatchScreen extends ConsumerStatefulWidget {
  const MatchScreen({super.key, required this.id, this.leagueSlug, this.tab});
  final String id;
  final String? leagueSlug;

  /// Tab to open first ("prono").
  final String? tab;

  @override
  ConsumerState<MatchScreen> createState() => _MatchScreenState();
}

class _MatchScreenState extends ConsumerState<MatchScreen> {
  Timer? _timer;

  (String, String?) get _key => (widget.id, widget.leagueSlug);

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 25), (_) {
      final v = ref.read(matchDetailProvider(_key));
      if (v.hasValue && v.requireValue.match.isLive) ref.invalidate(matchDetailProvider(_key));
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(matchDetailProvider(_key));
    // Opened from the home screen widget, the match is the only page: back leads to the home tab.
    final alone = !GoRouter.of(context).canPop();
    return PopScope(
      canPop: !alone,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) context.go('/');
      },
      child: Scaffold(
        body: async.when(
          skipLoadingOnRefresh: true,
          skipLoadingOnReload: true,
          data: (d) => _MatchBody(
            detail: d,
            initialTab: widget.tab,
            onRefresh: () => ref.refresh(matchDetailProvider(_key).future),
          ),
          loading: () => Scaffold(appBar: AppBar(), body: const ShimmerList(count: 5, itemHeight: 90)),
          error: (e, _) => Scaffold(
            appBar: AppBar(),
            body: MessageView(
              icon: Icons.wifi_off_rounded,
              title: tr('Match indisponible'),
              message: e.toString(),
              action: tr('Réessayer'),
              onAction: () => ref.invalidate(matchDetailProvider(_key)),
            ),
          ),
        ),
      ),
    );
  }
}

class _MatchBody extends StatelessWidget {
  const _MatchBody({required this.detail, required this.onRefresh, this.initialTab});
  final MatchDetail detail;
  final Future<void> Function() onRefresh;
  final String? initialTab;

  @override
  Widget build(BuildContext context) {
    final hasLineups = detail.lineups.any((l) => l.starters.isNotEmpty);
    final tabs = <(String, Widget)>[
      (tr('Résumé'), SummaryTab(detail: detail)),
      if (detail.match.state == MatchState.pre) (tr('Prono'), PredictionTab(detail: detail)),
      if (detail.stats.isNotEmpty) (tr('Stats'), StatsTab(detail: detail)),
      if (hasLineups) (tr('Compos'), LineupsTab(detail: detail)),
      if (detail.h2h.isNotEmpty || detail.form.isNotEmpty) (tr('Face-à-face'), H2HTab(detail: detail)),
      if (detail.commentary.isNotEmpty) (tr('Direct'), CommentaryTab(detail: detail)),
    ];
    final top = MediaQuery.paddingOf(context).top;
    const expanded = 320.0;
    final collapsed = kToolbarHeight + top + 48;

    final initial = tabs.indexWhere((t) => t.$1.toLowerCase() == initialTab);
    return DefaultTabController(
      length: tabs.length,
      initialIndex: initial < 0 ? 0 : initial,
      child: NestedScrollView(
        headerSliverBuilder: (context, _) => [
          SliverOverlapAbsorber(
            handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context),
            sliver: SliverAppBar(
              pinned: true,
              expandedHeight: expanded,
              backgroundColor: AppColors.bg,
              leading: GoRouter.of(context).canPop()
                  ? null
                  : IconButton(icon: const Icon(Icons.arrow_back_rounded), onPressed: () => context.go('/')),
              actions: [
                if (detail.match.state != MatchState.post && !detail.match.isCancelled)
                  FollowMatchButton(match: detail.match),
                IconButton(
                  tooltip: tr('Partager'),
                  icon: const Icon(Icons.share_rounded),
                  onPressed: () => showShareSheet(
                    context,
                    card: MatchShareCard(match: detail.match),
                    text: matchShareText(detail.match),
                    fileName: 'josport-${detail.match.id}',
                  ),
                ),
                const SizedBox(width: 4),
              ],
              flexibleSpace: LayoutBuilder(
                builder: (context, c) {
                  final t = ((c.maxHeight - collapsed) / (expanded + top - collapsed)).clamp(0.0, 1.0);
                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      Positioned(
                        left: 0,
                        right: 0,
                        top: c.maxHeight - (expanded + top),
                        height: expanded + top,
                        child: Opacity(
                          opacity: t,
                          child: MatchHeader(match: detail.match, topPadding: top),
                        ),
                      ),
                      Positioned(
                        top: top,
                        left: 56,
                        right: 56,
                        height: kToolbarHeight,
                        child: IgnorePointer(
                          ignoring: t > 0.3,
                          child: Opacity(
                            opacity: (1 - t * 2.2).clamp(0.0, 1.0),
                            child: _CompactScore(match: detail.match),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
              bottom: TabBar(
                indicatorPadding: const EdgeInsets.symmetric(vertical: 7),
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                tabs: [for (final t in tabs) Tab(text: t.$1)],
              ),
            ),
          ),
        ],
        body: RefreshIndicator(
          color: AppColors.accent,
          backgroundColor: AppColors.surface2,
          notificationPredicate: (n) => n.depth == 1 || n.depth == 0,
          onRefresh: onRefresh,
          child: TabBarView(children: [for (final t in tabs) t.$2]),
        ),
      ),
    );
  }
}

class _CompactScore extends StatelessWidget {
  const _CompactScore({required this.match});
  final MatchSummary match;
  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Flexible(
          child: Text(
            match.home.team.abbr ?? match.home.team.short,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
        const SizedBox(width: 8),
        TeamLogo(match.home.team.logo, size: 22),
        const SizedBox(width: 10),
        Text(
          match.hasScore ? '${match.home.score} - ${match.away.score}' : DateFormat.Hm().format(match.date),
          style: scoreStyle(18, color: match.isLive ? AppColors.live : AppColors.text),
        ),
        const SizedBox(width: 10),
        TeamLogo(match.away.team.logo, size: 22),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            match.away.team.abbr ?? match.away.team.short,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
      ],
    );
  }
}

class MatchHeader extends StatelessWidget {
  const MatchHeader({super.key, required this.match, required this.topPadding});
  final MatchSummary match;
  final double topPadding;

  @override
  Widget build(BuildContext context) {
    final homeC = teamTint(match.home.team.color, AppColors.blue);
    final awayC = teamTint(match.away.team.color, AppColors.accent);
    final dateLabel = DateFormat(tr("EEEE d MMMM · HH:mm"), Lang.date).format(match.date);
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [homeC.withValues(alpha: 0.38), AppColors.bg, awayC.withValues(alpha: 0.32)],
          stops: const [0, 0.55, 1],
        ),
      ),
      padding: EdgeInsets.fromLTRB(16, topPadding + 8, 16, 56),
      child: Column(
        children: [
          GestureDetector(
            onTap: match.leagueSlug == null ? null : () => context.openLeague(match.leagueSlug!),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 44),
              child: Column(
                children: [
                  Text(
                    match.leagueName ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                  ),
                  if (match.round != null)
                    Text(
                      match.round!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: AppColors.textDim, fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                ],
              ),
            ),
          ),
          const Spacer(),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _HeaderTeam(side: match.home, slug: match.leagueSlug),
              ),
              SizedBox(width: 130, child: _CenterScore(match: match)),
              Expanded(
                child: _HeaderTeam(side: match.away, slug: match.leagueSlug),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _Scorers(match: match),
          const Spacer(),
          Text(
            dateLabel[0].toUpperCase() + dateLabel.substring(1),
            style: const TextStyle(color: AppColors.textDim, fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

class _HeaderTeam extends StatelessWidget {
  const _HeaderTeam({required this.side, this.slug});
  final MatchSide side;
  final String? slug;
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => context.openTeam(side.team.id, slug),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withValues(alpha: 0.06),
              border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
            ),
            child: TeamLogo(side.team.logo, size: 54),
          ),
          const SizedBox(height: 10),
          Text(
            side.team.short,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
          ),
        ],
      ),
    );
  }
}

class _CenterScore extends StatelessWidget {
  const _CenterScore({required this.match});
  final MatchSummary match;

  @override
  Widget build(BuildContext context) {
    if (!match.hasScore) {
      return Padding(
        padding: const EdgeInsets.only(top: 14),
        child: Column(
          children: [
            Text(DateFormat.Hm().format(match.date), style: scoreStyle(32)),
            const SizedBox(height: 8),
            Text(
              match.isCancelled ? match.statusLabel : _countdown(match.date),
              style: const TextStyle(color: AppColors.accent, fontWeight: FontWeight.w800, fontSize: 12),
            ),
          ],
        ),
      );
    }
    final pens = match.statusName.contains('PEN') && match.home.shootout != null;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        children: [
          Text(
            '${match.home.score}  -  ${match.away.score}',
            style: scoreStyle(42, color: match.isLive ? AppColors.text : AppColors.text),
          ),
          if (pens)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                tr('TAB {0} - {1}', [match.home.shootout, match.away.shootout]),
                style: const TextStyle(color: AppColors.textDim, fontWeight: FontWeight.w700, fontSize: 12),
              ),
            ),
          const SizedBox(height: 10),
          if (match.isLive)
            LiveBadge(label: match.statusLabel)
          else
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(color: AppColors.surface3, borderRadius: BorderRadius.circular(20)),
              child: Text(_postLabel(match), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 11.5)),
            ),
        ],
      ),
    );
  }

  static String _postLabel(MatchSummary m) => switch (m.statusLabel) {
    'FIN' => tr('Terminé'),
    'AP' => tr('Après prolongation'),
    'TAB' => tr('Tirs au but'),
    final other => other,
  };

  static String _countdown(DateTime date) {
    final diff = date.difference(DateTime.now());
    if (diff.isNegative) return tr('Bientôt');
    if (diff.inDays > 0) return tr('Dans {0} j {1} h', [diff.inDays, diff.inHours % 24]);
    if (diff.inHours > 0) return tr('Dans {0} h {1} min', [diff.inHours, diff.inMinutes % 60]);
    return tr('Dans {0} min', [diff.inMinutes]);
  }
}

class _Scorers extends StatelessWidget {
  const _Scorers({required this.match});
  final MatchSummary match;
  @override
  Widget build(BuildContext context) {
    if (match.goals.isEmpty) return const SizedBox(height: 0);
    Widget col(String teamId, CrossAxisAlignment align) {
      final goals = match.goals.where((g) => g.teamId == teamId).toList();
      return Column(
        crossAxisAlignment: align,
        children: [
          for (final g in goals.take(3))
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Text(
                '${g.player} ${g.minute}${g.penalty ? ' (p)' : ''}${g.ownGoal ? ' (csc)' : ''}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: AppColors.textDim, fontSize: 11.5, fontWeight: FontWeight.w600),
              ),
            ),
          if (goals.length > 3)
            Text('+${goals.length - 3}', style: const TextStyle(color: AppColors.textFaint, fontSize: 11)),
        ],
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: col(match.home.team.id, CrossAxisAlignment.end)),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 12),
          child: Icon(Icons.sports_soccer, size: 14, color: AppColors.textFaint),
        ),
        Expanded(child: col(match.away.team.id, CrossAxisAlignment.start)),
      ],
    );
  }
}

class LineupsTab extends StatelessWidget {
  const LineupsTab({super.key, required this.detail});
  final MatchDetail detail;
  @override
  Widget build(BuildContext context) => LineupView(detail: detail);
}
