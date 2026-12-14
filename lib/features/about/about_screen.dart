import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/intro.dart';
import '../../app/theme.dart';
import '../../core/updater.dart';
import 'update_sheet.dart';

/// The Buy Me a Coffee page name (as in `buymeacoffee.com/name`); the button is hidden while empty.
const buyMeACoffeeUser = '';

class AboutScreen extends StatefulWidget {
  const AboutScreen({super.key});

  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends State<AboutScreen> {
  String? _version;
  bool _checking = false;
  String? _status;

  @override
  void initState() {
    super.initState();
    Updater.currentVersion().then((v) {
      if (mounted) setState(() => _version = v);
    });
  }

  Future<void> _check() async {
    setState(() {
      _checking = true;
      _status = null;
    });
    try {
      final current = _version ?? await Updater.currentVersion();
      final r = await Updater.latest();
      if (!mounted) return;
      if (r != null && Updater.newer(r.version, current)) {
        setState(() => _checking = false);
        await showUpdateSheet(context, r, current: current);
      } else {
        setState(() {
          _checking = false;
          _status = 'Tu as la dernière version.';
        });
      }
    } on Object {
      if (mounted) {
        setState(() {
          _checking = false;
          _status = 'Pas de connexion. Réessaie plus tard.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget card({required List<Widget> children}) => Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(children: children),
    );
    Widget tile(IconData icon, String title, String? subtitle, VoidCallback? onTap, {Widget? trailing}) => ListTile(
      leading: Icon(icon, color: AppColors.accent),
      title: Text(
        title,
        style: const TextStyle(color: AppColors.text, fontWeight: FontWeight.w700),
      ),
      subtitle: subtitle == null
          ? null
          : Text(subtitle, style: const TextStyle(color: AppColors.textDim, fontSize: 12.5)),
      trailing:
          trailing ?? (onTap == null ? null : const Icon(Icons.chevron_right_rounded, color: AppColors.textFaint)),
      onTap: onTap,
    );

    return Scaffold(
      appBar: AppBar(title: const Text('À propos')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          const SizedBox(height: 8),
          const Center(child: LogoMark(size: 84)),
          const SizedBox(height: 14),
          const Center(
            child: Text(
              'JoSport',
              style: TextStyle(color: AppColors.text, fontSize: 26, fontWeight: FontWeight.w900),
            ),
          ),
          const SizedBox(height: 4),
          Center(
            child: Text(
              _version == null ? 'Tout le foot au même endroit' : 'Version $_version',
              style: const TextStyle(color: AppColors.textDim, fontSize: 14),
            ),
          ),
          const SizedBox(height: 24),
          card(
            children: [
              tile(
                Icons.system_update_rounded,
                'Vérifier les mises à jour',
                _status,
                _checking ? null : _check,
                trailing: _checking
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.accent),
                      )
                    : null,
              ),
              const Divider(color: AppColors.border, height: 1, indent: 56),
              tile(
                Icons.share_rounded,
                'Partager JoSport',
                'Envoie l’application à tes amis',
                () => SharePlus.instance.share(
                  ShareParams(
                    text:
                        'JoSport : scores en direct, résumés vidéo, pronos et coupons du jour. '
                        'Télécharge l’app ici : $downloadPage',
                  ),
                ),
              ),
            ],
          ),
          if (buyMeACoffeeUser.isNotEmpty) ...[const _CoffeeCard(), const SizedBox(height: 12)],
          card(
            children: const [
              Padding(
                padding: EdgeInsets.all(16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.shield_outlined, color: AppColors.yellow, size: 22),
                    SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Jeu responsable',
                            style: TextStyle(color: AppColors.text, fontWeight: FontWeight.w700),
                          ),
                          SizedBox(height: 4),
                          Text(
                            'Les pronos et les coupons sont des estimations, sans aucune garantie. JoSport ne prend '
                            'aucun pari et n’utilise pas d’argent réel. Ne mise que ce que tu peux te permettre de '
                            'perdre. Réservé aux plus de 18 ans.',
                            style: TextStyle(color: AppColors.textDim, fontSize: 12.5, height: 1.4),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Center(
            child: Text(
              '© 2026 JoSport · Fait avec passion pour le foot',
              style: TextStyle(color: AppColors.textFaint, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}

/// "Buy me a coffee": supports the app.
class _CoffeeCard extends StatelessWidget {
  const _CoffeeCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Soutenir JoSport',
            style: TextStyle(color: AppColors.text, fontSize: 16, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          const Text(
            'JoSport est gratuit et sans publicité. Si l’app te plaît, offre-moi un café pour m’aider à la faire '
            'grandir.',
            style: TextStyle(color: AppColors.textDim, fontSize: 13, height: 1.4),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFFFDD00),
                foregroundColor: Colors.black,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: () => launchUrl(
                Uri.parse('https://buymeacoffee.com/$buyMeACoffeeUser'),
                mode: LaunchMode.externalApplication,
              ),
              icon: const Text('☕', style: TextStyle(fontSize: 20)),
              label: const Text('Buy me a coffee', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            ),
          ),
        ],
      ),
    );
  }
}
