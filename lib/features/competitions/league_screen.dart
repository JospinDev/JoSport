import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/router.dart';
import '../../app/theme.dart';
import '../../data/leagues.dart';
import '../../data/models.dart';
import '../../state/providers.dart';
import '../../widgets/common.dart';
import '../../widgets/match_tile.dart';
import 'competitions_screen.dart';
import '../../core/i18n.dart';

class LeagueScreen extends StatelessWidget {
  const LeagueScreen({super.key, required this.slug});
  final String slug;

  @override
  Widget build(BuildContext context) {
    final league = leagueBySlug(slug);
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          titleSpacing: 0,
          title: Row(
            children: [
              LeagueBadge(league: league, size: 32),
              const SizedBox(width: 12),
              Expanded(child: Text(league?.name ?? slug, overflow: TextOverflow.ellipsis)),
            ],
          ),
          bottom: TabBar(
            indicatorPadding: const EdgeInsets.symmetric(vertical: 7),
            tabs: [
              Tab(text: tr('Classement')),
              Tab(text: tr('Matchs')),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            StandingsTab(slug: slug),
            LeagueMatchesTab(slug: slug),
          ],
        ),
      ),
    );
  }
}

class StandingsTab extends ConsumerWidget {
  const StandingsTab({super.key, required this.slug});
  final String slug;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(standingsProvider(slug));
    return RefreshIndicator(
      color: AppColors.accent,
      onRefresh: () => ref.refresh(standingsProvider(slug).future),
      child: AsyncView(
        value: async,
        onRetry: () => ref.invalidate(standingsProvider(slug)),
        data: (groups) {
          if (groups.isEmpty) {
            return ListView(
              children: [
                SizedBox(height: 100),
                MessageView(
                  icon: Icons.table_rows_outlined,
                  title: tr('Pas de classement'),
                  message: tr(
                    'Cette compétition se joue à élimination directe ou le classement n’est pas encore publié.',
                  ),
                ),
              ],
            );
          }
          final notes = <String, String>{};
          for (final g in groups) {
            for (final r in g.rows) {
              if (r.noteColor != null && r.noteText != null) {
                notes.putIfAbsent(standingNoteFr(r.noteText!), () => r.noteColor!);
              }
            }
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 32),
            children: [
              for (final g in groups) ...[
                if (g.name != null && groups.length > 1)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(6, 14, 6, 8),
                    child: Text(roundFr(g.name!), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                  ),
                _StandingTable(group: g, slug: slug),
                const SizedBox(height: 8),
              ],
              if (notes.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 10, 8, 0),
                  child: Wrap(
                    spacing: 16,
                    runSpacing: 8,
                    children: [
                      for (final e in notes.entries)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 10,
                              height: 10,
                              decoration: BoxDecoration(
                                color: hexColor(e.value),
                                borderRadius: BorderRadius.circular(3),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(e.key, style: const TextStyle(color: AppColors.textDim, fontSize: 12)),
                          ],
                        ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _StandingTable extends StatelessWidget {
  const _StandingTable({required this.group, required this.slug});
  final StandingGroup group;
  final String slug;

  static const _num = 26.0;

  @override
  Widget build(BuildContext context) {
    const head = TextStyle(color: AppColors.textFaint, fontWeight: FontWeight.w800, fontSize: 11.5);
    Widget cell(String t, {TextStyle? style, double w = _num}) => SizedBox(
      width: w,
      child: Text(
        t,
        textAlign: TextAlign.center,
        style: style ?? const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
    );
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Container(
            color: AppColors.surface2,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            child: Row(
              children: [
                cell('#', style: head),
                const SizedBox(width: 8),
                Expanded(child: Text(tr('Équipe'), style: head)),
                cell('J', style: head),
                cell('G', style: head),
                cell('N', style: head),
                cell('P', style: head),
                cell('DB', style: head, w: 34),
                cell(tr('Pts'), style: head, w: 34),
              ],
            ),
          ),
          for (final r in group.rows)
            InkWell(
              onTap: () => context.openTeam(r.team.id, slug),
              child: Container(
                decoration: BoxDecoration(
                  border: Border(
                    left: BorderSide(color: hexColor(r.noteColor) ?? Colors.transparent, width: 3),
                    top: const BorderSide(color: AppColors.border, width: 0.6),
                  ),
                ),
                padding: const EdgeInsets.fromLTRB(7, 9, 10, 9),
                child: Row(
                  children: [
                    cell('${r.rank}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                    const SizedBox(width: 8),
                    TeamLogo(r.team.logo, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        r.team.shortName ?? r.team.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                      ),
                    ),
                    cell('${r.played}'),
                    cell('${r.won}'),
                    cell('${r.drawn}'),
                    cell('${r.lost}'),
                    cell(r.goalDiff, w: 34),
                    cell('${r.points}', w: 34, style: scoreStyle(14, color: AppColors.accent)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class LeagueMatchesTab extends ConsumerStatefulWidget {
  const LeagueMatchesTab({super.key, required this.slug});
  final String slug;
  @override
  ConsumerState<LeagueMatchesTab> createState() => _LeagueMatchesTabState();
}

class _LeagueMatchesTabState extends ConsumerState<LeagueMatchesTab> with AutomaticKeepAliveClientMixin {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final key = (widget.slug, _month);
    final async = ref.watch(leagueMonthProvider(key));
    final monthLabel = DateFormat(tr('MMMM y'), Lang.date).format(_month);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
          child: Row(
            children: [
              IconButton(
                onPressed: () => setState(() => _month = DateTime(_month.year, _month.month - 1)),
                icon: const Icon(Icons.chevron_left_rounded),
              ),
              Expanded(
                child: Text(
                  monthLabel[0].toUpperCase() + monthLabel.substring(1),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                ),
              ),
              IconButton(
                onPressed: () => setState(() => _month = DateTime(_month.year, _month.month + 1)),
                icon: const Icon(Icons.chevron_right_rounded),
              ),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            color: AppColors.accent,
            onRefresh: () => ref.refresh(leagueMonthProvider(key).future),
            child: AsyncView(
              value: async,
              onRetry: () => ref.invalidate(leagueMonthProvider(key)),
              data: (matches) {
                if (matches.isEmpty) {
                  return ListView(
                    children: [
                      SizedBox(height: 80),
                      MessageView(icon: Icons.event_busy_rounded, title: tr('Aucun match ce mois-ci')),
                    ],
                  );
                }
                final byDay = <DateTime, List<MatchSummary>>{};
                for (final x in matches) {
                  byDay.putIfAbsent(dayOnly(x.date), () => []).add(x);
                }
                final days = byDay.keys.toList()..sort();
                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                  children: [
                    for (final d in days) ...[
                      SectionTitle(
                        DateFormat(tr('EEEE d MMMM'), Lang.date).format(d),
                        padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
                      ),
                      Card(
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          children: [
                            for (var k = 0; k < byDay[d]!.length; k++) ...[
                              if (k > 0) const Divider(indent: 14, endIndent: 14),
                              MatchTile(byDay[d]![k]),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}
