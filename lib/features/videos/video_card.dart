import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../app/router.dart';
import '../../app/theme.dart';
import '../../data/models.dart';
import 'youtube_embed.dart';
import '../../core/i18n.dart';

String timeAgo(DateTime d) {
  final diff = DateTime.now().difference(d);
  if (diff.inMinutes < 1) return tr('à l\'instant');
  if (diff.inMinutes < 60) return tr('il y a {0} min', [diff.inMinutes]);
  if (diff.inHours < 24) return tr('il y a {0} h', [diff.inHours]);
  if (diff.inDays < 30) return tr('il y a {0} j', [diff.inDays]);
  return tr('il y a {0} mois', [diff.inDays ~/ 30]);
}

/// "il y a 3 h", or "direct programmé" for a live announced in advance (its date is the announcement).
String videoWhen(VideoItem v, LiveStreamState? state) =>
    v.kind == VideoKind.live && (state ?? v.liveState) == LiveStreamState.upcoming
    ? tr('direct programmé')
    : timeAgo(v.published);

class VideoCard extends StatelessWidget {
  const VideoCard({super.key, required this.video, this.compact = false, this.related = const []});
  final VideoItem video;
  final bool compact;

  /// Videos offered under the player ("À suivre").
  final List<VideoItem> related;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => context.openVideo(video, related: related),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: AspectRatio(
              aspectRatio: 16 / 9,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CachedNetworkImage(
                    imageUrl: video.thumbnail,
                    fit: BoxFit.cover,
                    placeholder: (_, _) => Container(color: AppColors.surface2),
                    errorWidget: (_, _, _) => Container(color: AppColors.surface2),
                  ),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.transparent, Color(0xAA000000)],
                        stops: [0.55, 1],
                      ),
                    ),
                  ),
                  Center(
                    // Played in the app: round play button. Only on YouTube: the YouTube mark.
                    child: video.embeddable
                        ? Container(
                            width: compact ? 40 : 52,
                            height: compact ? 40 : 52,
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.45),
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white.withValues(alpha: 0.8), width: 1.5),
                            ),
                            child: Icon(Icons.play_arrow_rounded, color: Colors.white, size: compact ? 26 : 34),
                          )
                        : YoutubeLogo(height: compact ? 28 : 36),
                  ),
                  if (video.kind == VideoKind.live || video.kind == VideoKind.fullMatch)
                    Positioned(left: 10, top: 10, child: KindBadge(video: video)),
                  Positioned(
                    left: 10,
                    bottom: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(8)),
                      child: Text(
                        video.channel,
                        style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            video.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: compact ? 13 : 14.5, height: 1.3),
          ),
          const SizedBox(height: 3),
          Text(videoWhen(video, null), style: const TextStyle(color: AppColors.textDim, fontSize: 12)),
        ],
      ),
    );
  }
}

/// Colour of scheduled official lives.
const scheduledColor = Color(0xFF7B5CFF);

/// Small label over thumbnails: red "DIRECT", violet "PROGRAMMÉ", dark red "REDIFFUSION", blue "MATCH COMPLET".
class KindBadge extends StatelessWidget {
  const KindBadge({super.key, required this.video, this.liveState});
  final VideoItem video;

  /// Known from the fixture (see [OfficialLive]); otherwise guessed from the video.
  final LiveStreamState? liveState;

  @override
  Widget build(BuildContext context) {
    final live = video.kind == VideoKind.live;
    final state = liveState ?? video.liveState;
    final onAir = live && state == LiveStreamState.onAir;
    final (label, color) = !live
        ? (tr('MATCH COMPLET'), AppColors.blue)
        : switch (state) {
            LiveStreamState.onAir => ('DIRECT', AppColors.live),
            LiveStreamState.upcoming => (tr('PROGRAMMÉ'), scheduledColor),
            LiveStreamState.replay => ('REDIFFUSION', const Color(0xFF8A2232)),
          };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(6)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (onAir) ...[const Icon(Icons.circle, size: 7, color: Colors.white), const SizedBox(width: 4)],
          if (live && state == LiveStreamState.upcoming) ...[
            const Icon(Icons.schedule_rounded, size: 10, color: Colors.white),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 0.5),
          ),
        ],
      ),
    );
  }
}

/// Compact row: thumbnail on the left, title and channel on the right.
class VideoRow extends StatelessWidget {
  const VideoRow({super.key, required this.video, required this.onTap, this.liveState, this.subtitle});
  final VideoItem video;
  final VoidCallback onTap;
  final LiveStreamState? liveState;

  /// Replaces "channel · time ago" (e.g. the kick-off time of a scheduled live).
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              width: 150,
              height: 84,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CachedNetworkImage(
                    imageUrl: video.thumbnail,
                    fit: BoxFit.cover,
                    placeholder: (_, _) => Container(color: AppColors.surface2),
                    errorWidget: (_, _, _) => Container(color: AppColors.surface2),
                  ),
                  if (video.kind == VideoKind.live || video.kind == VideoKind.fullMatch)
                    Positioned(
                      left: 6,
                      top: 6,
                      child: KindBadge(video: video, liveState: liveState),
                    ),
                  if (!video.embeddable) const Positioned(right: 6, bottom: 6, child: YoutubeLogo(height: 16)),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  video.title,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, height: 1.3),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle ?? '${video.channel} · ${videoWhen(video, liveState)}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: AppColors.textDim, fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
