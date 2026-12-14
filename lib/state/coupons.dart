import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/notifications.dart';
import '../data/coupons.dart';
import '../data/models.dart';
import 'alert_prefs.dart';
import 'providers.dart';

/// JoSport's own coupons, saved on the phone: made once per day from the predictions (and never changed
/// afterwards, so the record is honest), then settled from the final scores.
class CouponsNotifier extends Notifier<List<Coupon>> {
  static const _key = 'coupons_v1';

  /// Coupons are kept this long.
  static const keep = Duration(days: 60);

  @override
  List<Coupon> build() {
    final raw = ref.read(prefsProvider).getString(_key);
    if (raw == null) return const [];
    try {
      final since = DateTime.now().subtract(keep);
      return [for (final e in jsonDecode(raw) as List) Coupon.fromJson((e as Map).cast())]
          .where((c) => c.day.isAfter(since))
          .toList();
    } on Object {
      return const [];
    }
  }

  void _save(List<Coupon> list) {
    state = list;
    ref.read(prefsProvider).setString(_key, jsonEncode([for (final c in list) c.toJson()]));
  }

  bool hasDay(DateTime day) => state.any((c) => c.day == day);

  /// Makes the coupons of [day] if it has none yet and is not over. True when some were made.
  Future<bool> ensure(DateTime day) async {
    final now = DateTime.now();
    if (hasDay(day) || day.isBefore(DateTime(now.year, now.month, now.day))) return false;
    final made = buildCoupons(day, await predictionsOf(await api.matchesOfDay(day)), DateTime.now());
    if (made.isEmpty || hasDay(day)) return false;
    _save([...state, ...made]);
    return true;
  }

  /// Settles the legs whose match should be over; notifies won and lost coupons (when [notify]).
  Future<void> settle({required bool notify}) async {
    if (_settling) return;
    _settling = true;
    try {
      await _settle(notify);
    } finally {
      _settling = false;
    }
  }

  bool _settling = false;

  Future<void> _settle(bool notify) async {
    final now = DateTime.now();
    final due = {
      for (final c in state)
        for (final l in c.legs)
          if (l.result == LegResult.pending && now.difference(l.date) > const Duration(minutes: 105)) l.matchId,
    };
    if (due.isEmpty) return;
    final results = <String, MatchSummary>{};
    await Future.wait(
      due.map((id) async {
        try {
          results[id] = await api.event(id);
        } on Object {
          // Next time.
        }
      }),
    );
    if (results.isEmpty) return;
    var changed = false;
    final updated = [
      for (final c in state)
        () {
          final legs = [
            for (final l in c.legs)
              if (l.result == LegResult.pending && results[l.matchId] != null)
                settleLeg(l, results[l.matchId]!) ?? l
              else
                l,
          ];
          if (legs.indexed.every((x) => identical(x.$2, c.legs[x.$1]))) return c;
          changed = true;
          return c.copyWith(legs: legs);
        }(),
    ];
    if (!changed) return;
    final alerts = ref.read(alertSettingsProvider).coupons;
    final out = <Coupon>[];
    for (final c in updated) {
      if (c.status == CouponStatus.pending || c.notified) {
        out.add(c);
        continue;
      }
      if (notify && alerts) await Notifications.post(couponAlert(c));
      out.add(c.copyWith(notified: true));
    }
    _save(out);
  }
}

final couponsProvider = NotifierProvider<CouponsNotifier, List<Coupon>>(CouponsNotifier.new);
