import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/router.dart';
import '../../app/theme.dart';
import '../../data/models.dart';
import '../../state/providers.dart';
import '../../widgets/common.dart';
import '../../core/i18n.dart';

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});
  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _controller = TextEditingController();
  Timer? _debounce;
  String _query = '';

  static const _suggestions = ['Real Madrid', 'PSG', 'Arsenal', 'Mbappé', 'Salah', 'Osimhen', 'TP Mazembe', 'Al Ahly'];

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () => setState(() => _query = v.trim()));
  }

  void _set(String v) {
    _controller.text = v;
    _controller.selection = TextSelection.collapsed(offset: v.length);
    setState(() => _query = v);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Padding(
          padding: const EdgeInsets.only(right: 16),
          child: TextField(
            controller: _controller,
            autofocus: true,
            onChanged: _onChanged,
            textInputAction: TextInputAction.search,
            onSubmitted: (v) => setState(() => _query = v.trim()),
            decoration: InputDecoration(
              hintText: tr('Équipe, joueur…'),
              prefixIcon: const Icon(Icons.search_rounded, color: AppColors.textDim),
              suffixIcon: _controller.text.isEmpty
                  ? null
                  : IconButton(icon: const Icon(Icons.close_rounded), onPressed: () => _set('')),
              contentPadding: const EdgeInsets.symmetric(vertical: 10),
            ),
          ),
        ),
      ),
      body: _query.length < 2 ? _buildSuggestions() : _buildResults(),
    );
  }

  Widget _buildSuggestions() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SectionTitle(tr('Recherches populaires'), padding: EdgeInsets.fromLTRB(4, 8, 4, 12)),
        Wrap(
          spacing: 8,
          runSpacing: 10,
          children: [for (final s in _suggestions) Pill(label: s, selected: false, onTap: () => _set(s))],
        ),
      ],
    );
  }

  Widget _buildResults() {
    final async = ref.watch(searchProvider(_query));
    return AsyncView(
      value: async,
      onRetry: () => ref.invalidate(searchProvider(_query)),
      loading: const ShimmerList(count: 6, itemHeight: 56),
      data: (results) {
        if (results.isEmpty) {
          return MessageView(
            icon: Icons.search_off_rounded,
            title: tr('Aucun résultat'),
            message: tr('Essaie un autre nom pour « {0} ».', [_query]),
          );
        }
        final teams = results.where((r) => r.kind == SearchKind.team).toList();
        final players = results.where((r) => r.kind == SearchKind.player).toList();
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
          children: [
            if (teams.isNotEmpty) ...[
              SectionTitle(tr('Équipes'), padding: EdgeInsets.fromLTRB(4, 16, 4, 8)),
              Card(
                clipBehavior: Clip.antiAlias,
                child: Column(children: [for (final t in teams) _ResultTile(result: t)]),
              ),
            ],
            if (players.isNotEmpty) ...[
              SectionTitle(tr('Joueurs'), padding: EdgeInsets.fromLTRB(4, 16, 4, 8)),
              Card(
                clipBehavior: Clip.antiAlias,
                child: Column(children: [for (final p in players) _ResultTile(result: p)]),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _ResultTile extends StatelessWidget {
  const _ResultTile({required this.result});
  final SearchResult result;
  @override
  Widget build(BuildContext context) {
    final isTeam = result.kind == SearchKind.team;
    return ListTile(
      onTap: () => isTeam ? context.openTeam(result.id, result.leagueSlug) : context.openPlayer(result.id),
      leading: isTeam
          ? TeamLogo(result.image, size: 34)
          : PlayerAvatar(
              url: 'https://a.espncdn.com/i/headshots/soccer/players/full/${result.id}.png',
              name: result.name,
              size: 38,
            ),
      title: Text(result.name, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: result.subtitle == null
          ? null
          : Text(result.subtitle!, style: const TextStyle(color: AppColors.textDim, fontSize: 12.5)),
      trailing: const Icon(Icons.chevron_right_rounded, color: AppColors.textDim),
    );
  }
}
