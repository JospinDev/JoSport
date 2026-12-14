import 'package:flutter/material.dart';

import '../../app/router.dart';
import '../../app/theme.dart';
import '../../data/formation.dart';
import '../../data/models.dart';
import '../../widgets/common.dart';
import 'match_tabs.dart';
import '../../core/i18n.dart';

class LineupView extends StatelessWidget {
  const LineupView({super.key, required this.detail});
  final MatchDetail detail;

  @override
  Widget build(BuildContext context) {
    final m = detail.match;
    final home = detail.lineups.isNotEmpty ? detail.lineups[0] : null;
    final away = detail.lineups.length > 1 ? detail.lineups[1] : null;
    final homeC = teamTint(m.home.team.color, AppColors.blue);
    var awayC = teamTint(m.away.team.color, Colors.white);
    if ((homeC.r - awayC.r).abs() + (homeC.g - awayC.g).abs() + (homeC.b - awayC.b).abs() < 0.35) {
      awayC = Colors.white;
    }
    final homeLines = home == null ? <List<LineupPlayer>>[] : formationLines(home);
    final awayLines = away == null ? <List<LineupPlayer>>[] : formationLines(away);
    final canDraw = homeLines.isNotEmpty && awayLines.isNotEmpty;

    return TabScroll(
      name: 'lineups',
      children: [
        if (canDraw) ...[
          _FormationLabel(lineup: home!, logo: m.home.team.logo),
          const SizedBox(height: 8),
          _Pitch(homeLines: homeLines, awayLines: awayLines, homeColor: homeC, awayColor: awayC),
          const SizedBox(height: 8),
          _FormationLabel(lineup: away!, logo: m.away.team.logo),
        ],
        for (final (lu, logo) in [(home, m.home.team.logo), (away, m.away.team.logo)])
          if (lu != null) ...[
            SectionTitle(
              canDraw ? tr('Remplaçants · {0}', [lu.team.name]) : tr('Composition · {0}', [lu.team.name]),
              padding: const EdgeInsets.fromLTRB(4, 22, 4, 10),
            ),
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (final p in canDraw ? lu.subs : [...lu.starters, ...lu.subs])
                    _PlayerRow(player: p, teamLogo: logo),
                ],
              ),
            ),
          ],
      ],
    );
  }
}

class _FormationLabel extends StatelessWidget {
  const _FormationLabel({required this.lineup, this.logo});
  final Lineup lineup;
  final String? logo;
  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        TeamLogo(logo, size: 24),
        const SizedBox(width: 10),
        Expanded(
          child: Text(lineup.team.name, style: const TextStyle(fontWeight: FontWeight.w800)),
        ),
        if (lineup.formation != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(color: AppColors.surface2, borderRadius: BorderRadius.circular(20)),
            child: Text(lineup.formation!, style: scoreStyle(13)),
          ),
      ],
    );
  }
}

class _Pitch extends StatelessWidget {
  const _Pitch({required this.homeLines, required this.awayLines, required this.homeColor, required this.awayColor});
  final List<List<LineupPlayer>> homeLines;
  final List<List<LineupPlayer>> awayLines;
  final Color homeColor;
  final Color awayColor;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 0.62,
      child: LayoutBuilder(
        builder: (context, c) {
          final w = c.maxWidth, h = c.maxHeight;
          final markers = <Widget>[];
          void place(List<List<LineupPlayer>> lines, bool top, Color color) {
            final n = lines.length;
            for (var li = 0; li < n; li++) {
              // From own goal (0.055) to just before halfway (0.44).
              final t = n == 1 ? 0.0 : li / (n - 1);
              final yFrac = 0.055 + t * 0.385;
              final y = (top ? yFrac : 1 - yFrac) * h;
              final line = lines[li];
              for (var pi = 0; pi < line.length; pi++) {
                // Lines are ordered right→left from the player's view; the top team faces down,
                // so its right side is on the viewer's left.
                final idx = top ? pi : line.length - 1 - pi;
                final x = (0.08 + 0.84 * (idx + 0.5) / line.length) * w;
                markers.add(
                  Positioned(
                    left: x - 40,
                    top: y - 22,
                    width: 80,
                    child: _PlayerMarker(player: line[pi], color: color),
                  ),
                );
              }
            }
          }

          place(homeLines, true, homeColor);
          place(awayLines, false, awayColor);
          return ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: CustomPaint(
              painter: _PitchPainter(),
              child: Stack(children: markers),
            ),
          );
        },
      ),
    );
  }
}

class _PlayerMarker extends StatelessWidget {
  const _PlayerMarker({required this.player, required this.color});
  final LineupPlayer player;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final textColor = color.computeLuminance() > 0.5 ? Colors.black : Colors.white;
    final name = player.shortName.contains('. ') ? player.shortName.split('. ').last : player.shortName;
    return GestureDetector(
      onTap: () => context.openPlayer(player.id),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white.withValues(alpha: 0.85), width: 1.5),
                  boxShadow: const [BoxShadow(color: Colors.black45, blurRadius: 6, offset: Offset(0, 2))],
                ),
                child: Text(
                  player.jersey ?? '',
                  style: TextStyle(color: textColor, fontWeight: FontWeight.w900, fontSize: 12),
                ),
              ),
              if (player.goals > 0)
                Positioned(
                  right: -8,
                  top: -5,
                  child: Container(
                    padding: const EdgeInsets.all(1.5),
                    decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.sports_soccer, size: 11, color: Colors.black),
                        if (player.goals > 1)
                          Text(
                            '${player.goals}',
                            style: const TextStyle(color: Colors.black, fontSize: 8, fontWeight: FontWeight.w900),
                          ),
                      ],
                    ),
                  ),
                ),
              if (player.yellow > 0 || player.red > 0)
                Positioned(
                  left: -5,
                  top: -4,
                  child: Container(
                    width: 8,
                    height: 11,
                    decoration: BoxDecoration(
                      color: player.red > 0 ? AppColors.red : AppColors.yellow,
                      borderRadius: BorderRadius.circular(1.5),
                    ),
                  ),
                ),
              if (player.subbedOut)
                const Positioned(
                  right: -7,
                  bottom: -4,
                  child: Icon(Icons.arrow_circle_down_rounded, size: 14, color: AppColors.loss),
                ),
            ],
          ),
          const SizedBox(height: 3),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }
}

class _PitchPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    const stripes = 12;
    for (var k = 0; k < stripes; k++) {
      canvas.drawRect(
        Rect.fromLTWH(0, h * k / stripes, w, h / stripes + 1),
        Paint()..color = k.isEven ? const Color(0xFF0F3D28) : const Color(0xFF12472F),
      );
    }
    final line = Paint()
      ..color = Colors.white.withValues(alpha: 0.28)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    const m = 10.0;
    canvas.drawRect(Rect.fromLTRB(m, m, w - m, h - m), line);
    canvas.drawLine(Offset(m, h / 2), Offset(w - m, h / 2), line);
    canvas.drawCircle(Offset(w / 2, h / 2), w * 0.14, line);
    canvas.drawCircle(Offset(w / 2, h / 2), 2.5, line..style = PaintingStyle.fill);
    line.style = PaintingStyle.stroke;
    for (final top in [true, false]) {
      final boxW = w * 0.56, boxH = h * 0.13;
      final smallW = w * 0.28, smallH = h * 0.05;
      final y0 = top ? m : h - m;
      final dir = top ? 1 : -1;
      canvas.drawRect(Rect.fromPoints(Offset((w - boxW) / 2, y0), Offset((w + boxW) / 2, y0 + dir * boxH)), line);
      canvas.drawRect(Rect.fromPoints(Offset((w - smallW) / 2, y0), Offset((w + smallW) / 2, y0 + dir * smallH)), line);
      canvas.drawArc(
        Rect.fromCircle(center: Offset(w / 2, y0 + dir * boxH * 0.72), radius: w * 0.11),
        top ? 0.6 : 3.14159 + 0.6,
        3.14159 - 1.2,
        false,
        line,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _PlayerRow extends StatelessWidget {
  const _PlayerRow({required this.player, this.teamLogo});
  final LineupPlayer player;
  final String? teamLogo;
  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: () => context.openPlayer(player.id),
      leading: Container(
        width: 34,
        height: 34,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: AppColors.surface2, borderRadius: BorderRadius.circular(10)),
        child: Text(player.jersey ?? '-', style: scoreStyle(14)),
      ),
      title: Text(player.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
      subtitle: player.position != null && player.position != 'SUB'
          ? Text(player.position!, style: const TextStyle(color: AppColors.textDim, fontSize: 12))
          : null,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (player.goals > 0) ...[
            const Icon(Icons.sports_soccer, size: 16, color: AppColors.accent),
            if (player.goals > 1) Text(' ${player.goals}', style: const TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(width: 8),
          ],
          if (player.yellow > 0 || player.red > 0) ...[
            Container(
              width: 10,
              height: 14,
              decoration: BoxDecoration(
                color: player.red > 0 ? AppColors.red : AppColors.yellow,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 8),
          ],
          if (player.subbedIn) const Icon(Icons.arrow_circle_up_rounded, size: 20, color: AppColors.win),
          if (player.subbedOut) const Icon(Icons.arrow_circle_down_rounded, size: 20, color: AppColors.loss),
        ],
      ),
    );
  }
}
