import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:intl/intl.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/intro.dart';
import '../../app/theme.dart';
import '../../core/updater.dart';
import '../../data/coupons.dart';
import '../../data/models.dart';
import '../../data/prediction.dart';
import '../../widgets/common.dart';
import '../coupons/coupons_view.dart';
import '../../core/i18n.dart';

/// Shows [card] as it will be shared, then sends it as a picture (WhatsApp, Facebook…) with [text].
Future<void> showShareSheet(
  BuildContext context, {
  required Widget card,
  required String text,
  required String fileName,
}) {
  return showModalBottomSheet(
    context: context,
    backgroundColor: AppColors.surface,
    isScrollControlled: true,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (_) => _ShareSheet(card: card, text: text, fileName: fileName),
  );
}

class _ShareSheet extends StatefulWidget {
  const _ShareSheet({required this.card, required this.text, required this.fileName});
  final Widget card;
  final String text, fileName;

  @override
  State<_ShareSheet> createState() => _ShareSheetState();
}

class _ShareSheetState extends State<_ShareSheet> {
  final _key = GlobalKey();
  bool _busy = false;

  Future<void> _share() async {
    setState(() => _busy = true);
    try {
      final boundary = _key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 3);
      final png = (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
      image.dispose();
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile.fromData(png, mimeType: 'image/png')],
          fileNameOverrides: ['${widget.fileName}.png'],
          text: widget.text,
        ),
      );
      if (mounted) Navigator.of(context).pop();
    } on Object {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('Partage impossible'))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            RepaintBoundary(key: _key, child: widget.card),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.accent,
                  foregroundColor: AppColors.bg,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
                onPressed: _busy ? null : _share,
                icon: _busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.bg),
                      )
                    : const Icon(Icons.share_rounded),
                label: Text(tr('Partager'), style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The frame of every shared picture: dark card, JoSport brand on top.
class _Frame extends StatelessWidget {
  const _Frame({required this.child, this.tag});
  final Widget child;
  final String? tag;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      decoration: BoxDecoration(
        color: AppColors.bg,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const LogoMark(size: 24),
              const SizedBox(width: 8),
              const Text(
                'JoSport',
                style: TextStyle(color: AppColors.text, fontSize: 15, fontWeight: FontWeight.w900),
              ),
              const Spacer(),
              if (tag != null)
                Flexible(
                  child: Text(
                    tag!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: AppColors.textDim, fontSize: 12),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          child,
        ],
      ),
    );
  }
}

/// A match result (or kick-off time) as a picture.
class MatchShareCard extends StatelessWidget {
  const MatchShareCard({super.key, required this.match});
  final MatchSummary match;

  @override
  Widget build(BuildContext context) {
    final m = match;
    final played = m.state != MatchState.pre;
    final status = switch (m.state) {
      MatchState.post => tr('Terminé'),
      MatchState.live => m.clock.isEmpty ? tr('En direct') : tr('En direct · {0}', [m.clock]),
      _ => DateFormat(tr('EEEE d MMMM · HH:mm'), Lang.date).format(m.date),
    };
    Widget team(MatchSide s) => Expanded(
      child: Column(
        children: [
          TeamLogo(s.team.logo, size: 56),
          const SizedBox(height: 8),
          Text(
            s.team.shortName ?? s.team.name,
            maxLines: 2,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.text, fontSize: 14, fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
    List<String> scorers(MatchSide s) => [
      for (final g in m.goals.where((g) => g.teamId == s.team.id).take(5))
        '${g.player} ${g.minute}${g.penalty
            ? ' (p)'
            : g.ownGoal
            ? ' (csc)'
            : ''}',
    ];
    final hs = scorers(m.home), as = scorers(m.away);

    return _Frame(
      tag: m.leagueName,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              team(m.home),
              SizedBox(
                width: 110,
                child: Column(
                  children: [
                    const SizedBox(height: 10),
                    Text(
                      played ? '${m.home.score ?? 0} : ${m.away.score ?? 0}' : DateFormat('HH:mm').format(m.date),
                      style: TextStyle(
                        color: m.state == MatchState.live ? AppColors.live : AppColors.text,
                        fontSize: 34,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
              ),
              team(m.away),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            status,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.accent, fontSize: 13, fontWeight: FontWeight.w700),
          ),
          if (hs.isNotEmpty || as.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Divider(color: AppColors.border, height: 1),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    hs.join('\n'),
                    style: const TextStyle(color: AppColors.textDim, fontSize: 12, height: 1.4),
                  ),
                ),
                const Icon(Icons.sports_soccer_rounded, size: 14, color: AppColors.textFaint),
                Expanded(
                  child: Text(
                    as.join('\n'),
                    textAlign: TextAlign.right,
                    style: const TextStyle(color: AppColors.textDim, fontSize: 12, height: 1.4),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

String matchShareText(MatchSummary m) => m.state == MatchState.pre
    ? tr('{0} – {1}, {2} · via JoSport', [
        m.home.team.name,
        m.away.team.name,
        DateFormat(tr('EEEE d MMMM à HH:mm'), Lang.date).format(m.date),
      ])
    : tr('{0} {1}-{2} {3} · via JoSport', [m.home.team.name, m.home.score ?? 0, m.away.score ?? 0, m.away.team.name]);

/// A coupon and its bets as a picture.
class CouponShareCard extends StatelessWidget {
  const CouponShareCard({super.key, required this.coupon});
  final Coupon coupon;

  @override
  Widget build(BuildContext context) {
    final c = coupon, color = couponColor(c.kind);
    return _Frame(
      tag: DateFormat(tr('EEEE d MMMM'), Lang.date).format(c.day),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(couponIcon(c.kind), color: color),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  tr('Coupon {0}', [c.kind.label]),
                  style: const TextStyle(color: AppColors.text, fontSize: 19, fontWeight: FontWeight.w900),
                ),
              ),
              CouponStatusChip(c),
            ],
          ),
          const SizedBox(height: 12),
          for (final l in c.legs)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                children: [
                  Icon(
                    switch (l.result) {
                      LegResult.won => Icons.check_circle_rounded,
                      LegResult.lost => Icons.cancel_rounded,
                      LegResult.void_ => Icons.remove_circle_outline_rounded,
                      LegResult.pending => Icons.radio_button_unchecked_rounded,
                    },
                    size: 18,
                    color: switch (l.result) {
                      LegResult.won => AppColors.win,
                      LegResult.lost => AppColors.loss,
                      _ => AppColors.textFaint,
                    },
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${l.home} – ${l.away}${l.score == null ? '' : '  ${l.score}'}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: AppColors.text, fontSize: 13, fontWeight: FontWeight.w700),
                        ),
                        Text(l.label, style: const TextStyle(color: AppColors.textDim, fontSize: 12)),
                      ],
                    ),
                  ),
                  Text(
                    oddsFr(l.fairOdds),
                    style: const TextStyle(color: AppColors.text, fontSize: 13, fontWeight: FontWeight.w800),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(color: AppColors.surface2, borderRadius: BorderRadius.circular(14)),
            child: Row(
              children: [
                Text(tr('Cote totale'), style: TextStyle(color: AppColors.textDim, fontSize: 13)),
                const Spacer(),
                Text(
                  oddsText(c),
                  style: TextStyle(color: color, fontSize: 20, fontWeight: FontWeight.w900),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

String couponShareText(Coupon c) => switch (c.status) {
  CouponStatus.won => tr('Coupon {0} gagné ✅ cote {1} · via JoSport', [c.kind.label, oddsText(c)]),
  CouponStatus.lost => tr('Coupon {0} · via JoSport', [c.kind.label]),
  CouponStatus.pending => tr('Mon coupon {0} du jour, cote {1} · via JoSport', [c.kind.label, oddsText(c)]),
};

/// The coupons record as a picture.
class RecordShareCard extends StatelessWidget {
  const RecordShareCard({super.key, required this.title, required this.stats});
  final String title;
  final CouponStats stats;

  @override
  Widget build(BuildContext context) => _Frame(
    tag: tr('Bilan des coupons'),
    child: RecordBody(title: title, stats: stats),
  );
}

String recordShareText(String title, CouponStats s) => tr(
  'Coupons JoSport {0} : {1} gagnés sur {2}, gain simulé {3} ({4} par coupon)',
  [title.toLowerCase(), s.won, s.settled, fbu(s.gain), fbu(couponStake, sign: false)],
);

/// The picture sent by "Partager JoSport": what the app does, and a QR code to download it.
class PromoShareCard extends StatelessWidget {
  const PromoShareCard({super.key});

  @override
  Widget build(BuildContext context) {
    Widget feature(IconData icon, String title, String text) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: AppColors.accent.withValues(alpha: 0.13),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: AppColors.accent, size: 21),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(color: AppColors.text, fontSize: 14, fontWeight: FontWeight.w800),
                ),
                Text(text, style: const TextStyle(color: AppColors.textDim, fontSize: 12)),
              ],
            ),
          ),
        ],
      ),
    );

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF0E2A20), AppColors.bg, AppColors.bg],
        ),
        border: Border.all(color: AppColors.border),
      ),
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const LogoMark(size: 46),
              const SizedBox(width: 10),
              Text(
                tr('Jo'),
                style: TextStyle(color: AppColors.text, fontSize: 30, fontWeight: FontWeight.w900),
              ),
              ShaderMask(
                shaderCallback: (r) => AppColors.brandGradient.createShader(r),
                child: Text(
                  tr('Sport'),
                  style: TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w900),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            tr('Tout le foot au même endroit'),
            style: TextStyle(color: AppColors.text, fontSize: 17, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 12),
          feature(Icons.sports_soccer_rounded, tr('Scores en direct'), tr('Buts, compos, stats, classements')),
          feature(Icons.play_circle_rounded, tr('Résumés vidéo'), tr('Les buts des matchs, dans l’app')),
          feature(
            Icons.confirmation_number_rounded,
            tr('Pronos et coupons du jour'),
            tr('Avec le bilan de la semaine'),
          ),
          feature(
            Icons.notifications_active_rounded,
            tr('Alertes et widget'),
            tr('Coups d’envoi, buts, scores finaux'),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(18)),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
                  child: QrImageView(data: downloadPage, size: 84, padding: EdgeInsets.zero),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr('Gratuit · Android'),
                        style: TextStyle(color: AppColors.accent, fontSize: 15, fontWeight: FontWeight.w900),
                      ),
                      SizedBox(height: 4),
                      Text(
                        tr('Scanne le code ou ouvre le lien du message pour télécharger.'),
                        style: TextStyle(color: AppColors.textDim, fontSize: 12.5, height: 1.35),
                      ),
                    ],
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

String get promoShareText => tr(
  '⚽ JoSport : scores en direct, résumés vidéo, pronos et coupons du jour, gratuit et sans pub.\n📲 Télécharge l’app : {0}',
  [downloadPage],
);
