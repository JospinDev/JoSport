import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// Opens a link in the matching app (YouTube…) or the browser.
Future<void> openUrl(BuildContext context, String url) async {
  var ok = false;
  try {
    ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  } on Object {
    ok = false;
  }
  if (!ok && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Impossible d'ouvrir le lien.")));
  }
}

String youtubeSearch(String query) => 'https://www.youtube.com/results?search_query=${Uri.encodeQueryComponent(query)}';
