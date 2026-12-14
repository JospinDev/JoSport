import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../../core/notifications.dart';
import '../../data/alerts.dart';
import '../../data/coupons.dart';
import '../../data/prediction.dart';
import '../../state/coupons.dart';
import '../../widgets/common.dart';
import '../share/share_card.dart';
import '../../core/i18n.dart';

Color couponColor(CouponKind k) => switch (k) {
  CouponKind.safe => AppColors.win,
  CouponKind.balanced => AppColors.blue,
  CouponKind.bold => AppColors.yellow,
};

IconData couponIcon(CouponKind k) => switch (k) {
  CouponKind.safe => Icons.shield_rounded,
  CouponKind.balanced => Icons.balance_rounded,
  CouponKind.bold => Icons.local_fire_department_rounded,
};

/// The coupons of a day, side by side (in the Pronos tab). Makes them when the day has none yet.
class CouponStrip extends ConsumerStatefulWidget {
  const CouponStrip({super.key, required this.day});
  final DateTime day;

  @override
  ConsumerState<CouponStrip> createState() => _CouponStripState();
}

class _CouponStripState extends ConsumerState<CouponStrip> {
  @override
  void initState() {
    super.initState();
    _prepare();
  }

  @override
  void didUpdateWidget(CouponStrip old) {
    super.didUpdateWidget(old);
    if (old.day != widget.day) _prepare();
  }

  Future<void> _prepare() async {
    final coupons = ref.read(couponsProvider.notifier);
    try {
      await coupons.ensure(widget.day);
      await coupons.settle(notify: Notifications.ready);
    } on Object {
      // Offline: shown when possible.
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = ref.watch(couponsProvider).where((c) => c.day == widget.day).toList()
      ..sort((a, b) => a.kind.index.compareTo(b.kind.index));
    if (list.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 22, 4, 10),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  tr('Coupons JoSport'),
                  style: TextStyle(color: AppColors.text, fontSize: 17, fontWeight: FontWeight.w800),
                ),
              ),
              GestureDetector(
                onTap: () => context.push('/coupons'),
                child: Text(
                  tr('Historique'),
                  style: TextStyle(color: AppColors.accent, fontSize: 13, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 150,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: list.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (_, i) => SizedBox(width: 200, child: CouponCard(coupon: list[i])),
          ),
        ),
      ],
    );
  }
}

class CouponStatusChip extends StatelessWidget {
  const CouponStatusChip(this.coupon, {super.key});
  final Coupon coupon;

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (coupon.status) {
      CouponStatus.won => (tr('Gagné'), AppColors.win),
      CouponStatus.lost => (tr('Perdu'), AppColors.loss),
      CouponStatus.pending =>
        coupon.settledCount == 0
            ? (tr('En attente'), AppColors.textDim)
            : ('${coupon.settledCount}/${coupon.legs.length} passés', AppColors.yellow),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(20)),
      child: Text(
        label,
        style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w800),
      ),
    );
  }
}

/// A coupon in short: kind, number of bets, chance and odds, result.
class CouponCard extends StatelessWidget {
  const CouponCard({super.key, required this.coupon});
  final Coupon coupon;

  @override
  Widget build(BuildContext context) {
    final c = coupon, color = couponColor(c.kind);
    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: switch (c.status) {
            CouponStatus.won => AppColors.win.withValues(alpha: 0.6),
            CouponStatus.lost => AppColors.loss.withValues(alpha: 0.4),
            CouponStatus.pending => AppColors.border,
          },
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => showCouponSheet(context, c),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(couponIcon(c.kind), color: color, size: 18),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      c.kind.label,
                      style: const TextStyle(color: AppColors.text, fontSize: 15, fontWeight: FontWeight.w800),
                    ),
                  ),
                  CouponStatusChip(c),
                ],
              ),
              const SizedBox(height: 4),
              Text('${c.legs.length} matchs', style: const TextStyle(color: AppColors.textDim, fontSize: 12)),
              const Spacer(),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: _Figure(label: tr('Cote'), value: oddsText(c), color: AppColors.text),
                  ),
                  _Figure(label: tr('Chance'), value: pct(c.chance), color: color, end: true),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure({required this.label, required this.value, required this.color, this.end = false});
  final String label, value;
  final Color color;
  final bool end;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: end ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(color: AppColors.textFaint, fontSize: 11)),
        Text(
          value,
          style: TextStyle(color: color, fontSize: 20, fontWeight: FontWeight.w900),
        ),
      ],
    );
  }
}

Future<void> showCouponSheet(BuildContext context, Coupon c) {
  return showModalBottomSheet(
    context: context,
    backgroundColor: AppColors.surface,
    isScrollControlled: true,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.65,
      maxChildSize: 0.92,
      builder: (_, scroll) => Consumer(
        builder: (_, ref, _) {
          // Live: the coupon updates while the sheet is open.
          final coupon = ref.watch(couponsProvider).where((x) => x.id == c.id).firstOrNull ?? c;
          return _CouponDetail(coupon: coupon, scroll: scroll);
        },
      ),
    ),
  );
}

class _CouponDetail extends StatelessWidget {
  const _CouponDetail({required this.coupon, required this.scroll});
  final Coupon coupon;
  final ScrollController scroll;

  @override
  Widget build(BuildContext context) {
    final c = coupon, color = couponColor(c.kind);
    return ListView(
      controller: scroll,
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
      children: [
        Row(
          children: [
            Icon(couponIcon(c.kind), color: color),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                tr('Coupon {0}', [c.kind.label]),
                style: const TextStyle(color: AppColors.text, fontSize: 20, fontWeight: FontWeight.w900),
              ),
            ),
            CouponStatusChip(c),
            IconButton(
              tooltip: tr('Partager'),
              icon: const Icon(Icons.share_rounded, color: AppColors.textDim),
              onPressed: () => showShareSheet(
                context,
                card: CouponShareCard(coupon: c),
                text: couponShareText(c),
                fileName: 'coupon-${c.id}',
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          '${DateFormat(tr('EEEE d MMMM'), Lang.date).format(c.day)} · ${c.kind.tagline}',
          style: const TextStyle(color: AppColors.textDim, fontSize: 13),
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: AppColors.surface2, borderRadius: BorderRadius.circular(16)),
          child: Row(
            children: [
              Expanded(
                child: _Figure(label: tr('Cote totale'), value: oddsText(c), color: AppColors.text),
              ),
              Expanded(
                child: _Figure(label: tr('Chance'), value: pct(c.chance), color: color),
              ),
              _Figure(
                label: tr('Paris'),
                value: '${c.settledCount}/${c.legs.length}',
                color: AppColors.text,
                end: true,
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        for (final l in c.legs) _LegTile(leg: l),
        const SizedBox(height: 12),
        Text(
          c.estimated
              ? tr(
                  'Cote estimée (≈) quand le marché ne donne pas de cote : la chance du prono, marge déduite. Coupon figé à {0}, résultats mis à jour tout seuls.',
                  [DateFormat('HH:mm', Lang.date).format(c.created)],
                )
              : tr('Coupon figé à {0}, résultats mis à jour tout seuls.', [
                  DateFormat('HH:mm', Lang.date).format(c.created),
                ]),
          style: const TextStyle(color: AppColors.textFaint, fontSize: 12, height: 1.35),
        ),
        const SizedBox(height: 6),
        Text(
          tr('Aucun coupon n’est garanti : ne mise que ce que tu peux te permettre de perdre.'),
          style: TextStyle(color: AppColors.textFaint, fontSize: 12, height: 1.35),
        ),
      ],
    );
  }
}

class _LegTile extends StatelessWidget {
  const _LegTile({required this.leg});
  final CouponLeg leg;

  @override
  Widget build(BuildContext context) {
    final l = leg;
    final (icon, color) = switch (l.result) {
      LegResult.won => (Icons.check_circle_rounded, AppColors.win),
      LegResult.lost => (Icons.cancel_rounded, AppColors.loss),
      LegResult.void_ => (Icons.remove_circle_outline_rounded, AppColors.textDim),
      LegResult.pending => (Icons.schedule_rounded, AppColors.textFaint),
    };
    final when = l.result == LegResult.void_
        ? tr('Annulé · remboursé')
        : l.score != null
        ? tr('Score final {0}', [l.score!.replaceAll('-', ' : ')])
        : DateFormat(tr('EEE d · HH:mm'), Lang.date).format(l.date);
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => context.push(matchRoute(l.matchId, l.leagueSlug)),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${l.home} – ${l.away}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: AppColors.text, fontSize: 14, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${l.label} · $when',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: AppColors.textDim, fontSize: 12.5),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${l.odds == null ? '≈ ' : ''}${oddsFr(l.fairOdds)}',
                  style: const TextStyle(color: AppColors.text, fontSize: 14, fontWeight: FontWeight.w800),
                ),
                Text(pct(l.p), style: const TextStyle(color: AppColors.textFaint, fontSize: 11.5)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

enum _Period {
  week('Semaine'),
  month('Mois'),
  all('Tout');

  const _Period(this._label);
  final String _label;
  String get label => tr(_label);
}

/// The coupons record (this week, this month, ever) and every coupon kept on the phone, newest first.
class CouponsScreen extends ConsumerStatefulWidget {
  const CouponsScreen({super.key});

  @override
  ConsumerState<CouponsScreen> createState() => _CouponsScreenState();
}

class _CouponsScreenState extends ConsumerState<CouponsScreen> {
  _Period _period = _Period.week;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final from = switch (_period) {
      _Period.week => weekStart(now),
      _Period.month => DateTime(now.year, now.month),
      _Period.all => null,
    };
    final list = [
      for (final c in ref.watch(couponsProvider))
        if (from == null || !c.day.isBefore(from)) c,
    ]..sort((a, b) => b.day.compareTo(a.day) != 0 ? b.day.compareTo(a.day) : a.kind.index.compareTo(b.kind.index));
    final stats = CouponStats(list);
    final title = switch (_period) {
      _Period.week => tr('Cette semaine'),
      _Period.month => DateFormat(tr('MMMM yyyy'), Lang.date).format(now),
      _Period.all => tr('Depuis le début'),
    };

    final items = <Widget>[
      Row(
        children: [
          for (final p in _Period.values) ...[
            Pill(label: p.label, selected: p == _period, onTap: () => setState(() => _period = p)),
            const SizedBox(width: 8),
          ],
        ],
      ),
      const SizedBox(height: 14),
      _RecordCard(title: title, stats: stats),
      if (stats.days.length > 1) ...[const SizedBox(height: 12), _DaysChart(stats: stats)],
    ];
    DateTime? day;
    for (final c in list) {
      if (c.day != day) {
        day = c.day;
        items.add(
          SectionTitle(
            DateFormat(tr('EEEE d MMMM'), Lang.date).format(c.day),
            padding: const EdgeInsets.fromLTRB(4, 22, 4, 10),
          ),
        );
      }
      items
        ..add(SizedBox(height: 118, child: CouponCard(coupon: c)))
        ..add(const SizedBox(height: 10));
    }
    if (list.isEmpty) {
      items.add(
        MessageView(
          icon: Icons.confirmation_number_outlined,
          title: tr('Pas encore de coupon'),
          message: tr('JoSport fait 3 coupons chaque jour à partir de ses pronos.'),
        ),
      );
    }
    items.add(
      Padding(
        padding: EdgeInsets.fromLTRB(4, 16, 4, 0),
        child: Text(
          tr(
            'Gain simulé : ce qu’aurait rapporté une mise de 1 000 FBu sur chaque coupon terminé, aux cotes affichées. Aucun argent réel. Ne mise que ce que tu peux te permettre de perdre.',
          ),
          style: TextStyle(color: AppColors.textFaint, fontSize: 12, height: 1.35),
        ),
      ),
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Coupons')),
        actions: [
          if (stats.settled > 0)
            IconButton(
              tooltip: tr('Partager le bilan'),
              icon: const Icon(Icons.share_rounded),
              onPressed: () => showShareSheet(
                context,
                card: RecordShareCard(title: title, stats: stats),
                text: recordShareText(title, stats),
                fileName: 'bilan-josport',
              ),
            ),
        ],
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 32), children: items),
    );
  }
}

/// Won, lost, success rate, simulated gain, streak and the record of each kind.
class _RecordCard extends StatelessWidget {
  const _RecordCard({required this.title, required this.stats});
  final String title;
  final CouponStats stats;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: RecordBody(title: title, stats: stats),
    );
  }
}

/// The record itself, shared by the screen and the shared picture.
class RecordBody extends StatelessWidget {
  const RecordBody({super.key, required this.title, required this.stats});
  final String title;
  final CouponStats stats;

  @override
  Widget build(BuildContext context) {
    final s = stats;
    final gainColor = s.gain > 0
        ? AppColors.win
        : s.gain < 0
        ? AppColors.loss
        : AppColors.text;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          title[0].toUpperCase() + title.substring(1),
          style: const TextStyle(color: AppColors.textDim, fontSize: 13, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        Text(
          s.settled == 0 ? tr('Aucun coupon terminé') : fbu(s.gain),
          style: TextStyle(
            color: s.settled == 0 ? AppColors.textDim : gainColor,
            fontSize: s.settled == 0 ? 18 : 30,
            fontWeight: FontWeight.w900,
          ),
        ),
        if (s.settled > 0)
          Text(
            tr('gain simulé · {0} par coupon', [fbu(couponStake, sign: false)]),
            style: const TextStyle(color: AppColors.textFaint, fontSize: 12),
          ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: _Figure(label: tr('Gagnés'), value: '${s.won}', color: AppColors.win),
            ),
            Expanded(
              child: _Figure(label: tr('Perdus'), value: '${s.lost}', color: AppColors.loss),
            ),
            Expanded(
              child: _Figure(label: tr('Réussite'), value: s.rate == null ? '–' : pct(s.rate!), color: AppColors.text),
            ),
            _Figure(
              label: tr('Série'),
              value: s.streak == 0 ? '–' : '${s.streak.abs()} ${s.streak > 0 ? '✓' : '✗'}',
              color: s.streak > 0
                  ? AppColors.win
                  : s.streak < 0
                  ? AppColors.loss
                  : AppColors.text,
              end: true,
            ),
          ],
        ),
        if (s.pending > 0)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              tr('{0} en cours', [s.pending]),
              style: const TextStyle(color: AppColors.textFaint, fontSize: 12),
            ),
          ),
        const SizedBox(height: 12),
        const Divider(color: AppColors.border, height: 1),
        const SizedBox(height: 8),
        for (final k in CouponKind.values)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(
              children: [
                Icon(couponIcon(k), color: couponColor(k), size: 16),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(k.label, style: const TextStyle(color: AppColors.text, fontSize: 13.5)),
                ),
                Text(switch (s.perKind[k]) {
                  null => tr('aucun terminé'),
                  (final w, final l) => '$w / ${w + l} gagnés',
                }, style: const TextStyle(color: AppColors.textDim, fontSize: 13)),
                const SizedBox(width: 10),
                SizedBox(
                  width: 56,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: switch (s.perKind[k]) {
                        null => 0,
                        (final w, final l) => w / (w + l),
                      },
                      minHeight: 6,
                      color: couponColor(k),
                      backgroundColor: AppColors.surface3,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// One bar per day: won coupons in green over lost ones in red.
class _DaysChart extends StatelessWidget {
  const _DaysChart({required this.stats});
  final CouponStats stats;

  @override
  Widget build(BuildContext context) {
    final days = stats.days.keys.toList()..sort();
    final shown = days.length > 31 ? days.sublist(days.length - 31) : days;
    final most = shown.map((d) => stats.days[d]!.$1 + stats.days[d]!.$2).fold(1, (a, b) => a > b ? a : b);
    const height = 70.0;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr('Jour par jour'),
            style: TextStyle(color: AppColors.textDim, fontSize: 12.5, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: height + 20,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final d in shown)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          if (stats.days[d]!.$1 > 0)
                            Container(
                              height: height * stats.days[d]!.$1 / most,
                              decoration: BoxDecoration(
                                color: AppColors.win,
                                borderRadius: BorderRadius.vertical(
                                  top: const Radius.circular(3),
                                  bottom: Radius.circular(stats.days[d]!.$2 > 0 ? 0 : 3),
                                ),
                              ),
                            ),
                          if (stats.days[d]!.$2 > 0)
                            Container(
                              height: height * stats.days[d]!.$2 / most,
                              decoration: BoxDecoration(
                                color: AppColors.loss.withValues(alpha: 0.8),
                                borderRadius: BorderRadius.vertical(
                                  top: Radius.circular(stats.days[d]!.$1 > 0 ? 0 : 3),
                                  bottom: const Radius.circular(3),
                                ),
                              ),
                            ),
                          const SizedBox(height: 4),
                          Text(
                            '${d.day}',
                            maxLines: 1,
                            style: const TextStyle(color: AppColors.textFaint, fontSize: 9.5),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
