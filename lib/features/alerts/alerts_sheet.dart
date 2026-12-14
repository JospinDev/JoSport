import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/theme.dart';
import '../../core/notifications.dart';
import '../../state/alert_prefs.dart';
import '../../core/i18n.dart';

/// Notification settings: what to be told about, followed matches, a test.
Future<void> showAlertsSheet(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: AppColors.surface,
  shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
  builder: (_) => const AlertsSheet(),
);

class AlertsSheet extends ConsumerStatefulWidget {
  const AlertsSheet({super.key});

  @override
  ConsumerState<AlertsSheet> createState() => _AlertsSheetState();
}

class _AlertsSheetState extends ConsumerState<AlertsSheet> {
  bool? _enabled;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final enabled = await Notifications.enabled();
    if (!mounted) return;
    setState(() {
      _enabled = enabled;
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(alertSettingsProvider);
    final followed = ref.watch(followedMatchesProvider);
    final set = ref.read(alertSettingsProvider.notifier).set;
    final date = DateFormat(tr('EEE d MMM · HH:mm'), Lang.date);

    Widget toggle(IconData icon, String title, String text, bool value, AlertSettings Function(bool) apply) =>
        SwitchListTile(
          value: value,
          onChanged: (v) => set(apply(v)),
          activeThumbColor: AppColors.accent,
          contentPadding: const EdgeInsets.symmetric(horizontal: 4),
          secondary: Icon(icon, color: value ? AppColors.accent : AppColors.textDim),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
          subtitle: Text(text, style: const TextStyle(color: AppColors.textDim, fontSize: 12.5)),
        );

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.88),
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(2)),
            ),
          ),
          const SizedBox(height: 14),
          Text(tr('Notifications'), style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
          if (_enabled == false) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.loss.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tr('Les notifications de JoSport sont bloquées sur ce téléphone.'),
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    tr('Si rien ne s’ouvre : Paramètres › Applications › JoSport › Notifications.'),
                    style: TextStyle(color: AppColors.textDim, fontSize: 12.5),
                  ),
                  const SizedBox(height: 10),
                  FilledButton(
                    onPressed: () async {
                      await Notifications.requestPermission();
                      await _refresh();
                    },
                    child: Text(tr('Autoriser')),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 10),
          toggle(
            Icons.alarm_rounded,
            tr('Coups d’envoi'),
            tr('15 min avant le match.'),
            s.kickoff,
            (v) => s.copyWith(kickoff: v),
          ),
          toggle(
            Icons.sports_soccer_rounded,
            tr('Buts et résultats'),
            tr('Tes équipes favorites et les matchs suivis.'),
            s.goals,
            (v) => s.copyWith(goals: v),
          ),
          toggle(
            Icons.live_tv_rounded,
            tr('Directs gratuits'),
            tr('ISL, J.League, A-Leagues…'),
            s.lives,
            (v) => s.copyWith(lives: v),
          ),
          toggle(
            Icons.insights_rounded,
            tr('Pronos du jour'),
            tr('Chaque jour à 10 h.'),
            s.picks,
            (v) => s.copyWith(picks: v),
          ),
          toggle(
            Icons.confirmation_number_rounded,
            tr('Coupons'),
            tr('Coupon gagné ou perdu.'),
            s.coupons,
            (v) => s.copyWith(coupons: v),
          ),
          const SizedBox(height: 14),
          Text(
            tr('MATCHS SUIVIS ({0})', [followed.length]),
            style: const TextStyle(
              color: AppColors.textFaint,
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 1,
            ),
          ),
          if (followed.isEmpty)
            Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text(
                tr('Aucun. Utilise la cloche sur la page d’un match.'),
                style: TextStyle(color: AppColors.textDim),
              ),
            ),
          for (final f in followed)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
              leading: const Icon(Icons.notifications_active_rounded, color: AppColors.accent),
              title: Text('${f.home} – ${f.away}', style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(
                [date.format(f.date), ?f.leagueName].join(' · '),
                style: const TextStyle(color: AppColors.textDim, fontSize: 12.5),
              ),
              trailing: IconButton(
                tooltip: tr('Ne plus suivre'),
                icon: const Icon(Icons.close_rounded),
                onPressed: () => ref.read(followedMatchesProvider.notifier).remove(f.id),
              ),
            ),
        ],
      ),
    );
  }
}
