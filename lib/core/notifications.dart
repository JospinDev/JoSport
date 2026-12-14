import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../data/alerts.dart';

/// Local notifications, shown now (goals) or scheduled with the phone's alarms (kick-offs, free lives,
/// daily picks): scheduled ones ring even when JoSport is closed, with no server.
class Notifications {
  Notifications._();
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;
  static bool _exact = false;
  static bool _tracking = false;

  /// The live tracker's notification, kept while followed matches are played.
  static final trackerId = notifId('tracker');

  /// Opens the page a tapped notification carries ("/match/1?league=eng.1", "/live"…).
  static void Function(String route)? onOpen;

  static Future<void> init() async {
    if (_ready) return;
    try {
      await _plugin.initialize(
        settings: const InitializationSettings(android: AndroidInitializationSettings('ic_stat_josport')),
        onDidReceiveNotificationResponse: (r) {
          final route = r.payload;
          if (route != null && route.isNotEmpty) onOpen?.call(route);
        },
      );
      _exact = await _android?.canScheduleExactNotifications() ?? false;
      _ready = true;
    } on Object catch (e) {
      debugPrint('Notifications indisponibles : $e');
    }
  }

  static bool get ready => _ready;

  /// Page of the notification that started the app, if one did.
  static Future<String?> launchRoute() async {
    if (!_ready) return null;
    final d = await _plugin.getNotificationAppLaunchDetails();
    return d?.didNotificationLaunchApp == true ? d?.notificationResponse?.payload : null;
  }

  static AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  /// Android 13+ asks the user once; true when notifications are allowed.
  static Future<bool> requestPermission() async =>
      _ready && (await _android?.requestNotificationsPermission() ?? false);
  static Future<bool> enabled() async => _ready && (await _android?.areNotificationsEnabled() ?? false);

  static AndroidNotificationDetails _details(AlertKind k, String body, {bool ongoing = false}) =>
      AndroidNotificationDetails(
        k.channelId,
        k.label,
        channelDescription: k.description,
        importance: const [Importance.low, Importance.defaultImportance, Importance.high][k.level],
        priority: const [Priority.low, Priority.defaultPriority, Priority.high][k.level],
        color: const Color(0xFF00E58F),
        category: switch (k) {
          AlertKind.picks => AndroidNotificationCategory.recommendation,
          AlertKind.tracking => AndroidNotificationCategory.status,
          _ => AndroidNotificationCategory.event,
        },
        styleInformation: BigTextStyleInformation(body),
        ongoing: ongoing,
        autoCancel: !ongoing,
        onlyAlertOnce: ongoing,
        showWhen: !ongoing,
      );

  /// Shows [a] now, or at [Alert.at] (nothing when that is past). Scheduled ones ring even if JoSport is
  /// closed or the phone restarted: exact alarms when Android allows them, else maybe a little late.
  static Future<void> post(Alert a) async {
    if (!_ready) return;
    final details = NotificationDetails(android: _details(a.kind, a.body));
    final at = a.at;
    if (at == null) {
      return _plugin.show(id: a.id, title: a.title, body: a.body, notificationDetails: details, payload: a.route);
    }
    if (!at.isAfter(DateTime.now())) return;
    Future<void> schedule(AndroidScheduleMode mode) => _plugin.zonedSchedule(
      id: a.id,
      scheduledDate: tz.TZDateTime.from(at.toUtc(), tz.UTC),
      notificationDetails: details,
      androidScheduleMode: mode,
      title: a.title,
      body: a.body,
      payload: a.route,
    );
    if (_exact) {
      try {
        return await schedule(AndroidScheduleMode.exactAllowWhileIdle);
      } on PlatformException {
        _exact = false; // permission withdrawn in the settings
      }
    }
    await schedule(AndroidScheduleMode.inexactAllowWhileIdle);
  }

  static Future<void> cancel(int id) async {
    if (_ready) await _plugin.cancel(id: id);
  }

  static Future<List<PendingNotificationRequest>> pending() async =>
      _ready ? _plugin.pendingNotificationRequests() : const [];

  /// The live tracker: a silent notification with the scores of the followed matches being played. It runs
  /// as a foreground service so that Android keeps JoSport awake in the background, to see the goals.
  /// Android only lets it start while the app is on screen (or has just left it): false when refused.
  static Future<bool> track(String title, String body, {String? route}) async {
    final android = _android;
    if (!_ready || android == null) return false;
    final details = _details(AlertKind.tracking, body, ongoing: true);
    try {
      if (_tracking) {
        await _plugin.show(
          id: trackerId,
          title: title,
          body: body,
          notificationDetails: NotificationDetails(android: details),
          payload: route,
        );
      } else {
        await android.startForegroundService(
          id: trackerId,
          title: title,
          body: body,
          notificationDetails: details,
          payload: route,
          startType: AndroidServiceStartType.startNotSticky,
          foregroundServiceTypes: {AndroidServiceForegroundType.foregroundServiceTypeSpecialUse},
        );
        _tracking = true;
      }
      return true;
    } on PlatformException catch (e) {
      debugPrint('Suivi en direct refusé : $e');
      return false;
    }
  }

  static bool get tracking => _tracking;

  static Future<void> stopTracking() async {
    if (!_tracking) return;
    _tracking = false;
    try {
      await _android?.stopForegroundService();
      await _plugin.cancel(id: trackerId);
    } on PlatformException {
      // Already stopped.
    }
  }
}
