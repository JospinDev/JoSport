import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../data/models.dart';
import '../../data/prediction.dart';
import '../../state/providers.dart';
import '../../widgets/common.dart';
import '../match/match_tabs.dart';
import 'predictions_screen.dart';
import '../../core/i18n.dart';

/// "Prono" tab of a match not started yet: every market with its probability, and the analysis behind it.
class PredictionTab extends ConsumerWidget {
  const PredictionTab({super.key, required this.detail});
  final MatchDetail detail;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final m = detail.match;
    final slug = m.leagueSlug;
    final table = slug == null ? null : ref.watch(standingsProvider(slug));
    if (table != null && !table.hasValue && !table.hasError) {
      return const TabScroll(name: 'prono', children: [ShimmerList(count: 3, itemHeight: 120, shrinkWrap: true)]);
    }
    final p = predictMatch(
      m,
      table: table != null && table.hasValue ? table.requireValue : const [],
      form: detail.form,
      h2h: detail.h2h,
    );
    const section = EdgeInsets.fromLTRB(4, 22, 4, 10);

    return TabScroll(
      name: 'prono',
      children: [
        if (p.basis == PredictionBasis.form)
          Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: _Note(
              icon: Icons.warning_amber_rounded,
              color: AppColors.yellow,
              text: tr(
                'Pas de classement ni de cotes pour ce match : ce prono ne repose que sur la forme récente, il est peu fiable.',
              ),
            ),
          ),
        // ---- The pick ----
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Text(
                      tr('NOTRE PRONO'),
                      style: TextStyle(
                        color: AppColors.textDim,
                        fontSize: 11,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.8,
                      ),
                    ),
                    const Spacer(),
                    ConfidenceChip(p.confidence),
                  ],
                ),
                const SizedBox(height: 10),
                Text(p.main.label, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
                const SizedBox(height: 4),
                Text(
                  tr('{0} de chances{1}', [
                    pct(p.main.p),
                    p.main.odds != null ? tr(' · cote {0}', [oddsFr(p.main.odds!)]) : '',
                  ]),
                  style: TextStyle(color: confidenceColor(p.confidence), fontWeight: FontWeight.w800, fontSize: 14),
                ),
                const SizedBox(height: 14),
                const Divider(height: 1),
                const SizedBox(height: 12),
                PickLine(title: tr('Le plus sûr'), pick: p.safest, color: AppColors.win),
                const SizedBox(height: 8),
                Text(
                  tr('Score le plus probable : {0}', [
                    p.scores.map((s) => '${s.$1}-${s.$2} (${pct(s.$3)})').join(' · '),
                  ]),
                  style: const TextStyle(color: AppColors.textDim, fontSize: 12.5, height: 1.35),
                ),
              ],
            ),
          ),
        ),

        // ---- 1 N 2 ----
        SectionTitle(tr('Résultat du match'), padding: section),
        Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Column(
              children: [
                ProbabilityBar(home: p.home, draw: p.draw, away: p.away),
                const SizedBox(height: 10),
                for (final code in ['1', 'X', '2', '1X', 'X2', '12']) _MarketRow(pick: p.pick(code)),
                if (p.marketHome != null && p.marketAway != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6, bottom: 8),
                    child: Text(
                      tr('Stats seules : {0} {1}, {2} {3} · Bookmaker : {4} et {5}.', [
                        m.home.team.short,
                        pct(p.modelHome),
                        m.away.team.short,
                        pct(p.modelAway),
                        pct(p.marketHome!),
                        pct(p.marketAway!),
                      ]),
                      style: const TextStyle(color: AppColors.textFaint, fontSize: 12, height: 1.35),
                    ),
                  ),
              ],
            ),
          ),
        ),

        // ---- Goals ----
        SectionTitle(tr('Buts'), padding: section),
        Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
            child: Column(
              children: [
                for (final code in ['+1.5', '+2.5', '-2.5', '-3.5', 'BTTS', 'NOBTTS']) _MarketRow(pick: p.pick(code)),
                Padding(
                  padding: const EdgeInsets.only(top: 6, bottom: 8),
                  child: Text(
                    tr('Buts attendus : {0} – {1}', [decimal(p.xgHome, 1), decimal(p.xgAway, 1)]),
                    style: const TextStyle(color: AppColors.textFaint, fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
        ),

        // ---- Why ----
        SectionTitle(tr('Analyse'), padding: section),
        Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final line in p.analysis)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(
                          padding: EdgeInsets.only(top: 6),
                          child: Icon(Icons.circle, size: 6, color: AppColors.accent),
                        ),
                        const SizedBox(width: 10),
                        Expanded(child: Text(line, style: const TextStyle(fontSize: 13.5, height: 1.4))),
                      ],
                    ),
                  ),
                if (m.home.form != null || m.away.form != null) ...[
                  const SizedBox(height: 4),
                  _FormRow(team: m.home.team, form: m.home.form),
                  const SizedBox(height: 8),
                  _FormRow(team: m.away.team, form: m.away.form),
                  const SizedBox(height: 12),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        _Note(
          icon: Icons.info_outline_rounded,
          color: AppColors.textFaint,
          text: tr(
            'Probabilités calculées avec le classement, les buts, la forme, les confrontations et les cotes du marché. Aucun prono n’est garanti : ne mise que ce que tu peux te permettre de perdre.',
          ),
        ),
      ],
    );
  }
}

/// A bet type: label, a bar of its probability, the percentage and the bookmaker's odds when known.
class _MarketRow extends StatelessWidget {
  const _MarketRow({required this.pick});
  final Pick pick;

  @override
  Widget build(BuildContext context) {
    final c = pick.p >= 0.7 ? AppColors.win : (pick.p >= 0.5 ? AppColors.accent : AppColors.textDim);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  pick.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                ),
              ),
              if (pick.odds != null)
                Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: Text(
                    'cote ${oddsFr(pick.odds!)}',
                    style: const TextStyle(color: AppColors.textDim, fontSize: 12),
                  ),
                ),
              SizedBox(
                width: 44,
                child: Text(
                  pct(pick.p),
                  textAlign: TextAlign.right,
                  style: TextStyle(color: c, fontWeight: FontWeight.w900, fontSize: 13.5),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: pick.p,
              minHeight: 4,
              backgroundColor: AppColors.surface3,
              valueColor: AlwaysStoppedAnimation(c),
            ),
          ),
        ],
      ),
    );
  }
}

/// Last results (ESPN form, latest first), drawn oldest to latest as V / N / D squares.
class _FormRow extends StatelessWidget {
  const _FormRow({required this.team, required this.form});
  final TeamRef team;
  final String? form;

  @override
  Widget build(BuildContext context) {
    final results = (form ?? '').toUpperCase().replaceAll(RegExp('[^WDL]'), '').split('').reversed.toList();
    return Row(
      children: [
        TeamLogo(team.logo, size: 20),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            team.short,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          ),
        ),
        for (final r in results)
          Container(
            width: 22,
            height: 22,
            margin: const EdgeInsets.only(left: 4),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: switch (r) {
                'W' => AppColors.win,
                'D' => AppColors.draw,
                _ => AppColors.loss,
              },
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(switch (r) {
              'W' => 'V',
              'D' => 'N',
              _ => 'D',
            }, style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w900)),
          ),
      ],
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({required this.icon, required this.color, required this.text});
  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Text(text, style: const TextStyle(color: AppColors.textDim, fontSize: 12.5, height: 1.35)),
        ),
      ],
    );
  }
}
