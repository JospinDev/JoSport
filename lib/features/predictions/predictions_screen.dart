import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app/router.dart';
import '../../app/theme.dart';
import '../../data/leagues.dart';
import '../../data/models.dart';
import '../../data/prediction.dart';
import '../../state/providers.dart';
import '../../widgets/common.dart';
import '../coupons/coupons_view.dart';
import '../../core/i18n.dart';

/// "Pronos" tab: pre-match predictions of a day's matches, and the safest picks for low-odds tickets.
class PredictionsScreen extends ConsumerStatefulWidget {
  const PredictionsScreen({super.key});
  @override
  ConsumerState<PredictionsScreen> createState() => _PredictionsScreenState();
}

class _PredictionsScreenState extends ConsumerState<PredictionsScreen> {
  int _offset = 0;
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final day = dayOnly(DateTime.now()).add(Duration(days: _offset));
    final async = ref.watch(predictionsProvider(day));
    final all = async.hasValue ? async.requireValue : const <(MatchSummary, Prediction)>[];
    final main = all.where((x) => leagueRank(x.$1.leagueId) < 999).toList();
    // Only the app's competitions by default; everything when the day has none of them.
    final shown = _all || main.isEmpty ? all : main;

    final items = <Widget>[
      _DayStrip(offset: _offset, onChanged: (o) => setState(() => _offset = o)),
      const SizedBox(height: 12),
      const _Disclaimer(),
      if (all.length > main.length && main.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Row(
            children: [
              Pill(label: tr('Ligues principales'), selected: !_all, onTap: () => setState(() => _all = false)),
              const SizedBox(width: 8),
              Pill(label: tr('Toutes ({0})', [all.length]), selected: _all, onTap: () => setState(() => _all = true)),
            ],
          ),
        ),
    ];
    if (!async.hasValue) {
      items.add(
        async.hasError
            ? MessageView(
                icon: Icons.wifi_off_rounded,
                title: '${async.error}',
                action: tr('Réessayer'),
                onAction: () => ref.invalidate(predictionsProvider(day)),
              )
            : const Padding(
                padding: EdgeInsets.only(top: 16),
                child: ShimmerList(count: 3, itemHeight: 170, shrinkWrap: true),
              ),
      );
    } else if (shown.isEmpty) {
      items.add(
        MessageView(
          icon: Icons.event_busy_rounded,
          title: tr('Aucun match à pronostiquer ce jour-là'),
          message: tr('Les pronos portent sur les matchs pas encore commencés.'),
        ),
      );
    } else {
      items.add(CouponStrip(day: day));
      final safe = safestPicks(shown);
      if (safe.isNotEmpty) {
        items
          ..add(SectionTitle(tr('Les plus sûrs · pour tes paliers'), padding: EdgeInsets.fromLTRB(4, 22, 4, 10)))
          ..add(_SafeCard(picks: safe.take(8).toList()));
      }
      String? league;
      for (final (m, p) in shown) {
        final name = leagueRank(m.leagueId) < 999
            ? (m.leagueName ?? tr('Autres compétitions'))
            : tr('Autres compétitions');
        if (name != league) {
          league = name;
          items.add(SectionTitle(name, padding: const EdgeInsets.fromLTRB(4, 22, 4, 10)));
        }
        items
          ..add(PredictionCard(match: m, prediction: p))
          ..add(const SizedBox(height: 12));
      }
    }

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Icon(Icons.insights_rounded, color: AppColors.accent),
            SizedBox(width: 10),
            Text(tr('Pronos')),
          ],
        ),
        actions: [
          IconButton(
            tooltip: tr('Mes coupons'),
            icon: const Icon(Icons.confirmation_number_outlined),
            onPressed: () => context.push('/coupons'),
          ),
        ],
      ),
      body: RefreshIndicator(
        color: AppColors.accent,
        onRefresh: () async {
          ref.invalidate(matchesOfDayProvider(day));
          await ref.read(predictionsProvider(day).future);
        },
        child: ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
          itemCount: items.length,
          itemBuilder: (_, i) => items[i],
        ),
      ),
    );
  }
}

class _DayStrip extends StatelessWidget {
  const _DayStrip({required this.offset, required this.onChanged});
  final int offset;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final today = dayOnly(DateTime.now());
    String label(int o) => switch (o) {
      0 => tr('Aujourd’hui'),
      1 => tr('Demain'),
      _ => DateFormat(tr('EEE d'), Lang.date).format(today.add(Duration(days: o))),
    };
    return SizedBox(
      height: 40,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: 7,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (_, o) => Pill(label: label(o), selected: o == offset, onTap: () => onChanged(o)),
      ),
    );
  }
}

class _Disclaimer extends StatelessWidget {
  const _Disclaimer();

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.only(top: 1),
          child: Icon(Icons.info_outline_rounded, size: 16, color: AppColors.textFaint),
        ),
        SizedBox(width: 8),
        Expanded(
          child: Text(
            tr(
              'Probabilités calculées avec le classement, les buts marqués et encaissés, la forme et les cotes du marché. Aucun prono n’est garanti : ne mise que ce que tu peux te permettre de perdre.',
            ),
            style: TextStyle(color: AppColors.textDim, fontSize: 12.5, height: 1.35),
          ),
        ),
      ],
    );
  }
}

Color confidenceColor(Confidence c) => switch (c) {
  Confidence.high => AppColors.win,
  Confidence.medium => AppColors.yellow,
  Confidence.low => AppColors.textDim,
};

String confidenceLabel(Confidence c) => switch (c) {
  Confidence.high => tr('Confiance élevée'),
  Confidence.medium => tr('Confiance moyenne'),
  Confidence.low => tr('Confiance faible'),
};

class ConfidenceChip extends StatelessWidget {
  const ConfidenceChip(this.confidence, {super.key});
  final Confidence confidence;

  @override
  Widget build(BuildContext context) {
    final c = confidenceColor(confidence);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: c, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            confidenceLabel(confidence),
            style: TextStyle(color: c, fontSize: 11.5, fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
  }
}

/// Home win, draw, away win as one bar, with the percentages under it.
class ProbabilityBar extends StatelessWidget {
  const ProbabilityBar({super.key, required this.home, required this.draw, required this.away});
  final double home, draw, away;

  @override
  Widget build(BuildContext context) {
    int flex(double p) => (p * 1000).round().clamp(1, 1000);
    Widget seg(Color c) => Container(height: 8, color: c);
    const label = TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800);
    return Column(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: Row(
            children: [
              Expanded(flex: flex(home), child: seg(AppColors.blue)),
              const SizedBox(width: 2),
              Expanded(flex: flex(draw), child: seg(AppColors.surface3)),
              const SizedBox(width: 2),
              Expanded(flex: flex(away), child: seg(AppColors.accent)),
            ],
          ),
        ),
        const SizedBox(height: 7),
        Row(
          children: [
            Text('1 · ${pct(home)}', style: label.copyWith(color: AppColors.blue)),
            const Spacer(),
            Text('N · ${pct(draw)}', style: label.copyWith(color: AppColors.textDim)),
            const Spacer(),
            Text('2 · ${pct(away)}', style: label.copyWith(color: AppColors.accent)),
          ],
        ),
      ],
    );
  }
}

/// One match of the list: teams, likeliest score, 1-N-2 bar, the pick and the safest pick.
class PredictionCard extends StatelessWidget {
  const PredictionCard({super.key, required this.match, required this.prediction});
  final MatchSummary match;
  final Prediction prediction;

  @override
  Widget build(BuildContext context) {
    final p = prediction;
    final score = p.scores.first;
    const name = TextStyle(fontWeight: FontWeight.w700, fontSize: 14);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.openMatch(match, tab: 'prono'),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(Icons.schedule_rounded, size: 14, color: AppColors.textDim),
                  const SizedBox(width: 5),
                  Text(
                    DateFormat('HH:mm').format(match.date),
                    style: const TextStyle(color: AppColors.textDim, fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                  const Spacer(),
                  ConfidenceChip(p.confidence),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        TeamLogo(match.home.team.logo, size: 26),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(match.home.team.short, style: name, maxLines: 1, overflow: TextOverflow.ellipsis),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    margin: const EdgeInsets.symmetric(horizontal: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(color: AppColors.surface2, borderRadius: BorderRadius.circular(8)),
                    child: Text(
                      '${score.$1} - ${score.$2}',
                      style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
                    ),
                  ),
                  Expanded(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Flexible(
                          child: Text(
                            match.away.team.short,
                            style: name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.right,
                          ),
                        ),
                        const SizedBox(width: 8),
                        TeamLogo(match.away.team.logo, size: 26),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              ProbabilityBar(home: p.home, draw: p.draw, away: p.away),
              const SizedBox(height: 12),
              PickLine(title: tr('Prono'), pick: p.main, color: confidenceColor(p.confidence)),
              if (p.safest.code != p.main.code) ...[
                const SizedBox(height: 6),
                PickLine(title: tr('Le plus sûr'), pick: p.safest, color: AppColors.textDim),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// "PRONO  Victoire Arsenal  64 %  (1,63)".
class PickLine extends StatelessWidget {
  const PickLine({super.key, required this.title, required this.pick, required this.color});
  final String title;
  final Pick pick;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 78,
          child: Text(
            title.toUpperCase(),
            style: TextStyle(color: color, fontSize: 10.5, fontWeight: FontWeight.w900, letterSpacing: 0.6),
          ),
        ),
        Expanded(
          child: Text(
            pick.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
          ),
        ),
        Text(
          pct(pick.p),
          style: TextStyle(color: color, fontWeight: FontWeight.w900, fontSize: 13.5),
        ),
        if (pick.odds != null)
          Padding(
            padding: const EdgeInsets.only(left: 8),
            child: Text(
              'cote ${oddsFr(pick.odds!)}',
              style: const TextStyle(color: AppColors.textDim, fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
      ],
    );
  }
}

/// The likeliest picks of the day, and the chance that all of them win together.
class _SafeCard extends StatelessWidget {
  const _SafeCard({required this.picks});
  final List<(MatchSummary, Prediction)> picks;

  @override
  Widget build(BuildContext context) {
    final top3 = picks.take(3).fold(1.0, (acc, x) => acc * x.$2.safest.p);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var k = 0; k < picks.length; k++) ...[
            if (k > 0) const Divider(indent: 14, endIndent: 14),
            InkWell(
              onTap: () => context.openMatch(picks[k].$1, tab: 'prono'),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                child: Row(
                  children: [
                    SizedBox(
                      width: 46,
                      child: Text(
                        DateFormat('HH:mm').format(picks[k].$1.date),
                        style: const TextStyle(color: AppColors.textDim, fontSize: 12.5, fontWeight: FontWeight.w700),
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${picks[k].$1.home.team.short} – ${picks[k].$1.away.team.short}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13, color: AppColors.textDim, fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            picks[k].$2.safest.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                      decoration: BoxDecoration(
                        color: AppColors.win.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        pct(picks[k].$2.safest.p),
                        style: const TextStyle(color: AppColors.win, fontWeight: FontWeight.w900, fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          if (picks.length >= 3)
            Container(
              width: double.infinity,
              color: AppColors.surface2,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Text(
                tr(
                  'Les 3 premiers combinés passent ensemble dans {0} des cas : plus tu ajoutes de matchs, plus le risque monte.',
                  [pct(top3)],
                ),
                style: const TextStyle(color: AppColors.textDim, fontSize: 12, height: 1.35),
              ),
            ),
        ],
      ),
    );
  }
}
