import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/notifications.dart';
import '../../data/models.dart';
import '../../state/alert_prefs.dart';
import '../../state/favorites.dart';

/// The bell of a match page: follow the match to get its kick-off reminder, goals and final score.
/// Matches of favourite teams are followed already.
class FollowMatchButton extends ConsumerWidget {
  const FollowMatchButton({super.key, required this.match});
  final MatchSummary match;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final followed = ref.watch(followedMatchesProvider.select((l) => l.any((f) => f.id == match.id)));
    final favorite = ref.watch(
      favoritesProvider.select((l) => l.where((t) => match.involves(t.id)).map((t) => t.name).firstOrNull),
    );
    final on = followed || favorite != null;
    return IconButton(
      tooltip: on ? 'Match suivi' : 'Suivre ce match',
      icon: Icon(
        on ? Icons.notifications_active_rounded : Icons.notifications_none_rounded,
        color: on ? AppColors.accent : AppColors.text,
      ),
      onPressed: () async {
        final messenger = ScaffoldMessenger.of(context);
        void say(String text) => messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(text)));
        if (favorite != null && !followed) {
          say('Déjà suivi : $favorite est dans tes favoris.');
          return;
        }
        if (!ref.read(followedMatchesProvider.notifier).toggle(match)) {
          say('Tu ne suis plus ce match.');
          return;
        }
        say(
          match.state == MatchState.pre
              ? 'Match suivi : rappel 15 min avant le coup d’envoi, puis chaque but et le score final.'
              : 'Match suivi : chaque but et le score final.',
        );
        if (!await Notifications.enabled()) await Notifications.requestPermission();
      },
    );
  }
}
