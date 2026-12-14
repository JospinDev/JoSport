import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';

import '../core/i18n.dart';

/// The GitHub repository whose releases carry JoSport's APK.
const githubRepo = 'JospinDev/JoSport';

/// The project's page (contact, issues).
const projectPage = 'https://github.com/$githubRepo';

/// Page where anyone can download the latest APK (shared by "Partager JoSport").
const downloadPage = 'https://github.com/$githubRepo/releases/latest';

/// A published version: "v1.2.0" release with a .apk asset.
class AppRelease {
  const AppRelease({required this.version, required this.notes, required this.apkUrl, required this.size});
  final String version;
  final String notes;
  final String apkUrl;
  final int size;
}

/// Checks GitHub for a newer JoSport, downloads it and hands it to Android's installer.
class Updater {
  static const _channel = MethodChannel('josport/update');

  static Future<String> currentVersion() async => (await PackageInfo.fromPlatform()).version;

  /// The latest release with an APK, or null (none yet, offline).
  static Future<AppRelease?> latest() async {
    final res = await http
        .get(
          Uri.parse('https://api.github.com/repos/$githubRepo/releases/latest'),
          headers: {'Accept': 'application/vnd.github+json', 'User-Agent': 'JoSport-app'},
        )
        .timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) return null;
    final j = jsonDecode(res.body) as Map<String, dynamic>;
    final apk = (j['assets'] as List? ?? const [])
        .cast<Map<String, dynamic>>()
        .where((a) => '${a['name']}'.toLowerCase().endsWith('.apk'))
        .firstOrNull;
    if (apk == null) return null;
    return AppRelease(
      version: '${j['tag_name']}'.replaceFirst(RegExp('^v'), ''),
      notes: '${j['body'] ?? ''}'.trim(),
      apkUrl: '${apk['browser_download_url']}',
      size: (apk['size'] as num?)?.toInt() ?? 0,
    );
  }

  /// True when version [a] ("1.10.0") is above [b] ("1.9.2").
  static bool newer(String a, String b) {
    List<int> parts(String v) => [for (final p in v.split(RegExp(r'[.+-]')).take(3)) int.tryParse(p) ?? 0];
    final x = parts(a), y = parts(b);
    for (var i = 0; i < 3; i++) {
      final d = (i < x.length ? x[i] : 0) - (i < y.length ? y[i] : 0);
      if (d != 0) return d > 0;
    }
    return false;
  }

  /// Downloads the APK ([onProgress] from 0 to 1), then opens the installer.
  /// Returns "permission" when Android first asks to allow installs from JoSport (then try again).
  static Future<String> install(AppRelease r, void Function(double) onProgress) async {
    final path = (await _channel.invokeMethod<String>('apkPath'))!;
    final file = File(path);
    final client = http.Client();
    try {
      final res = await client.send(http.Request('GET', Uri.parse(r.apkUrl)));
      if (res.statusCode != 200) throw HttpException('HTTP ${res.statusCode}');
      final total = res.contentLength ?? r.size;
      final sink = file.openWrite();
      var got = 0;
      try {
        await for (final chunk in res.stream) {
          sink.add(chunk);
          got += chunk.length;
          if (total > 0) onProgress(got / total);
        }
      } finally {
        await sink.close();
      }
      if (total > 0 && got < total) throw HttpException(tr('Téléchargement incomplet'));
    } finally {
      client.close();
    }
    return await _channel.invokeMethod<String>('install', {'path': path}) ?? 'ok';
  }
}
