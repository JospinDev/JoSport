import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/router.dart';
import '../../core/home_widget.dart';
import '../../core/notifications.dart';
import '../../core/updater.dart';
import '../../data/alerts.dart';
import '../../data/coupons.dart';
import '../../data/leagues.dart';
import '../../data/models.dart';
import '../../state/alert_prefs.dart';
import '../about/update_sheet.dart';
import '../onboarding/onboarding.dart';
import '../../state/coupons.dart';
import '../../state/favorites.dart';
import '../../state/providers.dart';
import '../../core/i18n.dart';

/// Runs the notifications of the whole app: schedules the reminders (kick-offs, free lives, daily picks)
/// and, while favourite teams' or followed matches are played, polls their score to announce the goals.
class AlertsHost extends ConsumerStatefulWidget {
  const AlertsHost({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<AlertsHost> createState() => _AlertsHostState();
}

class _AlertsHostState extends ConsumerState<AlertsHost> with WidgetsBindingObserver {
  static const _askedKey = 'alerts_permission_asked_v1';
  static const _sigKey = 'alerts_scheduled_v1';
  static const _weekKey = 'coupons_week_sent_v1';

  Timer? _poll, _resync, _debounce, _first;
  DateTime? _lastSync, _lastCoupons, _lastWidget;
  bool _syncing = false, _syncAgain = false, _polling = false, _visible = true;
  String? _trackerShown;

  /// Matches whose score is watched (favourite teams', followed), as last seen.
  final _watch = <String, MatchSummary>{};

  /// Each match at the previous poll: the goals are what changed since.
  final _seen = <String, MatchSummary>{};

  /// Morning digests already computed: day 10:00 → (when, alert).
  final _picks = <DateTime, (DateTime, Alert?)>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Notifications.onOpen = _open;
    ref.listenManual(favoritesProvider, (_, _) => _soon());
    ref.listenManual(followedMatchesProvider, (_, _) => _soon());
    ref.listenManual(alertSettingsProvider, (_, _) => _soon());
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
    _poll = Timer.periodic(const Duration(seconds: 40), (_) => _pollScores());
    _resync = Timer.periodic(const Duration(minutes: 30), (_) => _sync());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    for (final t in [_poll, _resync, _debounce, _first]) {
      t?.cancel();
    }
    Notifications.stopTracking();
    super.dispose();
  }

  Future<void> _start() async {
    final route = await Notifications.launchRoute();
    if (route != null) _open(route);
    final prefs = ref.read(prefsProvider);
    // Asked by the first-launch guide, or here on the next launch when it was skipped.
    if (prefs.getBool(_askedKey) != true && prefs.getBool(onboardedKey) == true) {
      await prefs.setBool(_askedKey, true);
      await Notifications.requestPermission();
    }
    // Let the first screen load first.
    _first = Timer(const Duration(seconds: 20), _sync);
    Timer(const Duration(seconds: 8), _checkUpdate);
  }

  /// Offers a new version from GitHub: at most every 6 hours, and once per version when put off.
  Future<void> _checkUpdate() async {
    final prefs = ref.read(prefsProvider);
    final last = DateTime.fromMillisecondsSinceEpoch(prefs.getInt('update_checked_at') ?? 0);
    if (DateTime.now().difference(last) < const Duration(hours: 6)) return;
    try {
      final current = await Updater.currentVersion();
      final r = await Updater.latest();
      await prefs.setInt('update_checked_at', DateTime.now().millisecondsSinceEpoch);
      if (r == null || !Updater.newer(r.version, current) || prefs.getString('update_offered') == r.version) return;
      final context = appRouter.routerDelegate.navigatorKey.currentContext;
      if (context == null || !context.mounted || !mounted) return;
      await prefs.setString('update_offered', r.version);
      await showUpdateSheet(context, r, current: current);
    } on Object catch (e) {
      debugPrint('Mise à jour : $e');
    }
  }

  /// Match pages open over the current page; tabs (Direct, Pronos) are switched to.
  void _open(String route) {
    if (route.startsWith('/match/')) {
      appRouter.push(route);
    } else {
      appRouter.go(route);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        if (_visible) return;
        _visible = true;
        final last = _lastSync;
        if (last == null || DateTime.now().difference(last) > const Duration(minutes: 10)) _sync();
        _pollScores();
      case AppLifecycleState.hidden || AppLifecycleState.paused:
        if (!_visible) return;
        _visible = false;
        _widget();
        // Android lets the live tracker start only now, as the app leaves the screen.
        _updateTracker(leaving: true);
      case AppLifecycleState.detached:
        Notifications.stopTracking();
      case AppLifecycleState.inactive:
        break;
    }
  }

  void _soon() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 2), _sync);
  }

  Future<void> _sync() async {
    unawaited(_widget(force: true));
    if (!Notifications.ready || !mounted) return;
    if (_syncing) {
      _syncAgain = true;
      return;
    }
    _syncing = true;
    try {
      do {
        _syncAgain = false;
        await _plan();
      } while (_syncAgain && mounted);
      _lastSync = DateTime.now();
    } on Object catch (e) {
      debugPrint('Alertes : $e');
    } finally {
      _syncing = false;
    }
    await _coupons(force: true);
    if (mounted) await _updateTracker();
  }

  /// Sends the home screen widget its matches (at most every 3 minutes unless [force]).
  Future<void> _widget({bool force = false}) async {
    final now = DateTime.now(), last = _lastWidget;
    if (!mounted || (!force && last != null && now.difference(last) < const Duration(minutes: 3))) return;
    _lastWidget = now;
    try {
      final (title, matches) = await widgetMatches(ref.read(favoritesProvider), now);
      if (mounted) await HomeWidget.push(ref.read(prefsProvider), title, matches);
    } on Object catch (e) {
      debugPrint('Widget : $e');
    }
  }

  /// Makes today's and tomorrow's coupons, then settles the finished ones (at most every 5 minutes).
  Future<void> _coupons({bool force = false}) async {
    final now = DateTime.now(), last = _lastCoupons;
    if (!mounted || (!force && last != null && now.difference(last) < const Duration(minutes: 5))) return;
    _lastCoupons = now;
    final coupons = ref.read(couponsProvider.notifier);
    try {
      final today = DateTime(now.year, now.month, now.day);
      await coupons.ensure(today);
      await coupons.ensure(today.add(const Duration(days: 1)));
    } on Object catch (e) {
      debugPrint('Coupons : $e');
    }
    if (!mounted) return;
    try {
      await coupons.settle(notify: Notifications.ready);
    } on Object catch (e) {
      debugPrint('Coupons : $e');
    }
    // The last week's record, once, from Monday 9:00.
    final prefs = ref.read(prefsProvider), week = dayKey(weekStart(now));
    if (now.hour >= 9 || now.weekday != DateTime.monday) {
      if (prefs.getString(_weekKey) != week && Notifications.ready && ref.read(alertSettingsProvider).coupons) {
        final alert = weekAlert(ref.read(couponsProvider), now);
        if (alert != null) await Notifications.post(alert);
        await prefs.setString(_weekKey, week);
      }
    }
  }

  /// Works out every notification wanted now, schedules them and cancels those no longer wanted.
  Future<void> _plan() async {
    final settings = ref.read(alertSettingsProvider);
    final favorites = ref.read(favoritesProvider);
    final followed = ref.read(followedMatchesProvider);
    final now = DateTime.now();
    final wanted = <Alert>[];
    final failed = <AlertKind>{};

    // Favourite teams' matches (the next ones, and the one being played) and the followed ones.
    final matches = <String, MatchSummary>{};
    if (settings.kickoff || settings.goals) {
      Future<void> team(String id) async {
        try {
          for (final m in await api.teamSchedule(id, upcoming: true)) {
            matches[m.id] = m;
          }
          for (final m in (await api.teamSchedule(id, upcoming: false)).take(2)) {
            if (m.isLive) matches[m.id] = m;
          }
        } on Object {
          failed.add(AlertKind.kickoff);
        }
      }

      Future<void> match(String id) async {
        try {
          final m = await api.event(id);
          matches[m.id] = m;
        } on Object {
          failed.add(AlertKind.kickoff);
        }
      }

      await Future.wait([for (final t in favorites) team(t.id), for (final f in followed) match(f.id)]);
    }
    if (!mounted) return;
    final followedNotifier = ref.read(followedMatchesProvider.notifier);
    for (final f in followed) {
      final m = matches[f.id];
      if (m != null) followedNotifier.update(m);
    }

    final favIds = {for (final t in favorites) t.id};
    final followIds = {for (final f in followed) f.id};
    bool mine(MatchSummary m) =>
        followIds.contains(m.id) || favIds.contains(m.home.team.id) || favIds.contains(m.away.team.id);
    final horizon = now.add(const Duration(days: 10));
    final watch = <String, MatchSummary>{
      for (final m in matches.values)
        if (mine(m) && !m.isCancelled && m.state != MatchState.post && m.date.isBefore(horizon)) m.id: m,
    };
    // A match being played that the schedules no longer list stays watched until it ends.
    for (final old in _watch.values) {
      if (!watch.containsKey(old.id) &&
          mine(old) &&
          old.state != MatchState.post &&
          now.difference(old.date) < const Duration(hours: 4)) {
        watch[old.id] = old;
      }
    }
    _watch
      ..clear()
      ..addAll(watch);
    // Not started yet: the baseline of its goals. Already started: its first poll is.
    for (final m in watch.values) {
      if (m.state == MatchState.pre && m.date.isAfter(now)) _seen.putIfAbsent(m.id, () => m);
    }
    _seen.removeWhere((id, _) => !watch.containsKey(id));

    if (settings.kickoff) {
      for (final m in watch.values) {
        if (m.state != MatchState.pre) continue;
        wanted.add(
          kickoffAlert(
            id: m.id,
            home: m.home.team.name,
            away: m.away.team.name,
            date: m.date,
            league: m.leagueName,
            slug: m.leagueSlug,
          ),
        );
      }
      // Followed matches the API did not answer for: from what was saved.
      for (final f in followed) {
        if (matches.containsKey(f.id)) continue;
        wanted.add(
          kickoffAlert(id: f.id, home: f.home, away: f.away, date: f.date, league: f.leagueName, slug: f.leagueSlug),
        );
      }
    }

    if (settings.lives) {
      try {
        final lives = await officialLives(
          api.videos(officialChannels.map((c) => c.id)).onError<Object>((_, _) => <VideoItem>[]),
        );
        final groups = <DateTime, List<OfficialLive>>{};
        for (final l in lives) {
          final start = l.match?.date;
          if (start == null || l.state != LiveStreamState.upcoming) continue;
          if (start.isBefore(now.add(liveLead)) || start.isAfter(now.add(const Duration(days: 2)))) continue;
          groups.putIfAbsent(start, () => []).add(l);
        }
        for (final g in groups.entries) {
          wanted.add(livesAlert(g.key, g.value));
        }
      } on Object {
        failed.add(AlertKind.lives);
      }
    }

    if (settings.picks) {
      for (final d in const [0, 1]) {
        final at = DateTime(now.year, now.month, now.day + d, 10);
        if (!at.isAfter(now)) continue;
        final memo = _picks[at];
        if (memo != null && now.difference(memo.$1) < const Duration(hours: 6)) {
          if (memo.$2 != null) wanted.add(memo.$2!);
          continue;
        }
        try {
          final alert = picksAlert(at, await predictionsOf(await api.matchesOfDay(at)));
          _picks[at] = (now, alert);
          if (alert != null) wanted.add(alert);
        } on Object {
          failed.add(AlertKind.picks);
        }
      }
      _picks.removeWhere((at, _) => !at.isAfter(now));
    }

    if (!mounted) return;
    // Soonest first, at most 40: each change makes the plugin rewrite its whole list on Android's main
    // thread, so only what changed is touched (rewriting everything froze the app on resume).
    wanted.sort((a, b) => a.at!.compareTo(b.at!));
    final keep = wanted.where((a) => a.at!.isAfter(now)).take(40).toList();
    final ids = {for (final a in keep) a.id};
    final prefs = ref.read(prefsProvider);
    final sigs = {
      for (final e in prefs.getStringList(_sigKey) ?? const <String>[])
        if (e.indexOf('=') case final i when i > 0) int.tryParse(e.substring(0, i)) ?? 0: e.substring(i + 1),
    };
    final pending = await Notifications.pending();
    final scheduled = {for (final p in pending) p.id};
    for (final p in pending) {
      final kind = kindOfRoute(p.payload);
      // Kept when its data could not be loaded: better a reminder than none.
      if (kind == null || ids.contains(p.id) || failed.contains(kind)) continue;
      await Notifications.cancel(p.id);
      sigs.remove(p.id);
    }
    for (final a in keep) {
      final sig = '${a.at!.millisecondsSinceEpoch}|${a.title}|${a.body}'.hashCode.toString();
      if (scheduled.contains(a.id) && sigs[a.id] == sig) continue;
      await Notifications.post(a);
      sigs[a.id] = sig;
    }
    sigs.removeWhere((id, _) => !ids.contains(id) && !scheduled.contains(id));
    await prefs.setStringList(_sigKey, [for (final e in sigs.entries) '${e.key}=${e.value}']);
  }

  /// Polls the score of the watched matches being played: goals, disallowed goals, final score.
  Future<void> _pollScores() async {
    if (_polling || !Notifications.ready || !mounted) return;
    unawaited(_coupons());
    if (!ref.read(alertSettingsProvider).goals) return _updateTracker();
    final now = DateTime.now();
    final due = [
      for (final m in _watch.values)
        if (!m.isCancelled && m.state != MatchState.post && !m.date.isAfter(now.add(const Duration(minutes: 2)))) m,
    ];
    if (due.isNotEmpty) {
      _polling = true;
      try {
        await Future.wait(
          due.map((m) async {
            try {
              final fresh = await api.event(m.id);
              final before = _seen[m.id];
              if (before != null) {
                final alert = scoreAlert(before, fresh);
                if (alert != null) await Notifications.post(alert);
              }
              _seen[m.id] = fresh;
              if (_watch.containsKey(m.id)) _watch[m.id] = fresh;
            } on Object {
              // No network: next time.
            }
          }),
        );
      } finally {
        _polling = false;
      }
    }
    if (mounted) await _updateTracker();
  }

  /// The live tracker: shown from an hour before kick-off to the end of the watched matches.
  Future<void> _updateTracker({bool leaving = false}) async {
    final now = DateTime.now();
    final active = ref.read(alertSettingsProvider).goals
        ? [
            for (final m in _watch.values)
              if (!m.isCancelled &&
                  m.state != MatchState.post &&
                  m.date.isBefore(now.add(const Duration(hours: 1))) &&
                  now.difference(m.date) < const Duration(hours: 4))
                m,
          ]
        : <MatchSummary>[];
    if (active.isEmpty) {
      _trackerShown = null;
      return Notifications.stopTracking();
    }
    active.sort((a, b) => a.date.compareTo(b.date));
    final one = active.length == 1 ? active.first : null;
    final title = one != null ? trackerLine(one) : tr('{0} matchs suivis', [active.length]);
    final body = one != null ? one.leagueName ?? '' : active.map(trackerLine).join('\n');
    final text = '$title\n$body';
    if (Notifications.tracking && text == _trackerShown) return;
    // Android refuses to start it from the background.
    if (!Notifications.tracking && !_visible && !leaving) return;
    final ok = await Notifications.track(title, body, route: one != null ? matchRoute(one.id, one.leagueSlug) : '/');
    if (ok) _trackerShown = text;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
