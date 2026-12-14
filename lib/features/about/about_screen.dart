import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../app/intro.dart';
import '../../app/theme.dart';
import '../../core/updater.dart';
import '../alerts/alerts_sheet.dart';
import '../share/share_card.dart';
import 'update_sheet.dart';

/// Where people can support JoSport: mobile money number, and a USDT (BEP20) address (hidden while empty).
const supportPhone = '+257 65 80 55 06';
const supportUsdtBep20 = '0xbfc665a76b998ae56752a6c1a873b0b9f4df128e';

/// Paramètres: alerts, teams, updates, sharing, support, and the app's information pages.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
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
    const divider = Divider(color: AppColors.border, height: 1, indent: 56);
    return Scaffold(
      appBar: AppBar(title: const Text('Paramètres')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          _Card(
            children: [
              ListTile(
                contentPadding: const EdgeInsets.fromLTRB(14, 6, 12, 6),
                leading: const LogoMark(size: 40),
                title: const Text(
                  'JoSport',
                  style: TextStyle(color: AppColors.text, fontSize: 17, fontWeight: FontWeight.w900),
                ),
                subtitle: Text(
                  _version == null ? 'Tout le foot au même endroit' : 'Version $_version',
                  style: const TextStyle(color: AppColors.textDim, fontSize: 12.5),
                ),
                trailing: const Icon(Icons.chevron_right_rounded, color: AppColors.textFaint),
                onTap: () => context.push('/about'),
              ),
            ],
          ),
          const _Section('Général'),
          _Card(
            children: [
              _Tile(
                Icons.notifications_none_rounded,
                'Notifications',
                'Coups d’envoi, buts, pronos, coupons',
                () => showAlertsSheet(context),
              ),
              divider,
              _Tile(
                Icons.star_outline_rounded,
                'Mes équipes',
                'Choisir et gérer tes favoris',
                () => context.go('/favorites'),
              ),
              divider,
              _Tile(Icons.auto_awesome_outlined, 'Revoir le guide de démarrage', null, () => context.push('/welcome')),
            ],
          ),
          const _Section('Application'),
          _Card(
            children: [
              _Tile(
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
              divider,
              _Tile(
                Icons.share_rounded,
                'Partager JoSport',
                'Envoie l’application à tes amis',
                () => showShareSheet(context, card: const PromoShareCard(), text: promoShareText, fileName: 'josport'),
              ),
            ],
          ),
          const SizedBox(height: 20),
          const SupportCard(),
          const _Section('Informations'),
          _Card(
            children: [
              _Tile(Icons.info_outline_rounded, 'À propos de JoSport', null, () => context.push('/about')),
              divider,
              _Tile(
                Icons.privacy_tip_outlined,
                'Politique de confidentialité',
                null,
                () => context.push('/legal/privacy'),
              ),
              divider,
              _Tile(Icons.gavel_rounded, 'Conditions d’utilisation', null, () => context.push('/legal/terms')),
            ],
          ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title);
  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(6, 20, 6, 8),
    child: Text(
      title.toUpperCase(),
      style: const TextStyle(color: AppColors.textDim, fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 0.6),
    ),
  );
}

class _Card extends StatelessWidget {
  const _Card({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: AppColors.border),
    ),
    clipBehavior: Clip.antiAlias,
    child: Material(
      color: Colors.transparent,
      child: Column(children: children),
    ),
  );
}

class _Tile extends StatelessWidget {
  const _Tile(this.icon, this.title, this.subtitle, this.onTap, {this.trailing});
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => ListTile(
    leading: Icon(icon, color: AppColors.accent),
    title: Text(
      title,
      style: const TextStyle(color: AppColors.text, fontWeight: FontWeight.w700),
    ),
    subtitle: subtitle == null
        ? null
        : Text(subtitle!, style: const TextStyle(color: AppColors.textDim, fontSize: 12.5)),
    trailing: trailing ?? (onTap == null ? null : const Icon(Icons.chevron_right_rounded, color: AppColors.textFaint)),
    onTap: onTap,
  );
}

/// À propos: what JoSport is, its version, responsible play.
class AboutScreen extends StatefulWidget {
  const AboutScreen({super.key});

  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends State<AboutScreen> {
  String? _version;

  @override
  void initState() {
    super.initState();
    Updater.currentVersion().then((v) {
      if (mounted) setState(() => _version = v);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('À propos')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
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
              _version == null ? '' : 'Version $_version',
              style: const TextStyle(color: AppColors.textDim, fontSize: 14),
            ),
          ),
          const SizedBox(height: 22),
          const Text(
            'JoSport réunit tout le foot au même endroit : scores en direct, compositions, statistiques, '
            'classements, résumés vidéo, pronos et coupons du jour, alertes et widget pour l’écran d’accueil.\n\n'
            'L’application est gratuite, sans publicité et sans compte : tes favoris, tes réglages et tes coupons '
            'restent sur ton téléphone.',
            style: TextStyle(color: AppColors.text, fontSize: 14.5, height: 1.5),
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.border),
            ),
            child: const Row(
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
          const SizedBox(height: 24),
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

/// "Soutenir JoSport": mobile money (Lumicash, Bancobu eNoti) and USDT on BNB Smart Chain.
class SupportCard extends StatelessWidget {
  const SupportCard({super.key});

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
          const Row(
            children: [
              Icon(Icons.favorite_rounded, color: AppColors.live, size: 20),
              SizedBox(width: 8),
              Text(
                'Soutenir JoSport',
                style: TextStyle(color: AppColors.text, fontSize: 16, fontWeight: FontWeight.w800),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'JoSport est gratuit et sans publicité. Si l’app te plaît, un petit soutien m’aide à la faire grandir. '
            'Merci !',
            style: TextStyle(color: AppColors.textDim, fontSize: 13, height: 1.4),
          ),
          const SizedBox(height: 14),
          const _PayLine(
            icon: Icons.phone_android_rounded,
            color: AppColors.accent,
            title: 'Lumicash · Bancobu eNoti',
            value: supportPhone,
            copy: '+25765805506',
            copied: 'Numéro copié',
          ),
          if (supportUsdtBep20.isNotEmpty) ...[
            const SizedBox(height: 10),
            _PayLine(
              icon: Icons.currency_bitcoin_rounded,
              color: const Color(0xFF26A17B),
              title: 'USDT · réseau BEP20 (BNB Smart Chain)',
              value: '${supportUsdtBep20.substring(0, 8)}…${supportUsdtBep20.substring(supportUsdtBep20.length - 6)}',
              copy: supportUsdtBep20,
              copied: 'Adresse USDT copiée',
              onQr: () => _showQr(context),
            ),
            const SizedBox(height: 8),
            const Text(
              'Envoie uniquement de l’USDT sur le réseau BEP20 : un autre réseau ou une autre monnaie serait perdu.',
              style: TextStyle(color: AppColors.yellow, fontSize: 11.5, height: 1.35),
            ),
          ],
        ],
      ),
    );
  }

  void _showQr(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text('USDT · BEP20', style: TextStyle(color: AppColors.text)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
              child: QrImageView(data: supportUsdtBep20, size: 220, backgroundColor: Colors.white),
            ),
            const SizedBox(height: 12),
            SelectableText(
              supportUsdtBep20,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textDim, fontSize: 12),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Clipboard.setData(const ClipboardData(text: supportUsdtBep20));
              Navigator.of(ctx).pop();
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Adresse USDT copiée')));
            },
            child: const Text('Copier', style: TextStyle(color: AppColors.accent)),
          ),
        ],
      ),
    );
  }
}

class _PayLine extends StatelessWidget {
  const _PayLine({
    required this.icon,
    required this.color,
    required this.title,
    required this.value,
    required this.copy,
    required this.copied,
    this.onQr,
  });
  final IconData icon;
  final Color color;
  final String title, value, copy, copied;
  final VoidCallback? onQr;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
      decoration: BoxDecoration(color: AppColors.surface2, borderRadius: BorderRadius.circular(14)),
      child: Row(
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(color: AppColors.textDim, fontSize: 12)),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: const TextStyle(color: AppColors.text, fontSize: 16, fontWeight: FontWeight.w800),
                ),
              ],
            ),
          ),
          if (onQr != null)
            IconButton(
              tooltip: 'QR code',
              onPressed: onQr,
              icon: const Icon(Icons.qr_code_rounded, color: AppColors.textDim),
            ),
          IconButton(
            tooltip: 'Copier',
            onPressed: () {
              Clipboard.setData(ClipboardData(text: copy));
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(copied)));
            },
            icon: const Icon(Icons.copy_rounded, color: AppColors.accent),
          ),
        ],
      ),
    );
  }
}
