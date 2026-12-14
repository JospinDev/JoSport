import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../app/theme.dart';
import '../../data/models.dart';
import '../../state/favorites.dart';
import '../../state/providers.dart';
import '../../widgets/common.dart';
import '../../widgets/match_tile.dart';
import '../alerts/alerts_sheet.dart';

class FavoritesScreen extends ConsumerWidget {
  const FavoritesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final favs = ref.watch(favoritesProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Mes favoris'),
        actions: [
          IconButton(
            tooltip: 'Notifications',
            onPressed: () => showAlertsSheet(context),
            icon: const Icon(Icons.notifications_none_rounded),
          ),
          IconButton(onPressed: () => context.push('/search'), icon: const Icon(Icons.add_rounded)),
          IconButton(
            tooltip: 'À propos',
            onPressed: () => context.push('/about'),
            icon: const Icon(Icons.info_outline_rounded),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: favs.isEmpty
          ? MessageView(
              icon: Icons.star_outline_rounded,
              title: 'Aucune équipe favorite',
              message: 'Ajoute tes équipes avec l’étoile ⭐ sur leur page pour suivre leurs matchs en un coup d’œil.',
              action: 'Chercher une équipe',
              onAction: () => context.push('/search'),
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              itemCount: favs.length,
              separatorBuilder: (_, _) => const SizedBox(height: 14),
              itemBuilder: (_, k) => Dismissible(
                key: ValueKey(favs[k].id),
                direction: DismissDirection.endToStart,
                background: Container(
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.only(right: 24),
                  decoration: BoxDecoration(
                    color: AppColors.loss.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: const Icon(Icons.delete_outline_rounded, color: AppColors.loss),
                ),
                onDismissed: (_) => ref.read(favoritesProvider.notifier).toggle(favs[k]),
                child: _FavoriteCard(team: favs[k]),
              ),
            ),
    );
  }
}

class _FavoriteCard extends ConsumerWidget {
  const _FavoriteCard({required this.team});
  final FavoriteTeam team;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = (team.id, team.leagueSlug);
    final last = ref.watch(teamResultsProvider(key));
    final next = ref.watch(teamFixturesProvider(key));
    final lastMatch = last.hasValue ? last.requireValue.where((x) => x.state != MatchState.pre).firstOrNull : null;
    final nextMatch = next.hasValue ? next.requireValue.firstOrNull : null;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          InkWell(
            onTap: () => context.openTeam(team.id, team.leagueSlug),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 8, 10),
              child: Row(
                children: [
                  TeamLogo(team.logo, size: 36),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(team.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                  ),
                  const Icon(Icons.chevron_right_rounded, color: AppColors.textDim),
                ],
              ),
            ),
          ),
          if (last.isLoading && next.isLoading)
            const Padding(
              padding: EdgeInsets.all(16),
              child: LinearProgressIndicator(color: AppColors.accent),
            ),
          if (lastMatch != null) ...[
            const _Label('Dernier match'),
            MatchTile(lastMatch, showDate: true, showLeague: true),
          ],
          if (nextMatch != null) ...[
            const _Label('Prochain match'),
            MatchTile(nextMatch, showDate: true, showLeague: true),
          ],
          const SizedBox(height: 6),
        ],
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
    child: Align(
      alignment: Alignment.centerLeft,
      child: Text(
        text.toUpperCase(),
        style: const TextStyle(
          color: AppColors.textFaint,
          fontSize: 10.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 1,
        ),
      ),
    ),
  );
}
