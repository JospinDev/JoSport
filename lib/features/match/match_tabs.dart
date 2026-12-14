import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/router.dart';
import '../../app/theme.dart';
import '../../core/links.dart';
import '../../data/models.dart';
import '../../state/providers.dart';
import '../../widgets/common.dart';
import '../videos/video_card.dart';
import '../videos/youtube_embed.dart';
import '../../core/i18n.dart';

/// Scroll view for a tab inside the match NestedScrollView.
class TabScroll extends StatelessWidget {
  const TabScroll({super.key, required this.name, required this.children});
  final String name;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return CustomScrollView(
      key: PageStorageKey(name),
      slivers: [
        SliverOverlapInjector(handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context)),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          sliver: SliverList.list(children: children),
        ),
      ],
    );
  }
}

// ====================== Summary ======================
class SummaryTab extends ConsumerWidget {
  const SummaryTab({super.key, required this.detail});
  final MatchDetail detail;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final match = detail.match;
    final videos = ref.watch(matchVideosProvider(matchVideosKey(match)));
    final official = videos.hasValue ? videos.requireValue : const <VideoItem>[];
    final timeline = match.isLive ? detail.timeline.reversed.toList() : detail.timeline;

    return TabScroll(
      name: 'summary',
      children: [
        _WatchCard(detail: detail, official: official),
        if (official.isNotEmpty) ...[
          SectionTitle(tr('Vidéos officielles du match'), padding: EdgeInsets.fromLTRB(4, 22, 4, 10)),
          SizedBox(
            height: 186,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: official.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (_, k) => SizedBox(
                width: 240,
                child: VideoCard(video: official[k], compact: true, related: official),
              ),
            ),
          ),
        ],
        if (timeline.isNotEmpty) ...[
          SectionTitle(
            match.isLive ? tr('Temps forts (en direct)') : tr('Temps forts'),
            padding: const EdgeInsets.fromLTRB(4, 22, 4, 10),
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(children: _timelineRows(timeline, match)),
            ),
          ),
        ] else if (match.state == MatchState.pre)
          Padding(
            padding: EdgeInsets.only(top: 8),
            child: _InfoBanner(
              icon: Icons.schedule_rounded,
              text: tr('Les compositions, le direct et les statistiques apparaîtront ici avant et pendant le match.'),
            ),
          ),
        SectionTitle(tr('Infos du match'), padding: EdgeInsets.fromLTRB(4, 22, 4, 10)),
        _MatchInfoCard(detail: detail),
      ],
    );
  }

  List<Widget> _timelineRows(List<TimelineEvent> events, MatchSummary match) {
    // Running score for goals, computed chronologically.
    final scores = <TimelineEvent, String>{};
    var h = 0, a = 0;
    for (final e in detail.timeline) {
      if (e.kind == TimelineKind.goal || e.kind == TimelineKind.penaltyGoal || e.kind == TimelineKind.ownGoal) {
        if (e.teamId == match.home.team.id) {
          e.kind == TimelineKind.ownGoal ? a++ : h++;
        } else {
          e.kind == TimelineKind.ownGoal ? h++ : a++;
        }
        scores[e] = '$h - $a';
      }
    }
    return [for (final e in events) _TimelineRow(event: e, isHome: e.teamId == match.home.team.id, score: scores[e])];
  }
}

/// "Regarder" card: official live / highlights in the app, YouTube search, and known broadcasters.
class _WatchCard extends StatelessWidget {
  const _WatchCard({required this.detail, required this.official});
  final MatchDetail detail;
  final List<VideoItem> official;

  @override
  Widget build(BuildContext context) {
    final match = detail.match;
    final live = match.isLive;
    // matchVideos only keeps live streams whose title names both teams: this is the match's own stream.
    final liveVideo = official.where((v) => v.kind == VideoKind.live).firstOrNull;
    final clip = official.where((v) => v.kind == VideoKind.highlights || v.kind == VideoKind.fullMatch).firstOrNull;
    // After the match, highlights first, then the replay of the stream.
    final best = match.state == MatchState.post ? (clip ?? liveVideo) : (liveVideo ?? clip);
    final streamState = switch (match.state) {
      MatchState.live => LiveStreamState.onAir,
      MatchState.pre => LiveStreamState.upcoming,
      MatchState.post => LiveStreamState.replay,
    };
    final where = liveVideo == null ? '' : (liveVideo.embeddable ? tr('dans l’app') : tr('sur YouTube'));
    final query = '${match.home.team.name} vs ${match.away.team.name} ${live ? 'live' : 'highlights'}';
    final (title, subtitle) = switch (match.state) {
      MatchState.live => (
        tr('Match en cours · {0}', [match.statusLabel]),
        liveVideo != null
            ? tr('Direct officiel gratuit de {0} : à regarder {1}.', [liveVideo.channel, where])
            : tr('Score, stats et commentaire se mettent à jour tout seuls.'),
      ),
      MatchState.post => (
        tr('Résumé vidéo'),
        best != null ? tr('Vidéo officielle disponible : lecture dans l’app.') : tr('Buts et temps forts sur YouTube.'),
      ),
      MatchState.pre => (
        tr('Où regarder ce match'),
        liveVideo != null
            ? tr('Diffusé en direct et gratuitement par la chaîne officielle {0} ({1}).', [liveVideo.channel, where])
            : tr('Diffuseurs officiels connus et chaîne de la compétition.'),
      ),
    };

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          colors: live
              ? [AppColors.live.withValues(alpha: 0.22), AppColors.surface]
              : [AppColors.accent.withValues(alpha: 0.14), AppColors.blue.withValues(alpha: 0.14)],
        ),
        border: Border.all(color: AppColors.border),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: live ? null : AppColors.brandGradient,
                  color: live ? AppColors.live : null,
                ),
                child: Icon(
                  live ? Icons.sensors_rounded : (best != null ? Icons.play_arrow_rounded : Icons.live_tv_rounded),
                  color: AppColors.bg,
                  size: 28,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
                    const SizedBox(height: 3),
                    Text(subtitle, style: const TextStyle(color: AppColors.textDim, fontSize: 12.5)),
                  ],
                ),
              ),
            ],
          ),
          if (best != null) ...[
            const SizedBox(height: 14),
            VideoRow(
              video: best,
              liveState: best.kind == VideoKind.live ? streamState : null,
              onTap: () => context.openVideo(best, related: official),
            ),
          ],
          if (match.state != MatchState.pre) ...[
            const SizedBox(height: 14),
            YoutubeButton(
              url: youtubeSearch(query),
              compact: true,
              label: live ? tr('Chercher un direct officiel') : tr('Chercher le résumé'),
            ),
          ],
          const SizedBox(height: 14),
          const Divider(height: 1),
          const SizedBox(height: 12),
          Row(
            children: [
              const Icon(Icons.live_tv_rounded, size: 16, color: AppColors.textDim),
              const SizedBox(width: 8),
              Text(tr('Où regarder'), style: TextStyle(fontWeight: FontWeight.w800)),
              const Spacer(),
              if (detail.broadcasts.isNotEmpty)
                Text(
                  tr('Diffuseurs {0}', [_regionFr(detail.broadcasts.first.region)]),
                  style: const TextStyle(color: AppColors.textFaint, fontSize: 11.5),
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (detail.broadcasts.isEmpty)
            Text(
              tr('Diffuseur non communiqué. Vérifie chez ton diffuseur local (TV ou appli officielle).'),
              style: TextStyle(color: AppColors.textDim, fontSize: 12.5),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final b in detail.broadcasts)
                  Chip(
                    avatar: Icon(b.streaming ? Icons.wifi_tethering_rounded : Icons.tv_rounded, size: 16),
                    label: Text(b.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                    backgroundColor: AppColors.surface2,
                    side: const BorderSide(color: AppColors.border),
                    shape: const StadiumBorder(),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

String _regionFr(String? region) => switch (region) {
  'us' => tr('aux États-Unis'),
  'gb' || 'uk' => tr('au Royaume-Uni'),
  'fr' => tr('en France'),
  null => 'officiels',
  _ => '(${region.toUpperCase()})',
};

class _InfoBanner extends StatelessWidget {
  const _InfoBanner({required this.icon, required this.text});
  final IconData icon;
  final String text;
  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(icon, color: AppColors.accent),
            const SizedBox(width: 12),
            Expanded(
              child: Text(text, style: const TextStyle(color: AppColors.textDim)),
            ),
          ],
        ),
      ),
    );
  }
}

class _TimelineRow extends StatelessWidget {
  const _TimelineRow({required this.event, required this.isHome, this.score});
  final TimelineEvent event;
  final bool isHome;
  final String? score;

  @override
  Widget build(BuildContext context) {
    if (event.kind == TimelineKind.period) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 14),
        child: Row(
          children: [
            const Expanded(child: Divider()),
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 10),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(color: AppColors.surface3, borderRadius: BorderRadius.circular(20)),
              child: Text(
                event.text ?? event.minute,
                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: AppColors.textDim),
              ),
            ),
            const Expanded(child: Divider()),
          ],
        ),
      );
    }
    final content = _content();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 12),
      child: Row(
        children: [
          Expanded(
            child: isHome ? Align(alignment: Alignment.centerRight, child: content) : const SizedBox(),
          ),
          Container(
            width: 46,
            margin: const EdgeInsets.symmetric(horizontal: 8),
            padding: const EdgeInsets.symmetric(vertical: 5),
            decoration: BoxDecoration(color: AppColors.surface2, borderRadius: BorderRadius.circular(10)),
            child: Text(
              event.minute,
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
            ),
          ),
          Expanded(
            child: isHome ? const SizedBox() : Align(alignment: Alignment.centerLeft, child: content),
          ),
        ],
      ),
    );
  }

  Widget _content() {
    final icon = _icon();
    final isGoal =
        event.kind == TimelineKind.goal || event.kind == TimelineKind.penaltyGoal || event.kind == TimelineKind.ownGoal;
    final suffix = switch (event.kind) {
      TimelineKind.penaltyGoal => ' (pen.)',
      TimelineKind.ownGoal => ' (csc)',
      TimelineKind.penaltyMissed => tr(' (pen. manqué)'),
      _ => '',
    };
    final lines = <Widget>[
      Text(
        '${event.primary ?? ''}$suffix',
        textAlign: isHome ? TextAlign.right : TextAlign.left,
        style: TextStyle(fontWeight: isGoal ? FontWeight.w800 : FontWeight.w600, fontSize: 13.5),
      ),
      if (event.kind == TimelineKind.sub && event.secondary != null)
        Text(
          event.secondary!,
          style: const TextStyle(color: AppColors.loss, fontSize: 12, fontWeight: FontWeight.w600),
        ),
      if (isGoal && event.secondary != null && event.kind != TimelineKind.ownGoal)
        Text(tr('Passe : {0}', [event.secondary]), style: const TextStyle(color: AppColors.textDim, fontSize: 12)),
      if (isGoal && score != null) Text(score!, style: scoreStyle(12, color: AppColors.accent)),
    ];
    final textCol = Flexible(
      child: Column(crossAxisAlignment: isHome ? CrossAxisAlignment.end : CrossAxisAlignment.start, children: lines),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: isHome ? [textCol, const SizedBox(width: 10), icon] : [icon, const SizedBox(width: 10), textCol],
    );
  }

  Widget _icon() {
    Widget card(Color c) => Container(
      width: 12,
      height: 16,
      decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(2.5)),
    );
    return switch (event.kind) {
      TimelineKind.goal ||
      TimelineKind.penaltyGoal => const Icon(Icons.sports_soccer, size: 20, color: AppColors.accent),
      TimelineKind.ownGoal => const Icon(Icons.sports_soccer, size: 20, color: AppColors.loss),
      TimelineKind.penaltyMissed => const Icon(Icons.close_rounded, size: 20, color: AppColors.loss),
      TimelineKind.yellow => card(AppColors.yellow),
      TimelineKind.red => card(AppColors.red),
      TimelineKind.sub => const Icon(Icons.swap_vert_rounded, size: 20, color: AppColors.win),
      TimelineKind.period => const SizedBox(),
    };
  }
}

class _MatchInfoCard extends StatelessWidget {
  const _MatchInfoCard({required this.detail});
  final MatchDetail detail;

  @override
  Widget build(BuildContext context) {
    final m = detail.match;
    final rows = <(IconData, String, String)>[
      if (m.leagueName != null) (Icons.emoji_events_outlined, tr('Compétition'), m.leagueName!),
      (Icons.event_rounded, tr('Date'), DateFormat(tr('EEEE d MMMM y'), Lang.date).format(m.date)),
      (Icons.schedule_rounded, tr('Coup d\'envoi'), DateFormat.Hm().format(m.date)),
      if (m.venue != null) (Icons.stadium_outlined, tr('Stade'), m.venue!),
      if (detail.city != null) (Icons.location_on_outlined, tr('Ville'), detail.city!),
      if (detail.attendance != null && detail.attendance! > 0)
        (Icons.groups_outlined, tr('Affluence'), NumberFormat.decimalPattern(Lang.date).format(detail.attendance)),
    ];
    return Card(
      child: Column(
        children: [
          for (var k = 0; k < rows.length; k++) ...[
            if (k > 0) const Divider(indent: 50),
            ListTile(
              dense: true,
              leading: Icon(rows[k].$1, color: AppColors.textDim, size: 20),
              title: Text(rows[k].$2, style: const TextStyle(color: AppColors.textDim, fontSize: 13)),
              trailing: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 200),
                child: Text(
                  rows[k].$3,
                  textAlign: TextAlign.right,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ====================== Stats ======================
class StatsTab extends StatelessWidget {
  const StatsTab({super.key, required this.detail});
  final MatchDetail detail;

  @override
  Widget build(BuildContext context) {
    final m = detail.match;
    final homeC = teamTint(m.home.team.color, AppColors.blue);
    var awayC = teamTint(m.away.team.color, AppColors.accent);
    if ((homeC.r - awayC.r).abs() + (homeC.g - awayC.g).abs() + (homeC.b - awayC.b).abs() < 0.35) {
      awayC = AppColors.accent;
    }
    final possession = detail.stats.where((s) => s.percent).firstOrNull;
    final others = detail.stats.where((s) => !s.percent).toList();

    return TabScroll(
      name: 'stats',
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Row(
                  children: [
                    TeamLogo(m.home.team.logo, size: 26),
                    const Spacer(),
                    const Text(
                      'STATISTIQUES',
                      style: TextStyle(
                        color: AppColors.textDim,
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                        letterSpacing: 1,
                      ),
                    ),
                    const Spacer(),
                    TeamLogo(m.away.team.logo, size: 26),
                  ],
                ),
                if (possession != null) ...[
                  const SizedBox(height: 18),
                  _PossessionBar(row: possession, homeC: homeC, awayC: awayC),
                ],
                const SizedBox(height: 8),
                for (final r in others) _StatLine(row: r, homeC: homeC, awayC: awayC),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

String _fmt(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);

class _PossessionBar extends StatelessWidget {
  const _PossessionBar({required this.row, required this.homeC, required this.awayC});
  final StatRow row;
  final Color homeC, awayC;

  @override
  Widget build(BuildContext context) {
    final total = row.home + row.away;
    final hp = total == 0 ? 0.5 : row.home / total;
    return Column(
      children: [
        Row(
          children: [
            Text('${row.home.round()}%', style: scoreStyle(22, color: homeC)),
            const Spacer(),
            Text(
              tr('Possession'),
              style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.textDim),
            ),
            const Spacer(),
            Text('${row.away.round()}%', style: scoreStyle(22, color: awayC)),
          ],
        ),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: SizedBox(
            height: 12,
            child: Row(
              children: [
                Expanded(
                  flex: (hp * 1000).round(),
                  child: Container(color: homeC),
                ),
                const SizedBox(width: 3),
                Expanded(
                  flex: ((1 - hp) * 1000).round(),
                  child: Container(color: awayC),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _StatLine extends StatelessWidget {
  const _StatLine({required this.row, required this.homeC, required this.awayC});
  final StatRow row;
  final Color homeC, awayC;

  @override
  Widget build(BuildContext context) {
    final max = row.home > row.away ? row.home : row.away;
    final homeLead = row.home > row.away, awayLead = row.away > row.home;
    Widget bar(double v, Color c, bool lead, bool alignRight) => Expanded(
      child: Container(
        height: 6,
        decoration: BoxDecoration(color: AppColors.surface3, borderRadius: BorderRadius.circular(6)),
        alignment: alignRight ? Alignment.centerRight : Alignment.centerLeft,
        child: FractionallySizedBox(
          widthFactor: max == 0 ? 0 : (v / max).clamp(0.0, 1.0),
          child: Container(
            decoration: BoxDecoration(
              color: lead ? c : c.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(6),
            ),
          ),
        ),
      ),
    );
    TextStyle valueStyle(bool lead, Color c) => scoreStyle(15, color: lead ? c : AppColors.text);
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        children: [
          Row(
            children: [
              SizedBox(width: 52, child: Text(_fmt(row.home), style: valueStyle(homeLead, homeC))),
              Expanded(
                child: Text(
                  row.label,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5, color: AppColors.textDim),
                ),
              ),
              SizedBox(
                width: 52,
                child: Text(_fmt(row.away), textAlign: TextAlign.right, style: valueStyle(awayLead, awayC)),
              ),
            ],
          ),
          const SizedBox(height: 7),
          Row(
            children: [
              bar(row.home, homeC, homeLead, true),
              const SizedBox(width: 6),
              bar(row.away, awayC, awayLead, false),
            ],
          ),
        ],
      ),
    );
  }
}

// ====================== Head to head & form ======================
class H2HTab extends StatelessWidget {
  const H2HTab({super.key, required this.detail});
  final MatchDetail detail;

  @override
  Widget build(BuildContext context) {
    final m = detail.match;
    var hw = 0, dr = 0, aw = 0;
    for (final g in detail.h2h) {
      final hs = int.tryParse(g.homeScore ?? ''), as_ = int.tryParse(g.awayScore ?? '');
      if (hs == null || as_ == null) continue;
      if (hs == as_) {
        dr++;
        continue;
      }
      final winner = hs > as_ ? g.home?.id : g.away?.id;
      winner == m.home.team.id ? hw++ : aw++;
    }
    return TabScroll(
      name: 'h2h',
      children: [
        if (detail.h2h.isNotEmpty) ...[
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 12),
              child: Row(
                children: [
                  _H2HCount(logo: m.home.team.logo, value: hw, label: tr('Victoires'), color: AppColors.blue),
                  _H2HCount(value: dr, label: tr('Nuls'), color: AppColors.textDim),
                  _H2HCount(logo: m.away.team.logo, value: aw, label: tr('Victoires'), color: AppColors.accent),
                ],
              ),
            ),
          ),
          SectionTitle(tr('Dernières confrontations'), padding: EdgeInsets.fromLTRB(4, 22, 4, 10)),
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (var k = 0; k < detail.h2h.length; k++) ...[
                  if (k > 0) const Divider(indent: 14, endIndent: 14),
                  _H2HGameRow(game: detail.h2h[k]),
                ],
              ],
            ),
          ),
        ],
        for (final f in detail.form) ...[
          SectionTitle(tr('Forme · {0}', [f.team.name]), padding: const EdgeInsets.fromLTRB(4, 22, 4, 10)),
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
                  child: Row(
                    children: [
                      TeamLogo(
                        f.team.logo ?? (f.team.id == m.home.team.id ? m.home.team.logo : m.away.team.logo),
                        size: 26,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(f.team.name, style: const TextStyle(fontWeight: FontWeight.w800)),
                      ),
                      for (final g in f.games.reversed)
                        Padding(padding: const EdgeInsets.only(left: 4), child: FormBadge(g.result)),
                    ],
                  ),
                ),
                for (final g in f.games) _FormGameRow(game: g),
                const SizedBox(height: 6),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _H2HCount extends StatelessWidget {
  const _H2HCount({this.logo, required this.value, required this.label, required this.color});
  final String? logo;
  final int value;
  final String label;
  final Color color;
  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          if (logo != null)
            TeamLogo(logo, size: 30)
          else
            const SizedBox(height: 30, child: Icon(Icons.handshake_outlined, color: AppColors.textDim)),
          const SizedBox(height: 8),
          Text('$value', style: scoreStyle(28, color: color)),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(color: AppColors.textDim, fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

class _H2HGameRow extends StatelessWidget {
  const _H2HGameRow({required this.game});
  final PastGame game;
  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => context.openMatchId(game.id, null),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Column(
          children: [
            Text(
              [
                if (game.date != null) DateFormat(tr('d MMM y'), Lang.date).format(game.date!),
                ?game.competition,
              ].join(' · '),
              style: const TextStyle(color: AppColors.textFaint, fontSize: 11.5, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    game.home?.name ?? '',
                    textAlign: TextAlign.right,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                const SizedBox(width: 8),
                TeamLogo(game.home?.logo, size: 22),
                Container(
                  width: 64,
                  margin: const EdgeInsets.symmetric(horizontal: 8),
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  decoration: BoxDecoration(color: AppColors.surface2, borderRadius: BorderRadius.circular(8)),
                  child: Text(
                    '${game.homeScore ?? '-'} - ${game.awayScore ?? '-'}',
                    textAlign: TextAlign.center,
                    style: scoreStyle(15),
                  ),
                ),
                TeamLogo(game.away?.logo, size: 22),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    game.away?.name ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class FormBadge extends StatelessWidget {
  const FormBadge(this.result, {super.key, this.size = 22});
  final String? result;
  final double size;
  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (result) {
      'W' => ('V', AppColors.win),
      'D' => ('N', AppColors.draw),
      'L' => ('D', AppColors.loss),
      _ => ('-', AppColors.surface3),
    };
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(6)),
      child: Text(
        label,
        style: TextStyle(fontWeight: FontWeight.w900, fontSize: size * 0.5, color: AppColors.bg),
      ),
    );
  }
}

class _FormGameRow extends StatelessWidget {
  const _FormGameRow({required this.game});
  final PastGame game;
  @override
  Widget build(BuildContext context) {
    final away = game.atVs == '@';
    return InkWell(
      onTap: game.id.isEmpty ? null : () => context.openMatchId(game.id, null),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Row(
          children: [
            SizedBox(
              width: 52,
              child: Text(
                game.date == null ? '' : DateFormat('dd/MM', Lang.date).format(game.date!),
                style: const TextStyle(color: AppColors.textDim, fontSize: 12),
              ),
            ),
            Icon(away ? Icons.flight_takeoff_rounded : Icons.home_rounded, size: 15, color: AppColors.textFaint),
            const SizedBox(width: 8),
            TeamLogo(game.opponent?.logo, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    game.opponent?.name ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                  ),
                  if (game.competition != null)
                    Text(
                      game.competition!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: AppColors.textFaint, fontSize: 11),
                    ),
                ],
              ),
            ),
            Text('${game.homeScore ?? '-'} - ${game.awayScore ?? '-'}', style: scoreStyle(14)),
            const SizedBox(width: 10),
            FormBadge(game.result, size: 20),
          ],
        ),
      ),
    );
  }
}

// ====================== Commentary ======================
class CommentaryTab extends StatelessWidget {
  const CommentaryTab({super.key, required this.detail});
  final MatchDetail detail;

  @override
  Widget build(BuildContext context) {
    return TabScroll(
      name: 'commentary',
      children: [
        if (detail.match.isLive)
          Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: Row(
              children: [
                LiveDot(),
                SizedBox(width: 8),
                Text(
                  tr('Commentaire en direct (en anglais) · mise à jour auto'),
                  style: TextStyle(color: AppColors.textDim, fontWeight: FontWeight.w600, fontSize: 12.5),
                ),
              ],
            ),
          ),
        for (final c in detail.commentary)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 50,
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  decoration: BoxDecoration(color: AppColors.surface2, borderRadius: BorderRadius.circular(10)),
                  child: Text(
                    c.minute.isEmpty ? '•' : c.minute,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    c.text,
                    style: TextStyle(
                      height: 1.4,
                      fontSize: 14,
                      fontWeight: c.text.startsWith('Goal') ? FontWeight.w800 : FontWeight.w500,
                      color: c.text.startsWith('Goal') ? AppColors.accent : AppColors.text,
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
