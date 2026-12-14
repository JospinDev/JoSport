import 'dart:async';
import 'dart:convert';
import 'dart:isolate';

import 'package:http/http.dart' as http;

import '../core/i18n.dart';

class ApiException implements Exception {
  ApiException(this.message);
  final String message;
  @override
  String toString() => message;
}

class _Entry {
  _Entry(this.time, this.data);
  final DateTime time;
  final Object? data;
}

/// Small HTTP client with an in-memory cache.
/// When the network fails, the last good response is returned (offline friendly).
class HttpJson {
  HttpJson._();
  static final instance = HttpJson._();

  final http.Client _client = http.Client();
  final Map<String, _Entry> _cache = {};
  final Map<String, Future<Object?>> _inFlight = {};

  static const _headers = {
    'Accept': 'application/json, text/xml;q=0.9, */*;q=0.8',
    'User-Agent': 'Mozilla/5.0 (Linux; Android 14) JoSport/1.0',
  };

  /// Big answers (a day of every competition is several MB) are decoded on another thread: the app's
  /// Dart code shares Android's main thread, and a long decode there freezes the screen.
  Future<dynamic> json(String url, {Duration ttl = const Duration(seconds: 30)}) =>
      _get(url, ttl, (body) => body.length > 60000 ? Isolate.run(() => jsonDecode(body)) : jsonDecode(body));

  Future<String> text(String url, {Duration ttl = const Duration(minutes: 10)}) async =>
      (await _get(url, ttl, (body) => body)) as String;

  /// A big page read once, not kept in memory (the caller keeps what it needs from it).
  Future<String> page(String url, {Duration timeout = const Duration(seconds: 30)}) async {
    try {
      final res = await _client.get(Uri.parse(url), headers: const {'User-Agent': 'Mozilla/5.0'}).timeout(timeout);
      if (res.statusCode != 200) throw ApiException(tr('Le serveur a répondu {0}.', [res.statusCode]));
      return utf8.decode(res.bodyBytes, allowMalformed: true);
    } on ApiException {
      rethrow;
    } catch (_) {
      throw ApiException(tr('Connexion impossible. Vérifie ta connexion internet.'));
    }
  }

  Future<Object?> _get(String url, Duration ttl, FutureOr<Object?> Function(String) parse) {
    final hit = _cache[url];
    if (hit != null && DateTime.now().difference(hit.time) < ttl) {
      return Future.value(hit.data);
    }
    // Block body: returning the removed future from whenComplete would make it wait on itself.
    return _inFlight[url] ??= _fetch(url, parse, hit).whenComplete(() {
      _inFlight.remove(url);
    });
  }

  Future<Object?> _fetch(String url, FutureOr<Object?> Function(String) parse, _Entry? stale) async {
    try {
      var res = await _client.get(Uri.parse(url), headers: _headers).timeout(const Duration(seconds: 15));
      // YouTube feeds sometimes answer 5xx for a moment: retry twice with a short pause.
      for (var attempt = 1; attempt <= 2 && res.statusCode >= 500; attempt++) {
        await Future<void>.delayed(Duration(milliseconds: 700 * attempt));
        res = await _client.get(Uri.parse(url), headers: _headers).timeout(const Duration(seconds: 15));
      }
      if (res.statusCode != 200) {
        throw ApiException(tr('Le serveur a répondu {0}.', [res.statusCode]));
      }
      final data = await parse(utf8.decode(res.bodyBytes, allowMalformed: true));
      if (data is Map && data['code'] == 400) {
        throw ApiException(tr('Données indisponibles pour le moment.'));
      }
      _cache[url] = _Entry(DateTime.now(), data);
      return data;
    } catch (e) {
      if (stale != null) return stale.data;
      if (e is ApiException) rethrow;
      throw ApiException(tr('Connexion impossible. Vérifie ta connexion internet.'));
    }
  }
}
