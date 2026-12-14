import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import '../../app/theme.dart';
import '../../core/links.dart';
import '../../core/i18n.dart';

/// Origin sent to YouTube. Embedded players in apps must identify themselves with
/// an https:// + package name Referer, otherwise YouTube refuses to play (error 152/153).
const _origin = 'https://com.josport.josport';

/// The official YouTube player (IFrame API) inside a WebView, with fullscreen support.
class YoutubeEmbed extends StatefulWidget {
  const YoutubeEmbed({super.key, required this.videoId, required this.watchUrl, this.thumbnail});
  final String videoId;
  final String watchUrl;
  final String? thumbnail;

  @override
  State<YoutubeEmbed> createState() => _YoutubeEmbedState();
}

/// Videos whose owner forbids playing them outside YouTube (found while playing): they open in YouTube
/// straight away next time.
final blockedEmbeds = <String>{};

class _YoutubeEmbedState extends State<YoutubeEmbed> {
  late final WebViewController _web;
  Timer? _slowTimer;
  bool _ready = false;
  bool _slow = false; // loading takes long: say so and offer a YouTube shortcut
  int? _error; // YouTube player error code, -2 when the YouTube script cannot load
  String _diag = '';
  bool _fullscreen = false;

  @override
  void initState() {
    super.initState();
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.black)
      ..addJavaScriptChannel('JoSport', onMessageReceived: (m) => _onMessage(m.message))
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (req) {
            // Our page and the player frames stay inside; anything else (YouTube logo, links) opens outside.
            if (!req.isMainFrame || req.url.startsWith(_origin) || req.url.startsWith('about:')) {
              return NavigationDecision.navigate;
            }
            openUrl(context, req.url);
            return NavigationDecision.prevent;
          },
        ),
      );
    final platform = _web.platform;
    if (platform is AndroidWebViewController) {
      platform.setMediaPlaybackRequiresUserGesture(false);
      platform.setCustomWidgetCallbacks(onShowCustomWidget: _enterFullscreen, onHideCustomWidget: _exitFullscreen);
    }
    _load();
    _checkEmbeddable();
  }

  void _load() {
    _slowTimer?.cancel();
    // Slow networks (and a phone that purges caches) can need a long time: never give up on a timer,
    // only say it is slow and offer YouTube after a while.
    _slowTimer = Timer(const Duration(seconds: 10), () {
      if (mounted && !_ready) setState(() => _slow = true);
    });
    _web.loadHtmlString(_html(widget.videoId), baseUrl: '$_origin/');
  }

  /// oEmbed answers in a few hundred bytes whether the channel allows embedding (401/403 when not,
  /// 404 for private or removed videos), long before the player itself has loaded on a slow network.
  Future<void> _checkEmbeddable() async {
    final watch = Uri.encodeComponent('https://www.youtube.com/watch?v=${widget.videoId}');
    try {
      final res = await http
          .get(Uri.parse('https://www.youtube.com/oembed?url=$watch&format=json'))
          .timeout(const Duration(seconds: 15));
      if (!mounted || _ready || _error != null) return;
      final code = switch (res.statusCode) {
        401 || 403 => 150,
        404 => 100,
        _ => null,
      };
      if (code != null) {
        _slowTimer?.cancel();
        _web.loadHtmlString(tr('<html><body style="background:#000"></body></html>'), baseUrl: '$_origin/');
        _fail(code);
      }
    } catch (_) {
      // Unknown: let the player decide.
    }
  }

  /// The owner forbids playing it here (101, 150, 152, 153): straight to YouTube, which plays it.
  void _fail(int code) {
    setState(() => _error = code);
    if (code == 101 || code == 150 || code == 152 || code == 153) {
      if (blockedEmbeds.add(widget.videoId)) openUrl(context, widget.watchUrl);
    }
  }

  void _onMessage(String msg) {
    if (!mounted) return;
    debugPrint('YoutubeEmbed: $msg');
    if (msg == 'ready' || msg == 'state:1' || msg == 'state:3') {
      _slowTimer?.cancel();
      if (!_ready) setState(() => _ready = true);
    } else if (msg.startsWith('error:')) {
      _slowTimer?.cancel();
      _fail(int.tryParse(msg.substring(6)) ?? 0);
    } else if (msg == 'apifail') {
      _slowTimer?.cancel();
      setState(() => _error = -2);
    } else if (msg.startsWith('jserr:')) {
      _diag = msg.substring(6);
    }
  }

  void _enterFullscreen(Widget view, void Function() onHidden) {
    if (_fullscreen) return;
    _fullscreen = true;
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    SystemChrome.setPreferredOrientations([DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
    Navigator.of(context, rootNavigator: true).push(
      PageRouteBuilder<void>(
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
        pageBuilder: (_, _, _) => PopScope(
          onPopInvokedWithResult: (didPop, _) {
            // Android back while fullscreen: tell the player, then restore the screen.
            if (didPop && _fullscreen) {
              _fullscreen = false;
              onHidden();
              _restoreScreen();
            }
          },
          child: ColoredBox(
            color: Colors.black,
            child: SizedBox.expand(child: view),
          ),
        ),
      ),
    );
  }

  void _exitFullscreen() {
    if (!_fullscreen) return;
    _fullscreen = false;
    Navigator.of(context, rootNavigator: true).pop();
    _restoreScreen();
  }

  void _restoreScreen() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations(const []);
  }

  @override
  void dispose() {
    _slowTimer?.cancel();
    if (_fullscreen) _restoreScreen();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) return _fallback();
    return Stack(
      fit: StackFit.expand,
      children: [
        WebViewWidget(controller: _web),
        if (!_ready) ...[
          IgnorePointer(
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (widget.thumbnail != null) CachedNetworkImage(imageUrl: widget.thumbnail!, fit: BoxFit.cover),
                ColoredBox(color: _slow ? const Color(0xB3000000) : const Color(0x88000000)),
              ],
            ),
          ),
          Center(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(
                    width: 34,
                    height: 34,
                    child: CircularProgressIndicator(color: AppColors.accent, strokeWidth: 3),
                  ),
                  if (_slow) ...[
                    const SizedBox(height: 12),
                    Text(
                      tr('Connexion lente à YouTube, le lecteur se charge…'),
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 10),
                    YoutubeButton(url: widget.watchUrl, compact: true, label: tr('Ouvrir dans YouTube')),
                  ],
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  /// Shown when the channel forbids embedding (101/150/152/153) or the player never starts.
  Widget _fallback() {
    final blocked = _error == 101 || _error == 150 || _error == 152 || _error == 153;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (widget.thumbnail != null) CachedNetworkImage(imageUrl: widget.thumbnail!, fit: BoxFit.cover),
        const ColoredBox(color: Color(0xCC000000)),
        Center(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  blocked
                      ? tr(
                          'Cette vidéo se regarde uniquement sur YouTube (choix de la chaîne ou droits de diffusion dans ton pays).',
                        )
                      : _error == 100
                      ? tr('Vidéo privée ou retirée par la chaîne.')
                      : tr('Lecture impossible dans l’app pour le moment (code {0}{1}).', [
                          _error ?? '?',
                          _diag.isEmpty ? '' : ' · $_diag',
                        ]),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!blocked) ...[
                      OutlinedButton(
                        onPressed: () {
                          setState(() {
                            _error = null;
                            _ready = false;
                            _slow = false;
                          });
                          _load();
                        },
                        child: Text(tr('Réessayer')),
                      ),
                      const SizedBox(width: 10),
                    ],
                    YoutubeButton(url: widget.watchUrl, compact: true),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

String _html(String id) =>
    '''
<!DOCTYPE html><html><head>
<meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1, user-scalable=no">
<link rel="preconnect" href="https://www.youtube.com"><link rel="preconnect" href="https://i.ytimg.com">
<link rel="preconnect" href="https://www.google.com">
<style>html,body{margin:0;padding:0;height:100%;background:#000;overflow:hidden}#p{position:absolute;inset:0;width:100%;height:100%}</style>
</head><body><div id="p"></div>
<script>
window.onerror=function(m){try{JoSport.postMessage('jserr:'+String(m).substring(0,80));}catch(e){}};
</script>
<script src="https://www.youtube.com/iframe_api" onerror="JoSport.postMessage('apifail')"></script>
<script>
function onYouTubeIframeAPIReady(){
  JoSport.postMessage('api');
  new YT.Player('p',{width:'100%',height:'100%',videoId:'$id',
    playerVars:{autoplay:1,playsinline:1,rel:0,fs:1,origin:'$_origin'},
    events:{
      onReady:function(e){JoSport.postMessage('ready');e.target.playVideo();},
      onError:function(e){JoSport.postMessage('error:'+e.data);},
      onStateChange:function(e){JoSport.postMessage('state:'+e.data);}
    }});
}
</script></body></html>
''';

/// YouTube's play-button mark, used to link to youtube.com.
class YoutubeLogo extends StatelessWidget {
  const YoutubeLogo({super.key, this.height = 20});
  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: height * 1.42,
      height: height,
      decoration: BoxDecoration(color: const Color(0xFFFF0000), borderRadius: BorderRadius.circular(height * 0.28)),
      child: Icon(Icons.play_arrow_rounded, color: Colors.white, size: height * 0.82),
    );
  }
}

/// "Regarder sur YouTube" button with the YouTube mark.
class YoutubeButton extends StatelessWidget {
  const YoutubeButton({super.key, required this.url, this.compact = false, this.label});
  final String url;
  final bool compact;
  final String? label;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(compact ? 12 : 14),
      child: InkWell(
        borderRadius: BorderRadius.circular(compact ? 12 : 14),
        onTap: () => openUrl(context, url),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: compact ? 12 : 16, vertical: compact ? 9 : 13),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              YoutubeLogo(height: compact ? 16 : 20),
              SizedBox(width: compact ? 8 : 10),
              Text(
                label ?? tr('Regarder sur YouTube'),
                style: TextStyle(
                  color: const Color(0xFF0F0F0F),
                  fontWeight: FontWeight.w800,
                  fontSize: compact ? 13 : 14.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
