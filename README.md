# JoSport

Application Android de football, gratuite et sans publicité.

- **Scores en direct** : buts, compositions, statistiques, classements, équipes et joueurs
- **Résumés vidéo** des matchs, à regarder dans l'app
- **Pronos du jour** et **coupons** (Sûr, Équilibré, Audacieux), notés automatiquement, avec le bilan de la semaine et du mois
- **Alertes** : coups d'envoi, buts, scores finaux, coupons gagnés ou perdus
- **Widget** pour l'écran d'accueil avec les scores de tes équipes
- **Partage en image** des matchs, coupons et bilans

## Télécharger

Dernière version : **[Releases](https://github.com/JospinDev/JoSport/releases/latest)** → télécharge le fichier `.apk`
et ouvre-le sur ton téléphone (autorise l'installation si Android le demande). L'app te propose ensuite
elle-même les nouvelles versions.

> Les pronos et coupons sont des estimations, sans garantie. JoSport ne prend aucun pari et n'utilise pas
> d'argent réel. Réservé aux plus de 18 ans.

## Développement

```bash
flutter pub get
flutter run
dart run tool/check_api.dart     # vérifie les sources en ligne
```

Publier une version : augmenter `version:` dans `pubspec.yaml`, écrire `release_notes.md`, puis
`powershell -ExecutionPolicy Bypass -File tool/release.ps1`.
