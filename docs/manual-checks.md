# Vérifications sur le vrai casque

Ces vérifications ne peuvent pas être automatisées : elles demandent le casque
et, pour certaines, une action de l'utilisateur. Chaque section note la date,
ce qui a été fait et ce qui a été observé.

## Preuve de liaison

- Date : 2026-12-14
- Casque : WH-1000XM6, firmware 3.1.5
- Mac : macOS 27.2.1, bibliothèque épinglée sur `6d6296ad`
- Outil : `build/XM6Probe.app` (voir `Sources/XM6Probe/Probe.swift`)

### Point 1 : connexion depuis macOS 27 en firmware 3.1.5

Réussi.

- Canal de contrôle ouvert en 0,5 s environ.
- Initialisation complète en 6 s environ.
- Lecture : modèle, firmware, batterie (44 %), mode de bruit, listening mode,
  equalizer, appareils jumelés, mode de connexion.
- Écriture : le mode de bruit est passé de Noise Cancelling à Ambient Sound,
  le casque a confirmé le changement en 0,15 s, puis le mode d'origine a été
  remis et confirmé (`TOGGLE OK`, `RESTORE OK`).

### Point 2 : réglage de priorité Bluetooth

Disponible sur ce casque (`CONNECTION_MODE: available`). Valeur lue : priorité
à la qualité sonore. L'écriture de ce réglage n'a pas encore été essayée.

Les sept fonctions utilisées par l'application sont annoncées disponibles :
`NOISE_CANCELLING`, `AMBIENT_SOUND`, `LISTENING_MODE`, `EQUALIZER`,
`PAIRED_DEVICE_MANAGEMENT`, `CONNECTION_MODE`, `SHUTDOWN`.

### Point 3 : cohabitation avec l'application Sony du téléphone

Échec : le Mac et le téléphone se gênent. Le casque n'accepte qu'une seule
session de contrôle à la fois, et la dernière arrivée l'emporte.

Essai du 2026-12-14, session Mac tenue 3 minutes avec reconnexion automatique
après 2 s, application Sony Sound Connect ouverte sur l'iPhone :

- Tant que le téléphone ne fait rien, la session Mac reste stable (2 minutes
  sans aucune coupure lors d'un essai précédent).
- Quand l'application du téléphone se connecte, le casque ferme le canal de
  contrôle du Mac (« Connection closed by remote »), sans aucun échange
  préalable. La liaison Bluetooth audio avec le Mac reste en place.
- Le Mac rouvre sa session sans difficulté 2 s plus tard, ce qui chasse à son
  tour le téléphone. L'application Sony affiche alors « Cannot connect to
  <identifiant du casque>. Check that the power of the device is on. » et alterne entre
  connecté et déconnecté.
- Deux coupures observées en 3 minutes (à 51 s et à 113 s).

Conséquence : une session Mac permanente avec reconnexion automatique rend
l'application du téléphone inutilisable. La spec prévoit que ce choix revient
à l'utilisateur (section 4, point 3).

Autre observation du même essai : le casque signale bien au Mac un changement
d'appareil de lecture (du Mac vers l'iPhone) en moins d'une seconde.

### Ce que le casque annonce

- Niveau Ambient : de 1 à 20.
- Listening modes acceptés : Standard, Background Music, Cinema. Voice Boost
  et Sound Leakage Reduction ne sont pas proposés par ce modèle.
- Equalizer : 10 bandes (31, 63, 125, 250, 500, 1k, 2k, 4k, 8k, 16k Hz),
  de -6 à +6 par pas de 1.
- Préréglages annoncés, par identifiant : 0 (Off), 16 (Heavy), 17 (Clear),
  18 (Hard), 19 (Soft), 20 (Gaming), 24 (Custom), 25 (User 1), 26 (User 2).
  Le casque ne fournit aucun nom pour ces préréglages : l'application doit
  porter sa propre table de noms.
- Appareils jumelés : trois, dont deux connectés en même temps.

### Observations utiles pour la suite

- La batterie n'est connue qu'après une synchronisation explicite : juste
  après l'initialisation, le niveau lu vaut 0.
- macOS redemande l'autorisation Bluetooth après chaque recompilation, à cause
  de la signature locale ad hoc.

## Session et reconnexion

Essais faits avec `XM6Probe --watch`, qui utilise le même contrôleur que l'application.

### 2026-12-14, lecture seule (40 s)

Commande : `open -W build/XM6Probe.app --args --out "$PWD/build/watch.txt" --watch 40 --do wait --do panel`

- `starting`, puis `connecting`, puis `connected` 5 s plus tard, avec l'état complet : batterie 43 %, réduction de bruit active, niveau ambiant 20 avec réglage automatique, listening mode standard (trois modes proposés), préréglage `17 Clear`, trois appareils dont ce Mac reconnu comme tel, priorité à la qualité sonore.
- L'ouverture simulée du panneau pendant que la session est active ne provoque ni coupure ni changement d'état.
- Constat : tant que la demande d'accès Bluetooth de macOS n'a pas reçu de réponse, tout appel à IOBluetooth bloque le fil principal. Le contrôleur ne lit donc plus aucune adresse Bluetooth avant l'accord.

Reste à vérifier avec le casque en main : appui sur le bouton NC/AMB, extinction puis rallumage du casque, prise de contrôle par le téléphone puis réouverture du panneau.

## Premier lancement de l'application

### 2026-12-14

- Premier lancement : plantage au bout de quelques secondes. Cause : macOS livre les notifications de connexion Bluetooth sur une file privée, pas sur le fil principal, alors que le code supposait le fil principal. Corrigé par un relais (`BluetoothCallbackRelay`) couvert par un test.
- Second lancement après correction : l'application reste active, aucun nouveau rapport de plantage.

## Essai du panneau par l'utilisateur

### 2026-12-14

- Passage en `Ambient Sound` depuis le panneau : fonctionne sur le casque.
- Changement de listening mode depuis le panneau : fonctionne sur le casque.
- Défaut constaté sur les captures : tout le contenu du panneau était décalé vers la gauche et rogné. Cause mesurée : le sélecteur segmenté du système demandait 377 points pour 292 disponibles (trois segments de la largeur du plus long libellé) et ne se réduisait pas dans la fenêtre de la barre de menus. Remplacé par un sélecteur qui partage la largeur disponible (`SegmentedChoice`).
- Garde-fou ajouté : `XM6Menu --check-layout` mesure la largeur demandée par chaque section et échoue si l'une dépasse le panneau.

Reste à essayer : égaliseur, `Switch` et `Connect`, priorité Bluetooth, `Power off` puis rallumage, prise de contrôle par le téléphone.

## Corrections après la relecture indépendante

### 2026-12-14

Corrigé, avec tests automatiques (78 au total) :

- un réglage refusé ou ignoré par le casque restait affiché comme appliqué : la session réaffiche maintenant l'état réel après chaque écriture ;
- la mise en veille effaçait les messages « accès Bluetooth refusé » et « casque non jumelé » ;
- une session pouvait être ouverte sur une liaison disparue, ce qui aurait fait rouvrir la liaison par macOS : la liaison est vérifiée au dernier moment ;
- le bandeau de confirmation affichait un identifiant de protocole au lieu d'une phrase ;
- les commandes `Switch` et `Connect` renvoient l'adresse telle que le casque l'écrit.

Ces corrections touchent le chemin d'écriture vers le casque : les essais « mode ambiant » et « listening mode » sont à refaire une fois sur cette version, en plus de ceux qui restent.

## Corrections après la relecture avant publication

### 2026-12-14

Corrigé, avec tests automatiques (93 au total) :

- après avoir cédé le contrôle au téléphone, le Mac ne le reprend plus au réveil ;
- une fermeture de session qui suit `Power off` ou l'acceptation d'une question du casque n'est plus annoncée comme « un autre appareil a pris le contrôle » : l'application repasse en connexion et réessaie après 3 secondes ;
- l'accès Bluetooth refusé est relu à chaque ouverture du panneau.

À vérifier sur le casque, aucun de ces trois points n'ayant pu l'être : `Power off` (le panneau doit passer par « Connecting... » puis « Not connected to this Mac »), le changement de priorité Bluetooth, la veille du Mac pendant que l'application Sony du téléphone a la main, et l'activation de l'accès Bluetooth dans Réglages Système après un refus.


## Vérifications complémentaires du 2026-12-20

Les vérifications de cette section utilisent des données simulées. Les essais faits le même jour sur le casque sont décrits dans les deux sections suivantes.

- Les 105 tests Swift passent. Les nouveaux cas couvrent la veille avec perte de liaison, le retour tardif du Bluetooth, les confirmations, le changement de nom et la sélection du casque.
- Le contrôle `--check-layout` mesure aussi la hauteur du panneau avec huit appareils, le mode ambiant et une alerte. Le panneau respecte les limites de 560, 700 et 900 points. Avec 1 200 points disponibles, il garde sa hauteur naturelle de 1 064 points.
- Une mesure dans des fenêtres AppKit hors écran a confirmé le défilement des réglages sur les petites hauteurs.

À vérifier sur le matériel en complément des essais précédents :

1. Laisser Sound Connect prendre le contrôle, mettre le Mac en veille puis le réveiller. Vérifier que le téléphone garde la main même si la liaison audio revient après le réveil. Ouvrir le panneau pour reprendre la main.
2. Renommer le casque dans macOS après sa première détection, puis relancer XM6Menu. Le casque doit être reconnu. Pour un casque déjà renommé lors de la première utilisation, vérifier le menu `Choose headphones` si le service Sony est connu de macOS.
3. Accepter un avertissement de consommation de batterie si le casque le propose. Ouvrir immédiatement Sound Connect et vérifier que XM6Menu cède la main. Vérifier séparément la reconnexion après une confirmation qui annonce une coupure.
4. Sur un petit écran, vérifier le défilement avec `XM6Menu --preview crowded`. La confirmation et les commandes du bas doivent rester visibles.

## Panneau de la barre de menus avec le WH-1000XM6, 2026-12-20

Le panneau installé affichait seulement 157 points de haut. Le contrôle précédent mesurait la taille idéale. Une proposition de hauteur nulle faite à `NSHostingController` reproduit le défaut à 157 points. La zone de défilement occupait seulement quelques points.

Le panneau conserve maintenant sa hauteur idéale dans la limite de l'espace visible à l'écran. Les 25 contrôles de `--check-layout` comprennent huit cas supplémentaires avec des propositions de 0 et 157 points.

Test de la version signée dans `/Applications` avec `--check-live`. Le casque a répondu en 4 secondes. La lecture a renvoyé la batterie à 91 %, la réduction de bruit active, le mode Standard, 10 bandes d'égaliseur, 3 appareils jumelés et la priorité à la qualité sonore. La hauteur minimale calculée avec ces données est de 708 points. L'adresse du casque a été mémorisée localement.

À l'ouverture réelle du menu, le panneau mesurait 320 × 706,5 points puis 320 × 702,5 points après stabilisation. La zone visible des réglages mesurait 292 × 550 points. Un second lancement a retrouvé le même identifiant mémorisé et le même état du casque en 4 secondes. Aucun réglage du casque n'a été modifié pendant ces mesures.

Les tests automatisés couvrent la veille avec Sound Connect, le renommage dans macOS et les deux types de confirmation. Ce qui a été essayé ensuite sur le casque, et ce qui reste à faire, est décrit dans la section suivante.

## Essais des commandes sur le WH-1000XM6, 2026-12-20

Essais faits avec une copie temporaire de l'application, signée avec le certificat local, qui envoie chaque commande, relit l'état renvoyé par le casque, puis restaure le réglage de départ. Ce code d'essai n'est pas dans le dépôt. État de départ : réduction de bruit active, niveau ambiant 20 en automatique, mode Standard, préréglage 17, priorité à la qualité sonore, seul le Mac connecté au casque.

Confirmé par le casque, avec retour au réglage de départ :

- les trois modes de bruit, le passage de l'ambiant en manuel, le niveau 20 vers 19 puis 20 ;
- les modes d'écoute Background Music et Cinema ;
- les préréglages d'égaliseur 16 et Custom, et une bande de Custom déplacée d'un cran ;
- la priorité Bluetooth vers la connexion stable, puis vers la qualité sonore. Le casque a appliqué le changement sans poser de question et sans fermer la session. La source de lecture a changé plusieurs fois pendant quelques secondes avant de revenir sur le Mac.

Non confirmé ou à reprendre :

- `Connect` vers l'iPhone n'a pas été confirmé dans les 4 secondes de l'essai. L'iPhone est apparu connecté peu après, donc `Switch` et la déconnexion n'ont pas été essayés, et l'iPhone est resté connecté au casque à la fin des essais.
- Au lancement de l'essai de priorité, l'application a affiché « Another device took control of the headphones » pendant qu'elle se connectait, puis s'est reconnectée 4 secondes plus tard. D'après le code, seule une ouverture du panneau fait quitter cet état. Il n'a pas été établi que le panneau a été ouvert à ce moment-là.

Pas encore essayé sur le casque : `Power off`, la prise de contrôle par Sound Connect suivie de la réouverture du panneau, la veille du Mac pendant que le téléphone a la main, le renommage du casque dans macOS, l'acceptation d'une question du casque (aucune n'est apparue), et l'accès Bluetooth réactivé après un refus.

Limites connues de cette version :

- un choix fait dans `Choose headphones` ne peut pas être changé depuis l'interface. Pour l'effacer : `defaults delete local.xm6menu "pairedHeadset.WH-1000XM6"`, puis relancer l'application ;
- après une cession au téléphone suivie d'une veille et d'un réveil sans liaison avec le casque, le retour du casque affiche « Another device took control of the headphones » jusqu'à l'ouverture du panneau, même si le casque avait été éteint entre-temps.

## Une seule copie à la fois, 2026-12-25

Constat : deux copies de l'application tournaient en même temps, l'une connectée, l'autre bloquée sur « Connecting... ». Le casque n'accepte qu'une session de commande, donc elles se la prenaient l'une à l'autre.

Correction : au lancement, l'application prend un verrou sur `~/Library/Application Support/XM6Menu/instance.lock`. Si une autre copie le tient, elle écrit « XM6Menu is already running. » et s'arrête. Le système libère le verrou quand la copie qui le tient s'arrête, même sur un plantage. Les modes qui ne parlent pas au casque (`--preview`, `--check-layout`, `--snapshots`) ne prennent pas le verrou.

Vérifié sur la version installée :

- `open -n /Applications/XM6Menu.app` pendant que l'application tourne : une seule copie reste, la première ;
- la copie du dossier `build/`, lancée directement : « XM6Menu is already running. », code de sortie 0 ;
- `--check-layout` pendant que l'application tourne : les 25 contrôles passent.

Limite : une copie plus ancienne, sans verrou, n'est pas vue. C'est le cas de la version 1.0.0 installée par Homebrew tant qu'elle n'est pas mise à jour.
