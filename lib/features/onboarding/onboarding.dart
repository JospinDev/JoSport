import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/intro.dart';
import '../../app/theme.dart';
import '../../core/notifications.dart';
import '../../data/leagues.dart';
import '../../data/models.dart';
import '../../state/alert_prefs.dart';
import '../../state/favorites.dart';
import '../../state/language.dart';
import '../../state/providers.dart';
import '../../widgets/common.dart';
import '../../core/i18n.dart';

const onboardedKey = 'onboarding_done_v1';

/// Shows the first-launch guide (welcome, favourite teams, notifications) once, then the app.
class OnboardingGate extends ConsumerStatefulWidget {
  const OnboardingGate({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<OnboardingGate> createState() => _OnboardingGateState();
}

class _OnboardingGateState extends ConsumerState<OnboardingGate> {
  late bool _done = ref.read(prefsProvider).getBool(onboardedKey) == true;

  @override
  Widget build(BuildContext context) {
    if (_done) return widget.child;
    return Onboarding(
      onDone: () async {
        await ref.read(prefsProvider).setBool(onboardedKey, true);
        if (mounted) setState(() => _done = true);
      },
    );
  }
}

class Onboarding extends ConsumerStatefulWidget {
  const Onboarding({super.key, required this.onDone});
  final VoidCallback onDone;

  @override
  ConsumerState<Onboarding> createState() => _OnboardingState();
}

class _OnboardingState extends ConsumerState<Onboarding> {
  final _pages = PageController();
  int _page = 0;

  void _go(int page) {
    setState(() => _page = page);
    _pages.animateToPage(page, duration: const Duration(milliseconds: 380), curve: Curves.easeOutCubic);
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 12, 0),
              child: Row(
                children: [
                  for (var i = 0; i < 3; i++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 250),
                      margin: const EdgeInsets.only(right: 6),
                      width: i == _page ? 22 : 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: i <= _page ? AppColors.accent : AppColors.surface3,
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  const Spacer(),
                  if (_page < 2)
                    TextButton(
                      onPressed: widget.onDone,
                      child: Text(tr('Passer'), style: TextStyle(color: AppColors.textDim)),
                    ),
                ],
              ),
            ),
            Expanded(
              child: PageView(
                controller: _pages,
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  _Welcome(onNext: () => _go(1)),
                  _Teams(onNext: () => _go(2)),
                  _Alerts(onDone: widget.onDone),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BigButton extends StatelessWidget {
  const _BigButton({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 54,
      child: DecoratedBox(
        decoration: BoxDecoration(gradient: AppColors.brandGradient, borderRadius: BorderRadius.circular(16)),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            child: Center(
              child: Text(
                label,
                style: const TextStyle(color: AppColors.bg, fontSize: 16, fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Welcome extends StatelessWidget {
  const _Welcome({required this.onNext});
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    Widget feature(IconData icon, String title, String text) => Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: AppColors.accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: AppColors.accent),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(color: AppColors.text, fontSize: 15.5, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 2),
                Text(text, style: const TextStyle(color: AppColors.textDim, fontSize: 13)),
              ],
            ),
          ),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // The language first: the guide restarts in the chosen one.
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Wrap(
              spacing: 8,
              children: [
                for (final l in AppLang.values)
                  Pill(label: '${langFlag(l)}  ${l.label}', selected: l == Lang.current, onTap: () => Language.set(l)),
              ],
            ),
          ),
          const Spacer(),
          const LogoMark(size: 72),
          const SizedBox(height: 22),
          Text(
            tr('Bienvenue sur JoSport'),
            style: TextStyle(color: AppColors.text, fontSize: 28, fontWeight: FontWeight.w900, height: 1.1),
          ),
          const SizedBox(height: 8),
          Text(tr('Tout le foot au même endroit.'), style: TextStyle(color: AppColors.textDim, fontSize: 15)),
          const SizedBox(height: 30),
          feature(Icons.sports_soccer_rounded, tr('Scores en direct'), tr('Buts, compositions, stats et classements.')),
          feature(Icons.play_circle_rounded, tr('Résumés vidéo'), tr('Les résumés des matchs, dans l’app.')),
          feature(Icons.confirmation_number_rounded, tr('Pronos et coupons'), tr('Chaque jour, avec les résultats.')),
          feature(Icons.notifications_active_rounded, tr('Alertes'), tr('Coups d’envoi, buts et scores finaux.')),
          const Spacer(),
          _BigButton(label: tr('Commencer'), onTap: onNext),
        ],
      ),
    );
  }
}

/// Leagues offered to pick teams from.
const _pickLeagues = [
  'eng.1',
  'esp.1',
  'fra.1',
  'ita.1',
  'ger.1',
  'por.1',
  'ned.1',
  'bel.1',
  'tur.1',
  'ksa.1',
  'rsa.1',
  'usa.1',
  'bra.1',
];

class _Teams extends ConsumerStatefulWidget {
  const _Teams({required this.onNext});
  final VoidCallback onNext;

  @override
  ConsumerState<_Teams> createState() => _TeamsState();
}

class _TeamsState extends ConsumerState<_Teams> {
  String _slug = _pickLeagues.first;

  @override
  Widget build(BuildContext context) {
    final favorites = ref.watch(favoritesProvider);
    final table = ref.watch(standingsProvider(_slug));
    final teams = [
      if (table.hasValue)
        for (final g in table.requireValue)
          for (final r in g.rows) r.team,
    ]..sort((a, b) => a.name.compareTo(b.name));
    final byLeague = {for (final l in leagues) l.slug: l};

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(24, 18, 24, 4),
          child: Text(
            tr('Tes équipes'),
            style: TextStyle(color: AppColors.text, fontSize: 26, fontWeight: FontWeight.w900),
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(24, 0, 24, 14),
          child: Text(
            tr('Leurs matchs passent en premier et tu reçois leurs alertes.'),
            style: TextStyle(color: AppColors.textDim, fontSize: 14),
          ),
        ),
        SizedBox(
          height: 40,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            scrollDirection: Axis.horizontal,
            itemCount: _pickLeagues.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (_, i) {
              final s = _pickLeagues[i];
              return Pill(label: byLeague[s]?.name ?? s, selected: s == _slug, onTap: () => setState(() => _slug = s));
            },
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: table.hasError && !table.hasValue
              ? MessageView(
                  icon: Icons.wifi_off_rounded,
                  title: tr('Pas de connexion'),
                  action: tr('Réessayer'),
                  onAction: () => ref.invalidate(standingsProvider(_slug)),
                )
              : !table.hasValue
              ? const Center(child: CircularProgressIndicator(color: AppColors.accent))
              : GridView.builder(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 0.95,
                  ),
                  itemCount: teams.length,
                  itemBuilder: (_, i) => _TeamTile(
                    team: teams[i],
                    selected: favorites.any((f) => f.id == teams[i].id),
                    onTap: () => ref
                        .read(favoritesProvider.notifier)
                        .toggle(
                          FavoriteTeam(id: teams[i].id, name: teams[i].name, logo: teams[i].logo, leagueSlug: _slug),
                        ),
                  ),
                ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
          child: Column(
            children: [
              if (favorites.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    favorites.length == 1 ? tr('1 équipe choisie') : tr('{0} équipes choisies', [favorites.length]),
                    style: const TextStyle(color: AppColors.accent, fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                ),
              _BigButton(label: favorites.isEmpty ? tr('Plus tard') : tr('Continuer'), onTap: widget.onNext),
            ],
          ),
        ),
      ],
    );
  }
}

class _TeamTile extends StatelessWidget {
  const _TeamTile({required this.team, required this.selected, required this.onTap});
  final TeamRef team;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.accent.withValues(alpha: 0.12) : AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: selected ? AppColors.accent : AppColors.border, width: selected ? 1.5 : 1),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  TeamLogo(team.logo, size: 40),
                  const SizedBox(height: 8),
                  Text(
                    team.shortName ?? team.name,
                    maxLines: 2,
                    textAlign: TextAlign.center,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: AppColors.text, fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
            if (selected)
              const Positioned(
                top: 6,
                right: 6,
                child: Icon(Icons.check_circle_rounded, color: AppColors.accent, size: 18),
              ),
          ],
        ),
      ),
    );
  }
}

class _Alerts extends ConsumerWidget {
  const _Alerts({required this.onDone});
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(alertSettingsProvider);
    void set(AlertSettings v) => ref.read(alertSettingsProvider.notifier).set(v);
    Widget toggle(IconData icon, String title, bool value, AlertSettings Function(bool) change) => SwitchListTile(
      contentPadding: EdgeInsets.zero,
      secondary: Icon(icon, color: AppColors.accent),
      title: Text(
        title,
        style: const TextStyle(color: AppColors.text, fontWeight: FontWeight.w600),
      ),
      value: value,
      activeThumbColor: AppColors.accent,
      onChanged: (v) => set(change(v)),
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 18, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr('Ne rate rien'),
            style: TextStyle(color: AppColors.text, fontSize: 26, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 4),
          Text(
            tr('Choisis tes alertes. Tu peux les changer plus tard.'),
            style: TextStyle(color: AppColors.textDim, fontSize: 14),
          ),
          const SizedBox(height: 18),
          toggle(Icons.alarm_rounded, tr('Coups d’envoi'), s.kickoff, (v) => s.copyWith(kickoff: v)),
          toggle(Icons.sports_soccer_rounded, tr('Buts et résultats'), s.goals, (v) => s.copyWith(goals: v)),
          toggle(Icons.live_tv_rounded, tr('Directs gratuits'), s.lives, (v) => s.copyWith(lives: v)),
          toggle(Icons.insights_rounded, tr('Pronos du jour'), s.picks, (v) => s.copyWith(picks: v)),
          toggle(Icons.confirmation_number_rounded, tr('Coupons'), s.coupons, (v) => s.copyWith(coupons: v)),
          const Spacer(),
          _BigButton(
            label: tr('Activer les alertes'),
            onTap: () async {
              await ref.read(prefsProvider).setBool('alerts_permission_asked_v1', true);
              await Notifications.requestPermission();
              onDone();
            },
          ),
          const SizedBox(height: 8),
          Center(
            child: TextButton(
              onPressed: () async {
                await ref.read(prefsProvider).setBool('alerts_permission_asked_v1', true);
                onDone();
              },
              child: Text(tr('Pas maintenant'), style: TextStyle(color: AppColors.textDim)),
            ),
          ),
        ],
      ),
    );
  }
}
