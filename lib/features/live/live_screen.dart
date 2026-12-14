import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/router.dart';
import '../../app/theme.dart';
import '../../core/links.dart';
import '../../data/leagues.dart';
import '../../data/models.dart';
import '../../state/providers.dart';
import '../../widgets/common.dart';
import '../videos/video_card.dart';
import '../videos/youtube_embed.dart';
import '../../core/i18n.dart';

/// "Direct" hub: matches being played now (live data) and official live / full-match videos.
class LiveScreen extends ConsumerStatefulWidget {
  const LiveScreen({super.key});
  @override
  ConsumerState<LiveScreen> createState() => _LiveScreenState();
}

class _LiveScreenState extends ConsumerState<LiveScreen> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!mounted) return;
      ref.invalidate(matchesOfDayProvider(dayOnly(DateTime.now())));
      ref.invalidate(officialLivesProvider);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    ref.invalidate(videosProvider(null));
    ref.invalidate(matchesOfDayProvider(dayOnly(DateTime.now())));
    await ref.read(matchesOfDayProvider(dayOnly(DateTime.now())).future);
  }

  @override
  Widget build(BuildContext context) {
    final today = ref.watch(matchesOfDayProvider(dayOnly(DateTime.now())));
    final videos = ref.watch(videosProvider(null));
    final all = videos.hasValue ? videos.requireValue : const <VideoItem>[];
    final livesAsync = ref.watch(officialLivesProvider);
    final lives = (livesAsync.hasValue ? livesAsync.requireValue : const <OfficialLive>[]).take(16).toList();
    final onAir = lives.where((l) => l.state == LiveStreamState.onAir).toList();
    final later = lives.where((l) => l.state != LiveStreamState.onAir).toList();
    final fullMatches = all.where((v) => v.kind == VideoKind.fullMatch).take(10).toList();
    final related = [...lives.map((l) => l.video), ...fullMatches];

    return Scaffold(
      appBar: AppBar(title: Row(children: [LiveDot(), SizedBox(width: 10), Text(tr('Direct'))])),
      body: RefreshIndicator(
        color: AppColors.accent,
        onRefresh: _refresh,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
          children: [
            // ---- Official free streams on air: the first thing to see ----
            if (onAir.isNotEmpty) ...[
              SectionTitle(tr('Regarder maintenant · gratuit'), padding: EdgeInsets.fromLTRB(4, 8, 4, 12)),
              for (final l in onAir) ...[
                VideoRow(
                  video: l.video,
                  liveState: l.state,
                  subtitle: _liveSubtitle(l),
                  onTap: () => context.openVideo(l.video, related: related),
                ),
                const SizedBox(height: 12),
              ],
              const SizedBox(height: 10),
            ],

            // ---- Matches being played ----
            ...today.when(
              loading: () => [const ShimmerList(count: 2, itemHeight: 150, shrinkWrap: true)],
              error: (e, _) => [MessageView(icon: Icons.wifi_off_rounded, title: '$e')],
              data: (matches) {
                final live = matches.where((m) => m.isLive).toList()
                  ..sort((a, b) => leagueRank(a.leagueId).compareTo(leagueRank(b.leagueId)));
                final next = matches.where((m) => m.state == MatchState.pre && m.date.isAfter(DateTime.now())).toList()
                  ..sort((a, b) => a.date.compareTo(b.date));
                return [
                  SectionTitle(
                    live.isEmpty ? tr('Matchs en cours') : tr('Matchs en cours · {0}', [live.length]),
                    padding: const EdgeInsets.fromLTRB(4, 8, 4, 12),
                  ),
                  if (live.isEmpty)
                    _EmptyCard(
                      icon: Icons.sports_soccer_rounded,
                      text: tr('Aucun match en cours pour le moment. Les scores se mettent à jour tout seuls.'),
                    )
                  else
                    for (final m in live) ...[LiveMatchCard(match: m), const SizedBox(height: 12)],
                  if (next.isNotEmpty) ...[
                    SectionTitle(tr('Prochains coups d’envoi'), padding: EdgeInsets.fromLTRB(4, 18, 4, 10)),
                    Card(
                      child: Column(
                        children: [
                          for (var k = 0; k < next.length && k < 5; k++) ...[
                            if (k > 0) const Divider(indent: 16, endIndent: 16),
                            _KickoffRow(match: next[k]),
                          ],
                        ],
                      ),
                    ),
                  ],
                ];
              },
            ),

            // ---- Official live streams: on air, scheduled, replays ----
            SectionTitle(tr('Directs officiels gratuits'), padding: EdgeInsets.fromLTRB(4, 26, 4, 6)),
            Padding(
              padding: EdgeInsets.fromLTRB(4, 0, 4, 12),
              child: Text(
                tr(
                  'Matchs diffusés en entier, en direct et gratuitement par les chaînes officielles (ISL, J.League, A-Leagues, Bundesliga, CAF, UEFA, CONMEBOL…), annoncés à l’avance. Selon ton pays, certains peuvent être bloqués par la chaîne.',
                ),
                style: TextStyle(color: AppColors.textDim, fontSize: 12.5, height: 1.35),
              ),
            ),
            if (livesAsync.isLoading && lives.isEmpty)
              const ShimmerList(count: 2, itemHeight: 84, shrinkWrap: true)
            else if (lives.isEmpty)
              _EmptyCard(
                icon: Icons.videocam_off_outlined,
                text: tr('Aucun direct officiel annoncé pour le moment. Regarde les matchs complets ci-dessous.'),
              )
            else
              for (final l in later) ...[
                VideoRow(
                  video: l.video,
                  liveState: l.state,
                  subtitle: _liveSubtitle(l),
                  onTap: () => context.openVideo(l.video, related: related),
                ),
                const SizedBox(height: 12),
              ],

            // ---- Official full matches ----
            if (fullMatches.isNotEmpty) ...[
              SectionTitle(tr('Matchs complets officiels'), padding: EdgeInsets.fromLTRB(4, 22, 4, 12)),
              SizedBox(
                height: 236,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: fullMatches.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 12),
                  itemBuilder: (_, k) => SizedBox(
                    width: 270,
                    child: VideoCard(video: fullMatches[k], compact: true, related: related),
                  ),
                ),
              ),
            ],

            // ---- Official channels ----
            SectionTitle(tr('Chaînes officielles'), padding: EdgeInsets.fromLTRB(4, 22, 4, 6)),
            Padding(
              padding: EdgeInsets.fromLTRB(4, 0, 4, 12),
              child: Text(
                tr('Ouvre la page « En direct » de la chaîne dans YouTube.'),
                style: TextStyle(color: AppColors.textDim, fontSize: 12.5),
              ),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in officialChannels)
                  ActionChip(
                    onPressed: () => openUrl(context, 'https://www.youtube.com/channel/${c.id}/live'),
                    avatar: const YoutubeLogo(height: 14),
                    label: Text(c.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                    backgroundColor: AppColors.surface2,
                    side: const BorderSide(color: AppColors.border),
                    shape: const StadiumBorder(),
                  ),
              ],
            ),
            const SizedBox(height: 22),
            Text(
              tr(
                'JoSport ne diffuse que des contenus officiels. Les droits TV des matchs appartiennent aux diffuseurs de chaque pays : la carte « Où regarder » de chaque match indique les diffuseurs connus.',
              ),
              style: TextStyle(color: AppColors.textFaint, fontSize: 11.5, height: 1.4),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Bundesliga · coup d'envoi sam. 13 déc. à 13:30", "Bundesliga · en direct · 67'", …
String _liveSubtitle(OfficialLive l) {
  final v = l.video;
  final m = l.match;
  return switch (l.state) {
    LiveStreamState.onAir => tr('{0} · en direct{1}', [v.channel, m != null ? ' · ${m.statusLabel}' : '']),
    LiveStreamState.upcoming =>
      m == null
          ? tr('{0} · direct programmé', [v.channel])
          : tr('{0} · coup d’envoi {1}', [v.channel, _kickoff(m.date)]),
    LiveStreamState.replay =>
      m != null && m.home.score != null
          ? tr('{0} · terminé {1}-{2} · {3}', [v.channel, m.home.score, m.away.score, timeAgo(m.date)])
          : '${v.channel} · ${timeAgo(v.published)}',
  };
}

String _kickoff(DateTime d) {
  final now = DateTime.now();
  final days = dayOnly(d).difference(dayOnly(now)).inDays;
  final hour = DateFormat.Hm(Lang.date).format(d);
  return switch (days) {
    0 => tr('aujourd’hui à {0}', [hour]),
    1 => tr('demain à {0}', [hour]),
    _ => '${DateFormat(tr('EEE d MMM'), Lang.date).format(d)} à $hour',
  };
}

class _EmptyCard extends StatelessWidget {
  const _EmptyCard({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Icon(icon, color: AppColors.textDim),
          const SizedBox(width: 12),
          Expanded(
            child: Text(text, style: const TextStyle(color: AppColors.textDim, height: 1.35)),
          ),
        ],
      ),
    );
  }
}

class _KickoffRow extends StatelessWidget {
  const _KickoffRow({required this.match});
  final MatchSummary match;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => context.openMatch(match),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              decoration: BoxDecoration(color: AppColors.surface2, borderRadius: BorderRadius.circular(8)),
              child: Text(DateFormat.Hm(Lang.date).format(match.date), style: scoreStyle(13)),
            ),
            const SizedBox(width: 12),
            TeamLogo(match.home.team.logo, size: 20),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                '${match.home.team.short} – ${match.away.team.short}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(width: 6),
            TeamLogo(match.away.team.logo, size: 20),
          ],
        ),
      ),
    );
  }
}

/// Minute played as a 0..1 progress ("67'" -> 0.74, "90'+3'" -> 1).
double matchProgress(MatchSummary m) {
  if (m.statusName == 'STATUS_HALFTIME') return 0.5;
  final min = int.tryParse(RegExp(r'\d+').firstMatch(m.clock)?.group(0) ?? '') ?? 0;
  final total = min > 90 ? 120 : 90;
  return (min / total).clamp(0.0, 1.0);
}

/// Big live card: team colours, score, minute and a progress bar of the match.
class LiveMatchCard extends StatelessWidget {
  const LiveMatchCard({super.key, required this.match, this.width});
  final MatchSummary match;
  final double? width;

  @override
  Widget build(BuildContext context) {
    final lastGoal = match.goals.isEmpty ? null : match.goals.last;
    return GestureDetector(
      onTap: () => context.openMatch(match),
      child: Container(
        width: width,
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    [match.leagueName, match.round].whereType<String>().join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: AppColors.textDim, fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ),
                const LiveBadge(),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(child: _Side(team: match.home.team)),
                Column(
                  children: [
                    Text('${match.home.score ?? 0} : ${match.away.score ?? 0}', style: scoreStyle(32)),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                      decoration: BoxDecoration(
                        color: AppColors.live.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.live.withValues(alpha: 0.5)),
                      ),
                      child: Text(
                        match.statusLabel,
                        style: const TextStyle(color: AppColors.live, fontWeight: FontWeight.w800, fontSize: 12),
                      ),
                    ),
                  ],
                ),
                Expanded(child: _Side(team: match.away.team)),
              ],
            ),
            const SizedBox(height: 14),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: matchProgress(match),
                minHeight: 5,
                backgroundColor: Colors.white.withValues(alpha: 0.08),
                valueColor: const AlwaysStoppedAnimation(AppColors.live),
              ),
            ),
            if (lastGoal != null && lastGoal.player.isNotEmpty) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  const Icon(Icons.sports_soccer, size: 14, color: AppColors.accent),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      tr('Dernier but : {0} {1}', [lastGoal.player, lastGoal.minute]),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: AppColors.textDim, fontSize: 12.5, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Side extends StatelessWidget {
  const _Side({required this.team});
  final TeamRef team;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          width: 58,
          height: 58,
          padding: const EdgeInsets.all(9),
          decoration: const BoxDecoration(color: AppColors.surface3, shape: BoxShape.circle),
          child: TeamLogo(team.logo, size: 40),
        ),
        const SizedBox(height: 8),
        // Long names shrink a little instead of being cut ("Western Syd…").
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            team.short,
            maxLines: 1,
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
          ),
        ),
      ],
    );
  }
}
