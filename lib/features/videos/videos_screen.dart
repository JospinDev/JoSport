import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/router.dart';
import '../../app/theme.dart';
import '../../data/leagues.dart';
import '../../data/models.dart';
import '../../state/providers.dart';
import '../../widgets/common.dart';
import 'video_card.dart';
import 'video_showcase.dart';
import '../../core/i18n.dart';

enum _Filter { all, live, full, highlights, shorts }

const _filterLabels = {
  _Filter.all: 'Tout',
  _Filter.live: 'Directs',
  _Filter.full: 'Matchs complets',
  _Filter.highlights: 'Résumés',
  _Filter.shorts: 'Shorts',
};

class VideosScreen extends ConsumerStatefulWidget {
  const VideosScreen({super.key});
  @override
  ConsumerState<VideosScreen> createState() => _VideosScreenState();
}

class _VideosScreenState extends ConsumerState<VideosScreen> {
  String? _channel;
  _Filter _filter = _Filter.all;

  bool _keep(VideoItem v) => switch (_filter) {
    _Filter.all => !v.isShort,
    _Filter.live => v.kind == VideoKind.live,
    _Filter.full => v.kind == VideoKind.fullMatch,
    _Filter.highlights => v.kind == VideoKind.highlights,
    _Filter.shorts => v.isShort,
  };

  Widget _filters() => SizedBox(
    height: 46,
    child: ListView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
      children: [
        for (final f in _Filter.values) ...[
          Pill(label: _filterLabels[f]!, selected: _filter == f, onTap: () => setState(() => _filter = f)),
          const SizedBox(width: 8),
        ],
      ],
    ),
  );

  /// "Tout", every channel: the poster and the rails.
  Widget _showcase() {
    final async = ref.watch(videosProvider(null));
    final top = MediaQuery.paddingOf(context).top;
    final header = Padding(
      padding: EdgeInsets.only(top: top + 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(20, 4, 20, 8),
            child: Text(
              tr('Vidéos'),
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w900,
                shadows: [Shadow(blurRadius: 10, color: Colors.black54)],
              ),
            ),
          ),
          _filters(),
        ],
      ),
    );
    return Scaffold(
      body: RefreshIndicator(
        color: AppColors.accent,
        edgeOffset: top,
        onRefresh: () {
          ref.invalidate(officialLivesProvider);
          return ref.refresh(videosProvider(null).future);
        },
        child: AsyncView(
          value: async,
          onRetry: () => ref.invalidate(videosProvider(null)),
          loading: ListView(children: [header, const ShimmerList(count: 3, itemHeight: 200, shrinkWrap: true)]),
          data: (all) => VideoShowcase(videos: all, header: header, onChannel: (id) => setState(() => _channel = id)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_filter == _Filter.all && _channel == null) return _showcase();
    final async = ref.watch(videosProvider(_channel));
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Vidéos')),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(100),
          child: Column(
            children: [
              _filters(),
              SizedBox(
                height: 50,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                  children: [
                    _ChannelChip(
                      label: tr('Toutes les chaînes'),
                      selected: _channel == null,
                      onTap: () => setState(() => _channel = null),
                    ),
                    for (final c in officialChannels)
                      _ChannelChip(
                        label: c.name,
                        selected: _channel == c.id,
                        onTap: () => setState(() => _channel = c.id),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      body: RefreshIndicator(
        color: AppColors.accent,
        onRefresh: () => ref.refresh(videosProvider(_channel).future),
        child: AsyncView(
          value: async,
          onRetry: () => ref.invalidate(videosProvider(_channel)),
          loading: const ShimmerList(count: 4, itemHeight: 230),
          data: (all) {
            final list = all.where(_keep).toList();
            if (list.isEmpty) {
              return ListView(
                children: [
                  const SizedBox(height: 100),
                  MessageView(
                    icon: Icons.videocam_off_outlined,
                    title: _filter == _Filter.live
                        ? tr('Aucun direct officiel en ce moment')
                        : tr('Aucune vidéo pour le moment'),
                    message: _filter == _Filter.live
                        ? tr('Les directs des chaînes officielles apparaissent ici dès qu’ils sont publiés.')
                        : null,
                  ),
                ],
              );
            }
            final hero = list.first;
            final rest = list.skip(1).toList();
            return ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              itemCount: rest.length + 2,
              separatorBuilder: (_, k) => SizedBox(height: k == 0 ? 22 : 14),
              itemBuilder: (_, k) {
                if (k == 0) return VideoCard(video: hero, related: list);
                if (k == 1) {
                  return Text(
                    tr('Contenus publiés par les chaînes officielles. Lecture directement dans l’app.'),
                    style: TextStyle(color: AppColors.textDim, fontSize: 12.5),
                  );
                }
                final v = rest[k - 2];
                return VideoRow(
                  video: v,
                  onTap: () => context.openVideo(v, related: list),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _ChannelChip extends StatelessWidget {
  const _ChannelChip({required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? AppColors.text : Colors.transparent,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: selected ? AppColors.text : AppColors.border),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? AppColors.bg : AppColors.textDim,
              fontWeight: FontWeight.w700,
              fontSize: 12.5,
            ),
          ),
        ),
      ),
    );
  }
}
