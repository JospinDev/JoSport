import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../state/providers.dart';
import 'theme.dart';
import '../core/i18n.dart';

class _Tab {
  const _Tab(this.icon, this.selectedIcon, this._label);
  final IconData icon;
  final IconData selectedIcon;
  final String _label;
  String get label => tr(_label);
}

const _tabs = [
  _Tab(Icons.sports_soccer_outlined, Icons.sports_soccer, 'Matchs'),
  _Tab(Icons.sensors_outlined, Icons.sensors, 'Direct'),
  _Tab(Icons.insights_outlined, Icons.insights_rounded, 'Pronos'),
  _Tab(Icons.play_circle_outline, Icons.play_circle, 'Vidéos'),
  _Tab(Icons.emoji_events_outlined, Icons.emoji_events, 'Ligues'),
  _Tab(Icons.star_outline_rounded, Icons.star_rounded, 'Favoris'),
];

class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.shell});
  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(matchesOfDayProvider(dayOnly(DateTime.now())));
    final liveCount = today.hasValue ? today.requireValue.where((m) => m.isLive).length : 0;

    // Android back on another tab returns to "Matchs" instead of closing the app.
    return PopScope(
      canPop: shell.currentIndex == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) shell.goBranch(0);
      },
      child: Scaffold(
        body: shell,
        bottomNavigationBar: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
            child: Container(
              height: 64,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(26),
                border: Border.all(color: AppColors.border),
                boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 24, offset: Offset(0, 8))],
              ),
              child: Row(
                children: [
                  for (var i = 0; i < _tabs.length; i++)
                    Expanded(
                      flex: i == shell.currentIndex ? 2 : 1,
                      child: _NavItem(
                        tab: _tabs[i],
                        selected: i == shell.currentIndex,
                        badge: i == 1 && liveCount > 0,
                        onTap: () => shell.goBranch(i, initialLocation: i == shell.currentIndex),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({required this.tab, required this.selected, required this.badge, required this.onTap});
  final _Tab tab;
  final bool selected;
  final bool badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final icon = Stack(
      clipBehavior: Clip.none,
      children: [
        Icon(selected ? tab.selectedIcon : tab.icon, size: 24, color: selected ? AppColors.bg : AppColors.textDim),
        if (badge) const Positioned(right: -3, top: -2, child: _PulseDot()),
      ],
    );
    return Semantics(
      button: true,
      selected: selected,
      label: tab.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Center(
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            height: 44,
            padding: EdgeInsets.symmetric(horizontal: selected ? 14 : 0),
            decoration: BoxDecoration(
              gradient: selected ? AppColors.brandGradient : null,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                icon,
                if (selected) ...[
                  const SizedBox(width: 7),
                  Flexible(
                    child: Text(
                      tab.label,
                      maxLines: 1,
                      overflow: TextOverflow.fade,
                      softWrap: false,
                      style: const TextStyle(color: AppColors.bg, fontWeight: FontWeight.w800, fontSize: 13.5),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PulseDot extends StatefulWidget {
  const _PulseDot();
  @override
  State<_PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<_PulseDot> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))
    ..repeat(reverse: true);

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
        width: 9,
        height: 9,
        decoration: BoxDecoration(
          color: AppColors.live,
          shape: BoxShape.circle,
          border: Border.all(color: AppColors.surface, width: 1.5),
        ),
      ),
    );
  }
}
