import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/router.dart';
import '../../app/theme.dart';
import '../../data/leagues.dart';
import '../../data/models.dart';
import '../../state/providers.dart';
import '../../widgets/common.dart';
import '../../core/links.dart';
import '../../core/i18n.dart';

const _posFr = {'Goalkeeper': 'Gardien', 'Defender': 'Défenseur', 'Midfielder': 'Milieu', 'Forward': 'Attaquant'};

/// "2026-27 Turkish Super Lig Stats" -> "Statistiques · 2026-27 Süper Lig" (league name in French when known).
String _statsTitle(String? raw, String? leagueSlug) {
  final rest = (raw ?? '').replaceAll(RegExp(r'\s*\bStat(istic)?s\b\s*', caseSensitive: false), ' ').trim();
  final league = leagueBySlug(leagueSlug)?.name;
  final season = RegExp(r'\d{4}(-\d{2,4})?').firstMatch(rest)?.group(0);
  if (league != null) return tr('Statistiques · {0}{1}', [season != null ? '$season ' : '', league]);
  return rest.isEmpty ? tr('Statistiques de la saison') : tr('Statistiques · {0}', [rest]);
}

/// ESPN gives "D/M/YYYY" (Mbappé: "20/12/1998"): show "20 décembre 1998".
String _birthFr(String raw) {
  final mt = RegExp(r'^(\d{1,2})/(\d{1,2})/(\d{4})$').firstMatch(raw.trim());
  if (mt == null) return raw;
  final date = DateTime(int.parse(mt.group(3)!), int.parse(mt.group(2)!), int.parse(mt.group(1)!));
  return DateFormat(tr('d MMMM y'), Lang.date).format(date);
}

class PlayerScreen extends ConsumerWidget {
  const PlayerScreen({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(playerProvider(id));
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
      ),
      extendBodyBehindAppBar: true,
      body: AsyncView(
        value: async,
        onRetry: () => ref.invalidate(playerProvider(id)),
        data: (p) => _PlayerBody(player: p),
      ),
    );
  }
}

class _PlayerBody extends StatelessWidget {
  const _PlayerBody({required this.player});
  final PlayerProfile player;

  @override
  Widget build(BuildContext context) {
    final p = player;
    final top = MediaQuery.paddingOf(context).top;
    final facts = <(String, String)>[
      if (p.position != null) (tr('Poste'), _posFr[p.position] ?? p.position!),
      if (p.jersey != null) (tr('Numéro'), p.jersey!),
      if (p.age != null) (tr('Âge'), '${p.age} ans'),
      if (p.birthDate != null) (tr('Naissance'), _birthFr(p.birthDate!)),
      if (p.heightCm != null) (tr('Taille'), '${p.heightCm} cm'),
      if (p.weightKg != null) (tr('Poids'), '${p.weightKg} kg'),
    ];
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        Container(
          padding: EdgeInsets.fromLTRB(20, top + 56, 20, 24),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [AppColors.accent.withValues(alpha: 0.22), AppColors.bg],
            ),
          ),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(3),
                decoration: const BoxDecoration(shape: BoxShape.circle, gradient: AppColors.brandGradient),
                child: PlayerAvatar(url: p.headshot, name: p.name, size: 112),
              ),
              const SizedBox(height: 14),
              Text(
                p.name,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (p.flag != null) ...[
                    CachedNetworkImage(imageUrl: p.flag!, width: 22, errorWidget: (_, _, _) => const SizedBox()),
                    const SizedBox(width: 6),
                  ],
                  if (p.nationality != null)
                    Text(
                      p.nationality!,
                      style: const TextStyle(color: AppColors.textDim, fontWeight: FontWeight.w600),
                    ),
                ],
              ),
              if (p.team != null) ...[
                const SizedBox(height: 14),
                ActionChip(
                  onPressed: () => context.openTeam(p.team!.id, p.leagueSlug),
                  avatar: TeamLogo(p.team!.logo, size: 20),
                  label: Text(p.team!.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                  backgroundColor: AppColors.surface2,
                  side: const BorderSide(color: AppColors.border),
                  shape: const StadiumBorder(),
                ),
              ],
            ],
          ),
        ),
        if (p.stats.isNotEmpty) ...[
          SectionTitle(_statsTitle(p.statsTitle, p.leagueSlug)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: GridView.count(
              padding: EdgeInsets.zero,
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 1.9,
              children: [for (final s in p.stats) _StatTile(stat: s)],
            ),
          ),
        ],
        if (facts.isNotEmpty) ...[
          SectionTitle(tr('Profil')),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Card(
              child: Column(
                children: [
                  for (var k = 0; k < facts.length; k++) ...[
                    if (k > 0) const Divider(indent: 16, endIndent: 16),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                      child: Row(
                        children: [
                          Text(facts[k].$1, style: const TextStyle(color: AppColors.textDim)),
                          const Spacer(),
                          Text(facts[k].$2, style: const TextStyle(fontWeight: FontWeight.w700)),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            onPressed: () => openUrl(context, youtubeSearch(tr('{0} goals skills', [p.name]))),
            icon: const Icon(Icons.play_circle_outline_rounded),
            label: Text(tr('Voir ses vidéos sur YouTube')),
          ),
        ),
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({required this.stat});
  final PlayerStat stat;
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          ShaderMask(
            shaderCallback: (r) => AppColors.brandGradient.createShader(r),
            child: Text(stat.value, style: scoreStyle(26, color: Colors.white)),
          ),
          const SizedBox(height: 6),
          Text(
            stat.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: AppColors.textDim, fontSize: 12.5, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}
