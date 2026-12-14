import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/links.dart';
import '../data/models.dart';
import '../features/about/about_screen.dart';
import '../features/about/legal_screen.dart';
import '../features/coupons/coupons_view.dart';
import '../features/competitions/competitions_screen.dart';
import '../features/competitions/league_screen.dart';
import '../features/favorites/favorites_screen.dart';
import '../features/home/home_screen.dart';
import '../features/live/live_screen.dart';
import '../features/match/match_screen.dart';
import '../features/onboarding/onboarding.dart';
import '../features/player/player_screen.dart';
import '../features/predictions/predictions_screen.dart';
import '../features/search/search_screen.dart';
import '../features/team/team_screen.dart';
import '../features/videos/video_player_screen.dart';
import '../features/videos/videos_screen.dart';
import '../features/videos/youtube_embed.dart';
import 'shell.dart';
import '../core/i18n.dart';

/// Bottom navigation tabs, in order.
const shellTabs = ['/', '/live', '/predictions', '/videos', '/competitions', '/favorites'];

final appRouter = GoRouter(
  initialLocation: '/',
  routes: [
    StatefulShellRoute.indexedStack(
      builder: (context, state, shell) => AppShell(shell: shell),
      branches: [
        StatefulShellBranch(
          routes: [GoRoute(path: '/', builder: (_, _) => const HomeScreen())],
        ),
        StatefulShellBranch(
          routes: [GoRoute(path: '/live', builder: (_, _) => const LiveScreen())],
        ),
        StatefulShellBranch(
          routes: [GoRoute(path: '/predictions', builder: (_, _) => const PredictionsScreen())],
        ),
        StatefulShellBranch(
          routes: [GoRoute(path: '/videos', builder: (_, _) => const VideosScreen())],
        ),
        StatefulShellBranch(
          routes: [GoRoute(path: '/competitions', builder: (_, _) => const CompetitionsScreen())],
        ),
        StatefulShellBranch(
          routes: [GoRoute(path: '/favorites', builder: (_, _) => const FavoritesScreen())],
        ),
      ],
    ),
    GoRoute(
      path: '/match/:id',
      builder: (_, state) => MatchScreen(
        id: state.pathParameters['id']!,
        leagueSlug: state.uri.queryParameters['league'],
        tab: state.uri.queryParameters['tab'],
      ),
    ),
    GoRoute(
      path: '/league/:slug',
      builder: (_, state) => LeagueScreen(slug: state.pathParameters['slug']!),
    ),
    GoRoute(
      path: '/team/:id',
      builder: (_, state) =>
          TeamScreen(id: state.pathParameters['id']!, leagueSlug: state.uri.queryParameters['league']),
    ),
    GoRoute(
      path: '/player/:id',
      builder: (_, state) => PlayerScreen(id: state.pathParameters['id']!),
    ),
    GoRoute(path: '/search', builder: (_, _) => const SearchScreen()),
    GoRoute(path: '/coupons', builder: (_, _) => const CouponsScreen()),
    GoRoute(path: '/about', builder: (_, _) => const AboutScreen()),
    GoRoute(path: '/settings', builder: (_, _) => const SettingsScreen()),
    GoRoute(
      path: '/legal/:page',
      builder: (_, state) =>
          LegalScreen(page: state.pathParameters['page'] == 'terms' ? LegalPage.terms : LegalPage.privacy),
    ),
    GoRoute(
      path: '/welcome',
      builder: (context, _) => Onboarding(onDone: () => context.pop()),
    ),
    GoRoute(
      path: '/video',
      builder: (_, state) {
        final (video, related) = state.extra! as (VideoItem, List<VideoItem>);
        return VideoPlayerScreen(video: video, related: related);
      },
    ),
  ],
  errorBuilder: (_, state) => Scaffold(body: Center(child: Text(tr('Page introuvable\n{0}', [state.uri])))),
);

// ---------- Navigation helpers ----------
extension Nav on BuildContext {
  /// [tab] opens the match on one of its tabs ("prono").
  void openMatch(MatchSummary match, {String? tab}) {
    final query = {'league': ?match.leagueSlug, 'tab': ?tab};
    push(Uri(path: '/match/${match.id}', queryParameters: query.isEmpty ? null : query).toString());
  }

  void openMatchId(String id, String? slug) => push('/match/$id${slug != null ? '?league=$slug' : ''}');
  void openTeam(String id, String? slug) => push('/team/$id${slug != null ? '?league=$slug' : ''}');
  void openLeague(String slug) => push('/league/$slug');
  void openPlayer(String id) => push('/player/$id');

  /// Official videos and lives play inside the app (official YouTube player); channels that only allow
  /// YouTube itself open there directly.
  void openVideo(VideoItem v, {List<VideoItem> related = const []}) =>
      v.embeddable && !blockedEmbeds.contains(v.id) ? push('/video', extra: (v, related)) : openUrl(this, v.url);
  void replaceVideo(VideoItem v, {List<VideoItem> related = const []}) => v.embeddable && !blockedEmbeds.contains(v.id)
      ? pushReplacement('/video', extra: (v, related))
      : openUrl(this, v.url);
}
