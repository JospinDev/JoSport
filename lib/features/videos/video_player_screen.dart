import 'package:flutter/material.dart';

import '../../app/router.dart';
import '../../app/theme.dart';
import '../../data/models.dart';
import '../../widgets/common.dart';
import 'video_card.dart';
import 'youtube_embed.dart';
import '../../core/i18n.dart';

/// Plays an official video (or official live) inside the app, with "Regarder sur YouTube" next to it.
class VideoPlayerScreen extends StatelessWidget {
  const VideoPlayerScreen({super.key, required this.video, this.related = const []});
  final VideoItem video;
  final List<VideoItem> related;

  @override
  Widget build(BuildContext context) {
    final v = video;
    final next = related.where((x) => x.id != v.id && !x.isShort).take(12).toList();
    final playerHeight = v.isShort ? MediaQuery.sizeOf(context).height * 0.62 : null;
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            ColoredBox(
              color: Colors.black,
              child: Column(
                children: [
                  SizedBox(
                    height: 48,
                    child: Row(
                      children: [
                        IconButton(
                          onPressed: () => Navigator.of(context).maybePop(),
                          icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 30),
                        ),
                        const Spacer(),
                        if (v.isRecentLive) const LiveBadge(),
                        const SizedBox(width: 14),
                      ],
                    ),
                  ),
                  if (playerHeight != null)
                    SizedBox(
                      height: playerHeight,
                      child: AspectRatio(
                        aspectRatio: 9 / 16,
                        child: YoutubeEmbed(videoId: v.id, watchUrl: v.url, thumbnail: v.thumbnail),
                      ),
                    )
                  else
                    AspectRatio(
                      aspectRatio: 16 / 9,
                      child: YoutubeEmbed(videoId: v.id, watchUrl: v.url, thumbnail: v.thumbnail),
                    ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                children: [
                  _KindChip(video: v),
                  const SizedBox(height: 10),
                  Text(v.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, height: 1.3)),
                  const SizedBox(height: 8),
                  Text(
                    '${v.channel} · ${videoWhen(v, null)}',
                    style: const TextStyle(color: AppColors.textDim, fontWeight: FontWeight.w600),
                  ),
                  if (v.kind == VideoKind.live && v.liveState == LiveStreamState.upcoming) ...[
                    const SizedBox(height: 10),
                    Text(
                      tr(
                        'La chaîne officielle diffusera ce match en direct et gratuitement : le lecteur affiche le compte à rebours. Reviens à l’heure du coup d’envoi.',
                      ),
                      style: TextStyle(color: AppColors.textDim, fontSize: 13, height: 1.35),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Row(children: [YoutubeButton(url: v.url)]),
                  const SizedBox(height: 10),
                  Text(
                    tr(
                      'Lecture via le lecteur officiel YouTube de la chaîne. Si la chaîne l’interdit, ouvre la vidéo dans YouTube.',
                    ),
                    style: TextStyle(color: AppColors.textFaint, fontSize: 12),
                  ),
                  if (next.isNotEmpty) ...[
                    SectionTitle(tr('À suivre'), padding: EdgeInsets.fromLTRB(0, 26, 0, 12)),
                    for (final x in next) ...[
                      VideoRow(
                        video: x,
                        onTap: () => context.replaceVideo(x, related: related),
                      ),
                      const SizedBox(height: 12),
                    ],
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _KindChip extends StatelessWidget {
  const _KindChip({required this.video});
  final VideoItem video;

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (video.kind) {
      VideoKind.live => switch (video.liveState) {
        LiveStreamState.onAir => (tr('DIRECT OFFICIEL'), AppColors.live),
        LiveStreamState.upcoming => (tr('DIRECT PROGRAMMÉ'), scheduledColor),
        LiveStreamState.replay => (tr('REDIFFUSION DU DIRECT'), AppColors.live),
      },
      VideoKind.fullMatch => (tr('MATCH COMPLET'), AppColors.blue),
      VideoKind.highlights => (tr('RÉSUMÉ'), AppColors.accent),
      VideoKind.short => ('SHORT', AppColors.yellow),
      VideoKind.other => (tr('VIDÉO'), AppColors.textDim),
    };
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withValues(alpha: 0.4)),
        ),
        child: Text(
          label,
          style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 0.6),
        ),
      ),
    );
  }
}
