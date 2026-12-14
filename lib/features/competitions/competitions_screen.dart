import 'package:flutter/material.dart';

import '../../app/router.dart';
import '../../app/theme.dart';
import '../../data/leagues.dart';
import '../../widgets/common.dart';
import '../../core/i18n.dart';

class CompetitionsScreen extends StatelessWidget {
  const CompetitionsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final byRegion = <String, List<League>>{};
    for (final lg in leagues) {
      byRegion.putIfAbsent(lg.region, () => []).add(lg);
    }
    return Scaffold(
      appBar: AppBar(title: Text(tr('Compétitions'))),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          for (final region in regionOrder)
            if (byRegion[region] != null) ...[
              SectionTitle(tr(region)),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Card(
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      for (var k = 0; k < byRegion[region]!.length; k++) ...[
                        if (k > 0) const Divider(indent: 66),
                        LeagueRow(league: byRegion[region]![k]),
                      ],
                    ],
                  ),
                ),
              ),
            ],
        ],
      ),
    );
  }
}

class LeagueBadge extends StatelessWidget {
  const LeagueBadge({super.key, required this.league, this.size = 36});
  final League? league;
  final double size;
  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(size * 0.3),
      ),
      child: league?.logo == null
          ? Icon(Icons.emoji_events, color: AppColors.bg, size: size * 0.6)
          : TeamLogo(league!.logo, size: size * 0.72),
    );
  }
}

class LeagueRow extends StatelessWidget {
  const LeagueRow({super.key, required this.league});
  final League league;
  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: () => context.openLeague(league.slug),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
      leading: LeagueBadge(league: league),
      title: Text(league.name, style: const TextStyle(fontWeight: FontWeight.w700)),
      trailing: const Icon(Icons.chevron_right_rounded, color: AppColors.textDim),
    );
  }
}
