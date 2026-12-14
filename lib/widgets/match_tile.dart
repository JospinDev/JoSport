import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../app/router.dart';
import '../app/theme.dart';
import '../data/leagues.dart';
import '../data/models.dart';
import 'common.dart';
import '../core/i18n.dart';

final _time = DateFormat.Hm();
DateFormat get _shortDate => DateFormat(tr('d MMM'), Lang.date);

class MatchStatus extends StatelessWidget {
  const MatchStatus(this.match, {super.key, this.showDate = false});
  final MatchSummary match;
  final bool showDate;

  @override
  Widget build(BuildContext context) {
    if (match.isCancelled) {
      return Text(
        match.statusLabel,
        textAlign: TextAlign.center,
        style: const TextStyle(color: Color(0xFFFFA23F), fontWeight: FontWeight.w700, fontSize: 11),
      );
    }
    switch (match.state) {
      case MatchState.live:
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              match.statusLabel,
              style: const TextStyle(color: AppColors.live, fontWeight: FontWeight.w800, fontSize: 13),
            ),
            const SizedBox(height: 4),
            const LiveDot(size: 5),
          ],
        );
      case MatchState.post:
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (showDate)
              Text(
                _shortDate.format(match.date),
                style: const TextStyle(color: AppColors.textDim, fontSize: 11, fontWeight: FontWeight.w600),
              ),
            Text(
              match.statusLabel,
              style: const TextStyle(color: AppColors.textFaint, fontWeight: FontWeight.w800, fontSize: 12),
            ),
          ],
        );
      case MatchState.pre:
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (showDate)
              Text(
                _shortDate.format(match.date),
                style: const TextStyle(color: AppColors.textDim, fontSize: 11, fontWeight: FontWeight.w600),
              ),
            Text(
              _time.format(match.date),
              style: const TextStyle(color: AppColors.text, fontWeight: FontWeight.w700, fontSize: 13),
            ),
          ],
        );
    }
  }
}

/// One match, as a row: home team, then the time (or the score) between the two logos, then away team.
class MatchTile extends StatelessWidget {
  const MatchTile(this.match, {super.key, this.showDate = false, this.showLeague = false, this.highlightTeamId});
  final MatchSummary match;
  final bool showDate;
  final bool showLeague;
  final String? highlightTeamId;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => context.openMatch(match),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        child: Column(
          children: [
            if (showLeague && match.leagueName != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  match.leagueName!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: AppColors.textFaint, fontSize: 11, fontWeight: FontWeight.w700),
                ),
              ),
            Row(
              children: [
                Expanded(
                  child: _TeamName(match: match, side: match.home, other: match.away, red: match.homeRed, home: true),
                ),
                const SizedBox(width: 10),
                TeamLogo(match.home.team.logo, size: 26),
                SizedBox(
                  width: 78,
                  child: _Center(match: match, showDate: showDate),
                ),
                TeamLogo(match.away.team.logo, size: 26),
                const SizedBox(width: 10),
                Expanded(
                  child: _TeamName(match: match, side: match.away, other: match.home, red: match.awayRed, home: false),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _TeamName extends StatelessWidget {
  const _TeamName({
    required this.match,
    required this.side,
    required this.other,
    required this.red,
    required this.home,
  });
  final MatchSummary match;
  final MatchSide side, other;
  final int red;
  final bool home;

  @override
  Widget build(BuildContext context) {
    final post = match.state == MatchState.post;
    final lost = post && other.winner && !side.winner;
    final cards = [
      for (var k = 0; k < red; k++)
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 3),
          width: 7,
          height: 10,
          decoration: BoxDecoration(color: AppColors.red, borderRadius: BorderRadius.circular(2)),
        ),
    ];
    final name = Flexible(
      child: Text(
        side.team.short,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        textAlign: home ? TextAlign.right : TextAlign.left,
        style: TextStyle(
          color: lost ? AppColors.textDim : AppColors.text,
          fontWeight: side.winner || !post ? FontWeight.w700 : FontWeight.w600,
          fontSize: 14,
          height: 1.15,
        ),
      ),
    );
    return Row(
      mainAxisAlignment: home ? MainAxisAlignment.end : MainAxisAlignment.start,
      children: home ? [...cards, name] : [name, ...cards],
    );
  }
}

/// Time and date before kick-off, score and minute during the match, score and "FIN" after.
class _Center extends StatelessWidget {
  const _Center({required this.match, required this.showDate});
  final MatchSummary match;
  final bool showDate;

  @override
  Widget build(BuildContext context) {
    const small = TextStyle(color: AppColors.textDim, fontSize: 11, fontWeight: FontWeight.w600);
    if (match.isCancelled) {
      return Text(
        match.statusLabel,
        textAlign: TextAlign.center,
        style: const TextStyle(color: Color(0xFFFFA23F), fontWeight: FontWeight.w800, fontSize: 12),
      );
    }
    if (match.state == MatchState.pre) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(_time.format(match.date), style: scoreStyle(16, color: AppColors.accent)),
          const SizedBox(height: 2),
          Text(_shortDate.format(match.date), style: small),
        ],
      );
    }
    final pens = match.home.shootout != null && match.statusName.contains('PEN')
        ? '(${match.home.shootout}-${match.away.shootout}) '
        : '';
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '${match.home.score ?? '-'} - ${match.away.score ?? '-'}',
          style: scoreStyle(18, color: match.isLive ? AppColors.live : AppColors.text),
        ),
        const SizedBox(height: 3),
        if (match.isLive)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.live.withValues(alpha: 0.6)),
            ),
            child: Text(
              match.statusLabel,
              style: const TextStyle(color: AppColors.live, fontSize: 10.5, fontWeight: FontWeight.w800),
            ),
          )
        else
          Text(showDate ? '$pens${_shortDate.format(match.date)}' : '$pens${match.statusLabel}', style: small),
      ],
    );
  }
}

/// Card with a competition header followed by its matches.
class LeagueMatchesCard extends StatelessWidget {
  const LeagueMatchesCard({super.key, required this.title, required this.matches, this.logo, this.slug, this.subtitle});
  final String title;
  final String? subtitle;
  final String? logo;
  final String? slug;
  final List<MatchSummary> matches;

  @override
  Widget build(BuildContext context) {
    final liveCount = matches.where((x) => x.isLive).length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            InkWell(
              onTap: slug == null ? null : () => context.openLeague(slug!),
              child: Container(
                color: AppColors.surface2,
                padding: const EdgeInsets.fromLTRB(14, 11, 10, 11),
                child: Row(
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.92),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: logo == null
                          ? const Icon(Icons.emoji_events, size: 18, color: AppColors.bg)
                          : TeamLogo(logo, size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
                          ),
                          if (subtitle != null)
                            Text(
                              subtitle!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppColors.textDim,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (liveCount > 0) ...[LiveBadge(label: '$liveCount LIVE'), const SizedBox(width: 6)],
                    if (slug != null) const Icon(Icons.chevron_right_rounded, color: AppColors.textDim),
                  ],
                ),
              ),
            ),
            for (var k = 0; k < matches.length; k++) ...[
              if (k > 0) const Divider(indent: 14, endIndent: 14),
              MatchTile(matches[k]),
            ],
          ],
        ),
      ),
    );
  }
}

/// Big card of the "featured" carousel.
class FeaturedMatchCard extends StatelessWidget {
  const FeaturedMatchCard(this.match, {super.key});
  final MatchSummary match;

  @override
  Widget build(BuildContext context) {
    final league = leagueBySlug(match.leagueSlug);
    return GestureDetector(
      onTap: () => context.openMatch(match),
      child: Container(
        width: 290,
        margin: const EdgeInsets.only(right: 12),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: AppColors.border),
        ),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                if (league?.logo != null) ...[
                  Container(
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.94),
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: TeamLogo(league!.logo, size: 14),
                  ),
                  const SizedBox(width: 7),
                ],
                Expanded(
                  child: Text(
                    match.leagueName ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: AppColors.textDim, fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ),
                if (match.isLive)
                  const LiveBadge()
                else
                  Text(
                    match.state == MatchState.pre ? _shortDate.format(match.date) : match.statusLabel,
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
                  ),
              ],
            ),
            const Spacer(),
            Row(
              children: [
                Expanded(child: _FeaturedTeam(match.home.team)),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      match.hasScore ? '${match.home.score} : ${match.away.score}' : _time.format(match.date),
                      style: scoreStyle(
                        match.hasScore ? 28 : 22,
                        color: match.hasScore ? AppColors.text : AppColors.accent,
                      ),
                    ),
                    if (match.isLive) ...[
                      const SizedBox(height: 6),
                      Text(
                        match.statusLabel,
                        style: const TextStyle(color: AppColors.live, fontWeight: FontWeight.w800, fontSize: 12),
                      ),
                    ],
                  ],
                ),
                Expanded(child: _FeaturedTeam(match.away.team)),
              ],
            ),
            const Spacer(),
          ],
        ),
      ),
    );
  }
}

class _FeaturedTeam extends StatelessWidget {
  const _FeaturedTeam(this.team);
  final TeamRef team;
  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 56,
          height: 56,
          padding: const EdgeInsets.all(9),
          decoration: const BoxDecoration(color: AppColors.surface3, shape: BoxShape.circle),
          child: TeamLogo(team.logo, size: 38),
        ),
        const SizedBox(height: 8),
        Text(
          team.short,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
        ),
      ],
    );
  }
}
