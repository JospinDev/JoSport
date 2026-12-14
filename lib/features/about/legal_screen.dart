import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../core/updater.dart';

enum LegalPage { privacy, terms }

/// Politique de confidentialité and Conditions d'utilisation.
class LegalScreen extends StatelessWidget {
  const LegalScreen({super.key, required this.page});
  final LegalPage page;

  @override
  Widget build(BuildContext context) {
    final (title, sections) = switch (page) {
      LegalPage.privacy => ('Politique de confidentialité', _privacy),
      LegalPage.terms => ('Conditions d’utilisation', _terms),
    };
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          const Text('Mise à jour : 14 décembre 2026', style: TextStyle(color: AppColors.textFaint, fontSize: 12.5)),
          for (final (h, body) in sections) ...[
            const SizedBox(height: 20),
            Text(
              h,
              style: const TextStyle(color: AppColors.text, fontSize: 16, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(body, style: const TextStyle(color: AppColors.textDim, fontSize: 14, height: 1.5)),
          ],
        ],
      ),
    );
  }
}

const _privacy = [
  (
    'En bref',
    'JoSport n’a pas de compte utilisateur et ne collecte aucune donnée personnelle. Pas de publicité, pas de '
        'traçage, rien n’est revendu.',
  ),
  (
    'Ce qui reste sur ton téléphone',
    'Tes équipes favorites, les matchs que tu suis, tes réglages de notifications, les coupons et leur bilan. '
        'Ces informations sont enregistrées uniquement sur ton téléphone. Elles sont effacées si tu désinstalles '
        'l’application ou si tu effaces ses données.',
  ),
  (
    'Connexions à Internet',
    'Pour afficher les scores, les vidéos et les photos, l’application les télécharge depuis des services '
        'publics. Elle vérifie aussi les nouvelles versions sur la page GitHub de JoSport. Comme pour tout site '
        'web, ces services voient l’adresse IP de ta connexion, mais JoSport ne leur envoie aucune information sur '
        'toi.',
  ),
  (
    'Notifications',
    'Les rappels, les buts et les résultats de coupons sont préparés sur ton téléphone. Tu peux les régler ou '
        'les couper dans Paramètres › Notifications, ou dans les réglages Android.',
  ),
  (
    'Soutien',
    'Les dons par Lumicash, Bancobu eNoti ou USDT se font en dehors de l’application. JoSport ne voit et ne '
        'garde aucune information de paiement.',
  ),
  ('Contact', 'Pour toute question : $projectPage'),
];

const _terms = [
  (
    'Utilisation',
    'JoSport est gratuit et fourni pour ton usage personnel. En l’utilisant, tu acceptes ces conditions.',
  ),
  (
    'Informations sportives',
    'Les scores, compositions, statistiques et classements sont donnés à titre indicatif. Ils peuvent être '
        'en retard, incomplets ou contenir des erreurs.',
  ),
  (
    'Pronos et coupons',
    'Les pronos et les coupons sont des estimations calculées automatiquement, sans aucune garantie de résultat. '
        'Ce ne sont pas des conseils financiers. JoSport ne prend aucun pari et n’utilise pas d’argent réel. Ces '
        'fonctions sont réservées aux personnes majeures (18 ans et plus). Si tu paries, fais-le de façon '
        'responsable et ne mise que ce que tu peux te permettre de perdre.',
  ),
  (
    'Vidéos',
    'Les vidéos appartiennent à leurs auteurs et sont lues avec leur lecteur officiel. Certaines peuvent être '
        'indisponibles selon ton pays.',
  ),
  (
    'Responsabilité',
    'JoSport est fourni « tel quel ». Son auteur ne peut pas être tenu responsable d’une perte liée à '
        'l’utilisation des informations affichées, ni d’une interruption du service.',
  ),
  (
    'Évolution',
    'L’application et ces conditions peuvent changer. La date en haut de cette page indique la dernière mise '
        'à jour.',
  ),
  ('Contact', 'Pour toute question : $projectPage'),
];
