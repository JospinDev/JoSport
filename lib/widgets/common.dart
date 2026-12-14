import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shimmer/shimmer.dart';

import '../app/theme.dart';
import '../data/api.dart';
import '../core/i18n.dart';

class TeamLogo extends StatelessWidget {
  const TeamLogo(this.url, {super.key, this.size = 28});
  final String? url;
  final double size;

  @override
  Widget build(BuildContext context) {
    final fallback = Icon(Icons.shield_outlined, size: size * 0.8, color: AppColors.textFaint);
    if (url == null) {
      return SizedBox.square(
        dimension: size,
        child: Center(child: fallback),
      );
    }
    Widget image(String src, Widget onError) => CachedNetworkImage(
      imageUrl: src,
      width: size,
      height: size,
      fit: BoxFit.contain,
      memCacheWidth: (size * 3).round(),
      fadeInDuration: const Duration(milliseconds: 150),
      placeholder: (_, _) => SizedBox.square(dimension: size),
      errorWidget: (_, _, _) => onError,
    );
    final none = SizedBox.square(
      dimension: size,
      child: Center(child: fallback),
    );
    final dark = darkLogo(url!);
    return dark == null ? image(url!, none) : image(dark, image(url!, none));
  }
}

/// ESPN's dark-mode version of a team logo (Juventus, Spurs… are black otherwise), or null. Not for
/// league logos: they sit on white badges.
String? darkLogo(String url) {
  if (!url.startsWith('https://a.espncdn.com/i/teamlogos/')) return null;
  final dark = url.replaceFirst('/soccer/500/', '/soccer/500-dark/');
  return dark == url ? null : dark;
}

class PlayerAvatar extends StatelessWidget {
  const PlayerAvatar({super.key, required this.url, required this.name, this.size = 44});
  final String? url;
  final String name;
  final double size;

  /// Wikipedia photo lookups, one per player for the app's life.
  static final _wiki = <String, Future<String?>>{};

  @override
  Widget build(BuildContext context) {
    final initials = name.split(' ').where((p) => p.isNotEmpty).take(2).map((p) => p[0].toUpperCase()).join();
    final fallback = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: const BoxDecoration(shape: BoxShape.circle, gradient: AppColors.brandGradient),
      child: Text(
        initials,
        style: TextStyle(fontWeight: FontWeight.w800, fontSize: size * 0.36, color: AppColors.bg),
      ),
    );
    Widget photo(String src, Widget onError) => ClipOval(
      child: Container(
        color: AppColors.surface3,
        width: size,
        height: size,
        child: CachedNetworkImage(
          imageUrl: src,
          fit: BoxFit.cover,
          alignment: Alignment.topCenter,
          memCacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).round(),
          placeholder: (_, _) => const SizedBox(),
          errorWidget: (_, _, _) => onError,
        ),
      ),
    );
    // ESPN has photos of few footballers: Wikipedia's then, else the initials.
    final wiki = FutureBuilder<String?>(
      future: _wiki[name] ??= Api.instance.wikiPhoto(name).catchError((Object _) => null),
      builder: (_, snap) => snap.data == null ? fallback : photo(snap.data!, fallback),
    );
    return url == null ? wiki : photo(url!, wiki);
  }
}

/// Pulsing red dot for live matches.
class LiveDot extends StatefulWidget {
  const LiveDot({super.key, this.size = 7});
  final double size;
  @override
  State<LiveDot> createState() => _LiveDotState();
}

class _LiveDotState extends State<LiveDot> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: Tween(begin: 0.35, end: 1.0).animate(_c),
      child: Container(
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(
          color: AppColors.live,
          shape: BoxShape.circle,
          boxShadow: [BoxShadow(color: AppColors.live.withValues(alpha: 0.6), blurRadius: 6)],
        ),
      ),
    );
  }
}

class LiveBadge extends StatelessWidget {
  const LiveBadge({super.key, this.label = 'DIRECT'});
  final String label;
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.live.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.live.withValues(alpha: 0.5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const LiveDot(size: 6),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
              color: AppColors.live,
              fontWeight: FontWeight.w800,
              fontSize: 11,
              letterSpacing: 0.4,
            ),
          ),
        ],
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.trailing, this.padding = const EdgeInsets.fromLTRB(20, 22, 20, 10)});
  final String title;
  final Widget? trailing;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Row(
        children: [
          Expanded(
            child: Text(
              title.toUpperCase(),
              style: const TextStyle(
                color: AppColors.textDim,
                fontWeight: FontWeight.w800,
                fontSize: 12,
                letterSpacing: 1.1,
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

class ShimmerList extends StatelessWidget {
  const ShimmerList({
    super.key,
    this.count = 6,
    this.itemHeight = 64,
    this.padding = const EdgeInsets.all(16),
    this.shrinkWrap = false,
  });
  final int count;
  final double itemHeight;
  final EdgeInsets padding;

  /// Set inside another scroll view.
  final bool shrinkWrap;

  @override
  Widget build(BuildContext context) {
    return Shimmer.fromColors(
      baseColor: AppColors.surface,
      highlightColor: AppColors.surface3,
      child: ListView.separated(
        padding: shrinkWrap ? EdgeInsets.zero : padding,
        shrinkWrap: shrinkWrap,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: count,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (_, _) => Container(
          height: itemHeight,
          decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(16)),
        ),
      ),
    );
  }
}

class MessageView extends StatelessWidget {
  const MessageView({super.key, required this.icon, required this.title, this.message, this.action, this.onAction});
  final IconData icon;
  final String title;
  final String? message;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: AppColors.surface2,
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.border),
              ),
              child: Icon(icon, size: 34, color: AppColors.textDim),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
            if (message != null) ...[
              const SizedBox(height: 6),
              Text(
                message!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.textDim),
              ),
            ],
            if (action != null) ...[
              const SizedBox(height: 18),
              FilledButton.tonal(onPressed: onAction, child: Text(action!)),
            ],
          ],
        ),
      ),
    );
  }
}

/// Renders an AsyncValue with consistent loading / error states.
class AsyncView<T> extends StatelessWidget {
  const AsyncView({super.key, required this.value, required this.data, this.onRetry, this.loading});
  final AsyncValue<T> value;
  final Widget Function(T data) data;
  final VoidCallback? onRetry;
  final Widget? loading;

  @override
  Widget build(BuildContext context) {
    return value.when(
      skipLoadingOnRefresh: true,
      skipLoadingOnReload: true,
      data: data,
      loading: () => loading ?? const ShimmerList(),
      error: (e, _) => MessageView(
        icon: Icons.wifi_off_rounded,
        title: tr('Oups, chargement impossible'),
        message: e.toString(),
        action: onRetry == null ? null : tr('Réessayer'),
        onAction: onRetry,
      ),
    );
  }
}

class Pill extends StatelessWidget {
  const Pill({super.key, required this.label, required this.selected, required this.onTap, this.icon, this.color});
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Widget? icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? AppColors.accent;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? c.withValues(alpha: 0.15) : AppColors.surface,
          borderRadius: BorderRadius.circular(30),
          border: Border.all(color: selected ? c.withValues(alpha: 0.7) : AppColors.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[icon!, const SizedBox(width: 6)],
            Text(
              label,
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: selected ? c : AppColors.textDim),
            ),
          ],
        ),
      ),
    );
  }
}

Color? hexColor(String? hex) {
  if (hex == null) return null;
  final h = hex.replaceAll('#', '');
  if (h.length != 6) return null;
  final v = int.tryParse(h, radix: 16);
  return v == null ? null : Color(0xFF000000 | v);
}

/// Team colors are sometimes almost black/white: keep them readable on a dark UI.
Color teamTint(String? hex, Color fallback) {
  final c = hexColor(hex);
  if (c == null) return fallback;
  final lum = c.computeLuminance();
  if (lum < 0.03) return fallback;
  return c;
}
