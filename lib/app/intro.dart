import 'package:flutter/material.dart';

import 'theme.dart';

/// The JoSport mark: a green "J" cradling a football.
class LogoMark extends StatelessWidget {
  const LogoMark({super.key, this.size = 40});
  final double size;

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/brand/logo_mark.png',
    width: size,
    height: size,
    filterQuality: FilterQuality.medium,
    fit: BoxFit.contain,
    cacheWidth: (size * MediaQuery.devicePixelRatioOf(context) * 1.6).round(),
  );
}

/// Opening animation over the first screen: the mark grows in, the name appears, then it all fades away
/// while the home screen (already loading underneath) shows.
class IntroOverlay extends StatefulWidget {
  const IntroOverlay({super.key, required this.child});
  final Widget child;

  @override
  State<IntroOverlay> createState() => _IntroOverlayState();
}

class _IntroOverlayState extends State<IntroOverlay> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))
    ..forward().whenComplete(() {
      _shown = true;
      if (mounted) setState(() => _done = true);
    });

  /// Once per launch: not again when the app is rebuilt (language change).
  static bool _shown = false;
  bool _done = _shown;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_done) return widget.child;
    // Continues Android's launch screen (same mark, same place), then lifts away.
    final pop = CurvedAnimation(
      parent: _c,
      curve: const Interval(0, 0.45, curve: Curves.easeOutBack),
    );
    final out = CurvedAnimation(
      parent: _c,
      curve: const Interval(0.55, 1, curve: Curves.easeInCubic),
    );
    return Stack(
      children: [
        widget.child,
        AnimatedBuilder(
          animation: _c,
          builder: (context, _) => IgnorePointer(
            ignoring: out.value > 0.3,
            child: Opacity(
              opacity: 1 - out.value,
              child: ColoredBox(
                color: AppColors.bg,
                child: Center(
                  child: Transform.scale(
                    scale: (0.92 + 0.08 * pop.value) * (1 + 0.6 * out.value),
                    child: const LogoMark(size: 120),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
