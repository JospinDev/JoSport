import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/router.dart';
import '../../app/theme.dart';
import '../../core/links.dart';
import '../../data/leagues.dart';
import '../../data/models.dart';
import '../../state/providers.dart';
import 'video_card.dart';
import 'youtube_embed.dart';
import '../../core/i18n.dart';

/// YouTube thumbnails: "mq" is a true 16:9 320×180 (fast, no black bars), "maxres" a sharp 1280×720.
String thumb(VideoItem v, String size) => 'https://i.ytimg.com/vi/${v.id}/$size.jpg';

/// The "Tout" page of the Vidéos tab: a big poster carousel, then one rail per theme and per channel.
class VideoShowcase extends ConsumerWidget {
  const VideoShowcase({super.key, required this.videos, required this.header, required this.onChannel});
  final List<VideoItem> videos;

  /// Filters, laid over the poster.
  final Widget header;
  final ValueChanged<String> onChannel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lives = ref.watch(officialLivesProvider);
    final yesterday = ref.watch(yesterdayHighlightsProvider);
    final yesterdayList = yesterday.hasValue ? yesterday.requireValue : const <VideoItem>[];
    final liveList = lives.hasValue
        ? lives.requireValue.where((l) => l.state != LiveStreamState.replay).toList()
        : const <OfficialLive>[];
    final long = videos.where((v) => !v.isShort).toList();
    final full = long.where((v) => v.kind == VideoKind.fullMatch).toList();
    final highlights = long.where((v) => v.kind == VideoKind.highlights).toList();
    final shorts = videos.where((v) => v.isShort).toList();

    // Poster: what is on air, then full matches, then the latest highlights.
    final heroes = <(VideoItem, LiveStreamState?)>[
      for (final l in liveList.where((l) => l.state == LiveStreamState.onAir)) (l.video, l.state),
      for (final v in full.take(3)) (v, null),
      for (final v in highlights) (v, null),
    ].take(6).toList();
    if (heroes.isEmpty) heroes.addAll(long.take(5).map((v) => (v, null)));

    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Stack(
            children: [
              _HeroCarousel(items: heroes, related: long),
              Positioned(left: 0, right: 0, top: 0, child: header),
            ],
          ),
        ),
        if (liveList.isNotEmpty)
          _Rail(
            title: tr('Directs officiels gratuits'),
            icon: Icons.circle,
            iconColor: AppColors.live,
            children: [
              for (final l in liveList)
                _RailCard(video: l.video, liveState: l.state, related: long, subtitle: _liveWhen(l)),
            ],
          ),
        if (yesterdayList.isNotEmpty)
          _Rail(
            title: tr('Résumés des derniers matchs'),
            children: [for (final v in yesterdayList) _RailCard(video: v, related: yesterdayList)],
          ),
        if (full.isNotEmpty)
          _Rail(
            title: tr('Matchs complets'),
            children: [for (final v in full) _RailCard(video: v, related: long)],
          ),
        if (highlights.isNotEmpty)
          _Rail(
            title: tr('Derniers résumés'),
            children: [for (final v in highlights.take(15)) _RailCard(video: v, related: long)],
          ),
        if (shorts.isNotEmpty)
          _Rail(
            title: tr('Shorts'),
            height: 250,
            children: [for (final v in shorts.take(15)) _ShortCard(video: v, related: shorts)],
          ),
        for (final c in officialChannels)
          if (long.where((v) => v.channelId == c.id).length >= 3)
            _Rail(
              title: c.name,
              onMore: () => onChannel(c.id),
              children: [
                for (final v in long.where((v) => v.channelId == c.id).take(12)) _RailCard(video: v, related: long),
              ],
            ),
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(20, 18, 20, 120),
            child: Text(
              tr('Vidéos publiées par les chaînes officielles des ligues et des clubs.'),
              style: TextStyle(color: AppColors.textFaint, fontSize: 12),
            ),
          ),
        ),
      ],
    );
  }

  static String _liveWhen(OfficialLive l) {
    final m = l.match;
    if (l.state == LiveStreamState.onAir) return tr('En direct maintenant');
    if (m == null) return tr('Direct programmé');
    final d = m.date, now = DateTime.now();
    final hm = '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
    final days = DateTime(d.year, d.month, d.day).difference(DateTime(now.year, now.month, now.day)).inDays;
    return switch (days) {
      0 => tr('Aujourd’hui à {0}', [hm]),
      1 => tr('Demain à {0}', [hm]),
      _ => tr('Le {0}/{1} à {2}', [d.day, d.month, hm]),
    };
  }
}

class _HeroCarousel extends StatefulWidget {
  const _HeroCarousel({required this.items, required this.related});
  final List<(VideoItem, LiveStreamState?)> items;
  final List<VideoItem> related;

  @override
  State<_HeroCarousel> createState() => _HeroCarouselState();
}

class _HeroCarouselState extends State<_HeroCarousel> {
  final _page = PageController();
  Timer? _auto;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    _auto = Timer.periodic(const Duration(seconds: 6), (_) {
      if (!_page.hasClients || widget.items.length < 2) return;
      final next = (_index + 1) % widget.items.length;
      _page.animateToPage(next, duration: const Duration(milliseconds: 600), curve: Curves.easeOutCubic);
    });
  }

  @override
  void dispose() {
    _auto?.cancel();
    _page.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height * 0.6;
    if (widget.items.isEmpty) return SizedBox(height: height * 0.4);
    return SizedBox(
      height: height,
      child: Stack(
        children: [
          PageView.builder(
            controller: _page,
            itemCount: widget.items.length,
            onPageChanged: (i) => setState(() => _index = i),
            itemBuilder: (_, i) =>
                _HeroPage(video: widget.items[i].$1, state: widget.items[i].$2, related: widget.related),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 14,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < widget.items.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: i == _index ? 22 : 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: i == _index ? Colors.white : Colors.white38,
                      borderRadius: BorderRadius.circular(4),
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

class _HeroPage extends StatelessWidget {
  const _HeroPage({required this.video, required this.state, required this.related});
  final VideoItem video;
  final LiveStreamState? state;
  final List<VideoItem> related;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return GestureDetector(
      onTap: () => context.openVideo(video, related: related),
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Sharp 1280×720 when the video has one, else the standard thumbnail.
          CachedNetworkImage(
            imageUrl: thumb(video, 'maxresdefault'),
            fit: BoxFit.cover,
            memCacheWidth: (width * dpr * 1.6).round(),
            fadeInDuration: const Duration(milliseconds: 250),
            placeholder: (_, _) => CachedNetworkImage(imageUrl: thumb(video, 'mqdefault'), fit: BoxFit.cover),
            errorWidget: (_, _, _) => CachedNetworkImage(imageUrl: video.thumbnail, fit: BoxFit.cover),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xCC090C12), Color(0x00090C12), Color(0x66090C12), AppColors.bg],
                stops: [0, 0.3, 0.6, 1],
              ),
            ),
          ),
          Positioned(
            left: 20,
            right: 20,
            bottom: 38,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (video.kind == VideoKind.live || video.kind == VideoKind.fullMatch) ...[
                  KindBadge(video: video, liveState: state),
                  const SizedBox(height: 10),
                ],
                Text(
                  video.title,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 26,
                    height: 1.12,
                    fontWeight: FontWeight.w900,
                    shadows: [Shadow(blurRadius: 12, color: Colors.black54)],
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '${video.channel} · ${videoWhen(video, state)}',
                  style: const TextStyle(color: Color(0xFFD5DAE3), fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: Colors.black,
                        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
                        shape: const StadiumBorder(),
                        textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                      ),
                      onPressed: () => context.openVideo(video, related: related),
                      icon: const Icon(Icons.play_arrow_rounded, size: 26),
                      label: Text(tr('Regarder')),
                    ),
                    const SizedBox(width: 12),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.white.withValues(alpha: 0.16),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                        shape: const StadiumBorder(),
                        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                      ),
                      onPressed: () => openUrl(context, video.url),
                      icon: const YoutubeLogo(height: 18),
                      label: const Text('YouTube'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Rail extends StatelessWidget {
  const _Rail({required this.title, required this.children, this.height = 196, this.onMore, this.icon, this.iconColor});
  final String title;
  final List<Widget> children;
  final double height;
  final VoidCallback? onMore;
  final IconData? icon;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    return SliverToBoxAdapter(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 8, 10),
            child: Row(
              children: [
                if (icon != null) ...[Icon(icon, size: 10, color: iconColor), const SizedBox(width: 8)],
                Expanded(
                  child: Text(title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
                ),
                if (onMore != null)
                  TextButton(
                    onPressed: onMore,
                    child: Text(tr('Tout voir'), style: TextStyle(color: AppColors.accent)),
                  ),
              ],
            ),
          ),
          SizedBox(
            height: height,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              itemCount: children.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (_, i) => children[i],
            ),
          ),
        ],
      ),
    );
  }
}

class _RailCard extends StatelessWidget {
  const _RailCard({required this.video, required this.related, this.liveState, this.subtitle});
  final VideoItem video;
  final List<VideoItem> related;
  final LiveStreamState? liveState;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    const width = 250.0;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return GestureDetector(
      onTap: () => context.openVideo(video, related: related),
      child: SizedBox(
        width: width,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    CachedNetworkImage(
                      imageUrl: thumb(video, dpr > 1.5 ? 'hqdefault' : 'mqdefault'),
                      fit: BoxFit.cover,
                      memCacheWidth: (width * dpr).round(),
                      fadeInDuration: const Duration(milliseconds: 150),
                      placeholder: (_, _) => Container(color: AppColors.surface2),
                      errorWidget: (_, _, _) => Container(color: AppColors.surface2),
                    ),
                    if (video.kind == VideoKind.live || video.kind == VideoKind.fullMatch)
                      Positioned(
                        left: 8,
                        top: 8,
                        child: KindBadge(video: video, liveState: liveState),
                      ),
                    if (!video.embeddable) const Positioned(right: 8, bottom: 8, child: YoutubeLogo(height: 18)),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              video.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, height: 1.25),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle ?? '${video.channel} · ${videoWhen(video, liveState)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: AppColors.textDim, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}

class _ShortCard extends StatelessWidget {
  const _ShortCard({required this.video, required this.related});
  final VideoItem video;
  final List<VideoItem> related;

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return GestureDetector(
      onTap: () => context.openVideo(video, related: related),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: SizedBox(
          width: 140,
          child: Stack(
            fit: StackFit.expand,
            children: [
              CachedNetworkImage(
                imageUrl: video.thumbnail,
                fit: BoxFit.cover,
                memCacheHeight: (250 * dpr).round(),
                placeholder: (_, _) => Container(color: AppColors.surface2),
                errorWidget: (_, _, _) => Container(color: AppColors.surface2),
              ),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.transparent, Color(0xDD000000)],
                    stops: [0.5, 1],
                  ),
                ),
              ),
              Positioned(
                left: 10,
                right: 10,
                bottom: 10,
                child: Text(
                  video.title,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, height: 1.2),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
