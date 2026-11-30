# Paddock

Paddock est une application mobile de **car spotting** : photographier une voiture,
identifier son modèle, conserver la rencontre sur une carte et enrichir une
collection personnelle avec de l’XP et des badges.

Ce README décrit l’implémentation du dépôt et les compromis qu’elle implique.
Les explications de choix sont une lecture de l’architecture actuelle, pas le
résultat d’un benchmark entre toutes les solutions possibles.

## Fonctionnement général

La navigation comporte cinq entrées : **Paddock, Carte, Scanner, Succès, Profil**.
La collection, les fiches et les statistiques sont stockées localement. L’analyse
d’une nouvelle photo nécessite Internet et un fournisseur IA configuré ; le fond
de carte nécessite également un accès réseau.

Le scanner utilise la caméra arrière, propose le flash et un curseur de zoom
adapté aux limites du téléphone. Il demande une position GPS avant la capture.
L’IA fournit une identification structurée ; l’application valide cette réponse
avant d’enregistrer la rencontre. Une photo refusée ne crée pas de véhicule.

## Choix techniques et compromis

| Choix | Intérêt dans Paddock | Compromis et alternative |
| --- | --- | --- |
| **Flutter / Dart** | Partager l’interface et la logique entre Android et iOS, avec un rendu cohérent. | La caméra, le GPS et le rendu restent dépendants des plateformes. Deux applications natives offriraient davantage de contrôle spécifique, avec deux implémentations à maintenir. |
| **Riverpod** | Injecter les services et partager un état asynchrone cohérent entre collection, carte et profil. Les tests peuvent remplacer les dépendances. | Ajoute des concepts de providers et de cycle de vie ; un simple `setState` reste suffisant pour les états propres à un écran, comme le flash. |
| **GoRouter** | Déclarer les routes et séparer les écrans avec barre de navigation des parcours plein écran. | La configuration est centralisée ; une navigation impérative serait plus courte pour quelques écrans, mais disperserait les règles de navigation. |
| **SQLite via sqflite** | Conserver les données sans serveur et effectuer des écritures atomiques avec contraintes et relations. | Pas de synchronisation entre appareils. Un backend serait nécessaire pour un compte partagé, une sauvegarde distante ou des fonctions sociales. |
| **Photos dans des fichiers locaux** | Ne pas alourdir la base avec des images binaires ; SQLite ne conserve que leurs chemins. | Le nettoyage des fichiers doit être géré séparément des transactions SQL. |
| **Services IA distants** | Obtenir une identification visuelle et des caractéristiques sans entraîner ni embarquer un modèle dans l’app. | Latence, coût, disponibilité et erreurs d’identification. Un modèle embarqué permettrait un fonctionnement hors ligne, mais demanderait un modèle et une validation adaptés aux véhicules. |
| **flutter_map et tuiles CARTO** | Afficher les rencontres avec un fond sombre cohérent avec l’interface. | Dépendance aux tuiles et à leur configuration. Le moteur d’affichage et le fournisseur du fond restent deux responsabilités distinctes. |
| **JPEG compressé avant envoi** | Réduire le transfert réseau et l’espace local. | La compression et la réduction peuvent supprimer des détails utiles à une identification lointaine. |

Les dépendances déclarées sont dans [pubspec.yaml](pubspec.yaml) ; leurs versions
résolues sont dans [pubspec.lock](pubspec.lock). Les minimums déclarés sont
Dart `^3.6.1` et Flutter `>=3.27.3`, pas une garantie que toutes les versions
ultérieures ou toutes les combinaisons de plugins ont été testées.

## Structure du projet

```text
lib/
├── main.dart                  # Point d’entrée
├── app.dart                   # Application Flutter
├── core/
│   ├── config/                # Configuration de compilation
│   ├── database/              # SQLite, transactions et règles de persistance
│   ├── router/                # Routes et barre de navigation
│   ├── theme/                 # Couleurs, typographies et thème
│   └── utils/                 # Distances et validation des coordonnées
└── features/
    ├── paddock/               # Collection, recherche et fiches véhicule
    ├── scanner/               # Capture, identification et révélation
    ├── map/                   # Carte et sélection des rencontres
    └── profile/               # Statistiques, niveau et badges

assets/fonts/                  # Polices embarquées et licences
assets/branding/               # Image source de l’icône
android/                       # Intégration et ressources Android
ios/                           # Intégration et ressources iOS
test/                          # Tests, doublures de services et images fixtures
tool/                          # Utilitaires locaux, dont le lanceur d’émulateur
```

Les fonctionnalités regroupent leurs fichiers par responsabilité :

- `presentation` : écrans et widgets, interactions et états visuels.
- `domain` : modèles, résultats et erreurs métier.
- `data` : accès aux appareils, fichiers et services externes, ainsi que le parcours de scan.
- `providers` : création des dépendances et exposition des états aux écrans.

Toutes les fonctionnalités n’ont pas besoin des quatre dossiers. Cette organisation
rapproche le code qui évolue ensemble. Elle reste pragmatique : ce n’est pas une
Clean Architecture strictement isolée. Par exemple, `DatabaseHelper` connaît les
modèles des fonctionnalités et `ScannerWorkflow` se trouve dans `data`, bien qu’il
orchestre aussi des décisions métier.

## État partagé et navigation

[PaddockNotifier](lib/features/paddock/providers/paddock_provider.dart) expose un
`PaddockSnapshot` commun. La liste, les fiches, la carte et les statistiques en
sont des projections. Une rencontre enregistrée met ainsi à jour les écrans à
partir du même résultat, sans maintenir plusieurs collections indépendantes.

Les écritures et rafraîchissements sont sérialisés : une lecture ancienne ne doit
pas remplacer une sauvegarde plus récente. En cas d’échec de rafraîchissement,
les données précédemment chargées peuvent rester visibles avec l’erreur.

[GoRouter](lib/core/router/app_router.dart) utilise une `ShellRoute` pour les
écrans qui conservent la barre de navigation. Le scanner et la révélation sont
placés au-dessus de cette structure : ils occupent tout l’écran et un retour
retrouve la route précédente.

## Parcours d’une photo

[ScannerWorkflow](lib/features/scanner/data/scanner_workflow.dart) coordonne :

1. Vérification de la configuration et verrouillage contre les scans concurrents.
2. Acquisition d’une position GPS exploitable.
3. Capture avec la caméra du téléphone.
4. Préparation d’un JPEG de dimension maximale 1 024 pixels, qualité 80, sans EXIF.
5. Envoi au fournisseur IA sélectionné et validation du résultat.
6. Sauvegarde transactionnelle si l’identification est acceptée.
7. Révélation du résultat et choix éventuel de photo pour un doublon.

Le GPS est demandé avant l’envoi pour éviter de consommer une analyse qui ne
pourrait pas être enregistrée avec une position. Cela peut toutefois rendre le
premier scan plus lent, notamment en intérieur : la recherche attend au maximum
20 secondes et exige une précision annoncée d’au plus 50 mètres ainsi qu’une
position datant de moins de deux minutes.

Les interfaces `ScannerCamera`, `PhotoStore`, `SpotLocationService` et
`CarAnalyzer` permettent de tester le parcours sans matériel ni appel payant.
`ZoomableCamera` décrit séparément la capacité de zoom.

La caméra est libérée et réinitialisée selon le cycle de vie de l’application.
Les opérations sont sérialisées pour gérer notamment les fenêtres d’autorisation.
L’annulation est vérifiée entre les étapes ; elle n’annule pas rétroactivement une
transaction déjà validée ni nécessairement une requête déjà reçue par le serveur.

Les captures temporaires et photos non retenues sont nettoyées. La suppression
est restreinte aux répertoires autorisés. Une erreur de nettoyage ne transforme
pas une sauvegarde déjà validée en échec invitant à la recommencer.

## Données et règles métier

[DatabaseHelper](lib/core/database/database_helper.dart) gère trois tables :

| Table | Contenu |
| --- | --- |
| `cars` | Une fiche par identité marque/modèle normalisée, ses caractéristiques et le chemin de sa photo. |
| `spots` | Les rencontres datées et géolocalisées, liées à une fiche. |
| `user_stats` | Le total d’XP persistant. |

Les clés étrangères sont activées. Les contraintes SQL complètent la validation
Dart, et l’enregistrement de la rencontre avec l’évolution de l’XP est atomique.
Les badges sont calculés à partir des données de collection.

Un doublon désigne ici la même **marque et le même modèle normalisés**, pas une
voiture physique identifiée par sa plaque ou son numéro de série. La génération
n’est pas incluse dans la contrainte d’unicité. Les caractéristiques et la rareté
de la fiche existante sont conservées ; l’utilisateur peut choisir de remplacer
sa photo. Un cooldown géographique et temporel limite les gains répétés d’XP ;
ses paramètres sont centralisés dans [DistanceUtils](lib/core/utils/distance_utils.dart).

SQLite constitue la source de vérité locale. Aucune synchronisation distante ni
fonction d’export de sauvegarde n’est implémentée. Les migrations futures devront
faire évoluer explicitement la version de la base.

## Identification : OpenAI et Gemini

Le provider construit une seule implémentation de `CarAnalyzer` :

| Service | Implémentation actuelle |
| --- | --- |
| OpenAI | HTTP vers Responses, image et instructions, schéma JSON strict, `store: false`, délai de 30 secondes. |
| Gemini | SDK `google_generative_ai`, schéma de réponse, délai global de 60 secondes ; au maximum deux reprises sur HTTP 503. |

OpenAI a été ajouté après des indisponibilités rencontrées avec Gemini. Les deux
restent disponibles, mais **le défaut du code est toujours Gemini**. Le modèle
et le fournisseur sont modifiables dans **Profil → IA et carte**, sans bascule automatique : cela
rend explicites le destinataire des photos et le service consommant le quota.

Le schéma JSON facilite la validation des champs. Il ne garantit pas que la
marque, la puissance estimée ou la rareté soient exactes. Les consignes de refus
pour les écrans, jouets et photos sans voiture constituent une aide anti-triche,
pas une preuve fiable de présence physique.

Les coordonnées GPS sont utilisées localement pour la rencontre ; les services
IA reçoivent le JPEG préparé et les instructions, pas un champ GPS. `store: false`
est un paramètre de la requête OpenAI, pas une promesse générale d’absence de
traitement ou de rétention côté fournisseur.

## Configuration et lancement

Pour les testeurs, ouvrir **Profil → bouton réglages « IA et carte »** : choisir
OpenAI ou Gemini, renseigner le modèle, la clé IA et la clé CARTO, puis enregistrer.
Les réglages sont conservés via le stockage sécurisé du téléphone et prennent effet
sans recompilation. Les clés des deux fournisseurs sont conservées séparément.
Vider une clé puis enregistrer désactive le service correspondant. Enregistrer ne
vérifie pas la validité des clés : un essai réel reste nécessaire. Le modèle doit
accepter les images et le format JSON structuré utilisé par le service.

Un APK pour les testeurs peut être compilé sans clés : `flutter build apk --debug`.
Les valeurs `--dart-define` ci-dessous servent uniquement de configuration initiale
lorsqu’aucun réglage local n’a été enregistré. Les réglages locaux prennent ensuite
priorité, y compris les clés laissées vides. Les appels restent directs : partager
une clé donne accès à son quota. Utiliser des clés dédiées aux essais et les révoquer
à la fin de la bêta. Les sauvegardes automatiques Android sont désactivées pour
éviter de restaurer des secrets chiffrés sans leur clé système.


Installer Flutter, les outils Android et un JDK 17 compatible avec la chaîne de
compilation. Pour iOS, un Mac avec Xcode et CocoaPods est nécessaire. Les valeurs
Android effectives sont dans [build.gradle](android/app/build.gradle) : minSdk 21,
compileSdk et targetSdk fournis par Flutter. La signature release utilise encore
la configuration debug ; elle doit être remplacée avant une publication.

```sh
flutter pub get
flutter devices
flutter run -d ID_DU_TELEPHONE \
  --dart-define=CAR_AI_PROVIDER=openai \
  --dart-define=OPENAI_API_KEY=VOTRE_CLE_OPENAI \
  --dart-define=CARTO_API_KEY=VOTRE_CLE_CARTO
```

Les valeurs ci-dessus sont des exemples, pas des clés utilisables. Sans clé IA,
l’application peut s’ouvrir mais le scanner indique une configuration manquante.

| Variable `--dart-define` | Défaut / usage |
| --- | --- |
| `CAR_AI_PROVIDER` | `gemini` ; valeurs prises en charge : `gemini`, `openai`. |
| `OPENAI_API_KEY` | Vide ; nécessaire avec OpenAI. |
| `OPENAI_MODEL` | `gpt-6.1-terra`. |
| `GEMINI_API_KEY` | Vide ; nécessaire avec Gemini. |
| `GEMINI_MODEL` | `gemini-3.5-flash-lite`. |
| `CARTO_API_KEY` | Vide ; nécessaire pour le fond de carte configuré. |

Ces défauts décrivent le code, sans garantir la disponibilité future des modèles.
Les valeurs sont lues par `String.fromEnvironment` dans
[AppConfig](lib/core/config/app_config.dart). Après modification, arrêter puis
relancer l’app : un hot reload ne suffit pas.

Pour Gemini, remplacer le fournisseur par `gemini` et fournir `GEMINI_API_KEY`.
Pour produire un APK de test, utiliser `flutter build apk --debug` avec les mêmes
arguments de configuration. Le résultat se trouve dans
`build/app/outputs/flutter-apk/app-debug.apk`.

### Clés et données : limites de cette version

Les appels IA partent directement du téléphone. Les `--dart-define` évitent de
mettre les clés dans le code source, **mais ne les rendent pas secrètes dans un
APK distribué**. Cette configuration est adaptée aux essais personnels. Avant
une distribution publique, prévoir un backend qui conserve les secrets, contrôle
les utilisateurs, les quotas et les dépenses. Ne pas commiter de vraies clés ni
partager un APK de développement contenant une clé personnelle.

L’identification consomme le quota API du fournisseur ; les nouveaux essais
peuvent entraîner de nouveaux appels. CARTO est indépendant de l’identification.
Sans sa clé, les coordonnées restent disponibles mais le fond est indisponible.
Les tuiles demandées révèlent au fournisseur la zone de carte consultée.

## Particularités Android et ressources visuelles

L’aperçu caméra était noir sur le Galaxy S9 alors qu’Android recevait des images.
Le test sans Impeller a rétabli l’aperçu. Le manifeste désactive donc Impeller
avec `io.flutter.embedding.android.EnableImpeller=false`. Ce réglage s’applique
actuellement à toute la version Android ; il devra être réévalué avec les futures
versions de Flutter et les autres appareils.

La caméra et la localisation sont les permissions utiles au scan. Le manifeste
retire les permissions micro et lecture/écriture de galerie inutilisées.
Les photos sont conservées dans le répertoire de l’application.

Les couleurs et styles sont regroupés dans `core/theme`. Les polices Inter et
Space Grotesk sont embarquées avec leurs licences pour éviter leur téléchargement
au lancement. L’icône source est `assets/branding/app_icon.png` ; les variantes
sont dans les dossiers Android `mipmap-*` et le catalogue iOS `AppIcon.appiconset`.
Changer uniquement l’image source ne régénère pas automatiquement ces variantes.

## Logs et diagnostic

Avec le téléphone branché, déverrouillé et le débogage USB autorisé :

```sh
adb devices -l
adb -s ID_DU_TELEPHONE logcat -s flutter
```

`flutter run` affiche également les logs dans son terminal. Les préfixes
`[OpenAI]` et `[Gemini]` permettent de distinguer les appels IA. Les services
journalisent les statuts HTTP en debug et un code système pour les erreurs de
socket, sans intention d’exposer les clés. Relire les logs avant de les partager.

Pour inclure les messages natifs de la caméra, récupérer le PID :

```sh
adb -s ID_DU_TELEPHONE shell pidof com.paddock.paddock
adb -s ID_DU_TELEPHONE logcat --pid=PID_OBTENU
```

Le PID change au redémarrage de l’app. Un HTTP 429 indique une limitation API,
mais le statut seul ne distingue pas toujours crédits insuffisants et fréquence
excessive. Un 503 indique une indisponibilité serveur. Une erreur de connexion
sans réponse HTTP demande d’abord de vérifier le réseau et le DNS.

Pour l’émulateur, fermer complètement l’instance puis lancer :

```sh
bash tool/start_android_emulator.sh
```

Ce script démarre l’AVD avec un DNS explicite et sans restaurer un ancien snapshot,
sans effacer ses données. Le nom par défaut est `Medium_Phone_API_35` ; un autre
nom peut être passé en argument. Un lancement via Android Studio n’hérite pas des
options de ce script. La scène 3D d’intérieur de l’émulateur ne remplace pas un
essai d’identification sur une vraie voiture.

## Validation

```sh
flutter analyze
flutter test
```

Les tests couvrent notamment les modèles, transactions SQLite, doublons, état
partagé, navigation, petits écrans, nettoyage des fichiers et parcours de scan.
Les réponses IA et les accès caméra/GPS sont simulés dans les tests ordinaires.
Les tests SQLite utilisent une vraie base via `sqflite_common_ffi`.

Un test API réel est disponible séparément, avec la clé définie localement dans
l’environnement :

```sh
PADDOCK_LIVE_PROVIDER=openai flutter test test/car_analyzer_live_test.dart
```

Il attend `OPENAI_API_KEY` (ou `GEMINI_API_KEY` avec le fournisseur `gemini`),
envoie un petit JPEG sans voiture et vérifie son refus. Il consomme du quota et
ne valide pas la reconnaissance d’une voiture ni la caméra du téléphone.

Après une modification du scanner, compléter les tests par un essai sur appareil :
permissions, aperçu, zoom, capture, GPS, analyse, sauvegarde, doublon et retour
après passage en arrière-plan. Les tests automatisés ne garantissent ni la
compatibilité de chaque pilote caméra ni la disponibilité des services distants.

## Évolutions à envisager

- Déplacer les secrets et appels IA derrière un backend avant distribution publique.
- Mesurer les temps et la consommation réels par scan pour ajuster le modèle et la compression.
- Ajouter export, sauvegarde et synchronisation si la collection doit survivre au changement de téléphone.
- Faire évoluer l’identité des véhicules si deux générations d’un modèle doivent être séparées.
- Réévaluer le contournement Impeller et valider le zoom sur plusieurs appareils.

Ces points sont des pistes d’évolution, pas des fonctionnalités déjà livrées.
