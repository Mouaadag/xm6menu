# XM6Menu : piloter un Sony WH-1000XM6 depuis la barre de menus du Mac

Date : 2026-12-14
Statut : validé le 2026-12-14

Dans ce document, ce qui vient de toi est marqué **(toi)**. Ce que j'ai décidé
à ta place est marqué **(mon choix)** : tu peux corriger chacun de ces points.

## 1. Intention

Sony ne propose son application de réglage (Sound Connect) que sur téléphone.
Tu veux une petite application qui tourne sur ton Mac et te permet de piloter
ton casque sans sortir le téléphone **(toi)**.

La forme : une icône dans la barre de menus qui ouvre un petit panneau de
réglages **(toi)**.

Le nom de travail « XM6Menu » est provisoire **(mon choix)**.

## 2. Ce que l'application fait

### Fonctions demandées (toi)

1. **Contrôle du bruit** : basculer entre Noise Cancelling, Ambient Sound et Off.
2. **Equalizer** : choisir un préréglage, régler les bandes en mode personnalisé.
3. **Listening mode** : changer de mode d'écoute.
4. **Appareils** : basculer le casque entre tes différents appareils.
5. **Qualité de connexion Bluetooth** : priorité à la qualité sonore ou à la
   stabilité de la connexion.
6. **Éteindre le casque.**

### Ajouts que je propose (mon choix)

- Niveau de batterie affiché dans le panneau (la bibliothèque le fournit déjà).
- Curseur de niveau pour Ambient Sound, visible quand ce mode est actif.
- Option « Lancer au démarrage du Mac », désactivée par défaut.
- Bouton Quitter.

### À quoi ça ressemble

Esquisse du panneau, à affiner pendant la construction :

```
 barre de menus :  ...  [casque]  ...

 +--------------------------------------------+
 | WH-1000XM6                    Batterie 82% |
 +--------------------------------------------+
 | Noise control                              |
 | [ Noise Cancelling | Ambient Sound | Off ] |
 | Ambient level   ------o---------    12     |
 +--------------------------------------------+
 | Listening mode                             |
 | [ Standard | Background Music | Cinema ]   |
 +--------------------------------------------+
 | Equalizer               Preset [ Clear  v] |
 |  |   |   |   |   |   |   |   |   |   |     |
 |  o   o   |   o   |   o   o   |   o   o     |
 |  |   |   o   |   o   |   |   o   |   |     |
 +--------------------------------------------+
 | Devices                                    |
 |  MacBook            connected, playing     |
 |  iPhone             connected    [Switch]  |
 |  iPad               not connected [Connect]|
 +--------------------------------------------+
 | Bluetooth connection                       |
 |  ( ) Priority on sound quality             |
 |  (o) Priority on stable connection         |
 +--------------------------------------------+
 | [ Power off ]   Launch at login [ ]   Quit |
 +--------------------------------------------+
```

- Libellés en anglais, repris de l'application Sony, puisque ce sont les termes
  que tu utilises **(mon choix)**.
- Pas d'icône dans le Dock, seulement la barre de menus **(mon choix)**.
- L'icône de la barre de menus est grisée quand le casque n'est pas joignable
  **(mon choix)**.

### Comportement

- **Au lancement**, l'application cherche le WH-1000XM6 déjà jumelé avec le Mac.
  Aucun écran de jumelage : le jumelage reste dans les réglages Bluetooth de
  macOS.
- **L'application n'attire jamais le casque vers le Mac de sa propre initiative
  (mon choix).** Elle se branche sur le casque seulement quand macOS y est déjà
  connecté. Raison : le casque n'accepte que deux appareils à la fois, et une
  connexion forcée depuis le Mac pourrait couper le son d'un autre appareil.
- **Casque pas connecté au Mac** : le panneau affiche « Not connected to this
  Mac » et un bouton « Connect to this Mac ». C'est ce clic, et lui seul, qui
  demande à macOS de connecter le casque **(mon choix)**. Le Mac ne peut pas
  savoir, sans tenter la connexion, si le casque est éteint, hors de portée ou
  pris par deux autres appareils : ces trois cas donnent donc le même écran.
  Si la tentative échoue, le panneau affiche « Headphones not reachable. Are
  they switched on? ».
- **Retour du casque** : dès que macOS a retrouvé le casque (tu l'allumes et il
  se reconnecte au Mac de lui-même), l'application se rebranche toute seule.
- **Partage avec l'application Sony du téléphone (décidé le 2026-12-14, après
  la preuve de liaison).** Le casque n'accepte qu'un seul contrôleur à la fois
  et le dernier arrivé l'emporte. Choix retenu **(toi)** : le Mac reste
  connecté, mais il cède. Quand le casque ferme la session du Mac parce qu'un
  autre appareil a pris la main, l'application ne la reprend pas toute seule.
  Elle se reconnecte quand tu ouvres le panneau, ce qui prend quelques
  secondes ; pendant ce temps le panneau montre le dernier état connu, grisé.
  Si la session est reprise par un autre appareil pendant que le panneau est
  ouvert, le panneau l'indique et propose un bouton « Reconnect » : il ne
  reprend pas la main de lui-même. Limite connue du casque : ouvrir le panneau
  du Mac déconnecte l'application Sony du téléphone si elle est en cours
  d'utilisation.
- **Le panneau reflète l'état réel du casque.** Un changement fait depuis les
  boutons du casque ou depuis le téléphone apparaît dans le panneau sans action
  de ta part.
- **Un réglage que le casque n'offre pas ou refuse** est masqué ou grisé, jamais
  affiché comme s'il fonctionnait. Exemple : certains listening modes sont
  refusés pendant un appel.
- **Les réglages qui coupent la connexion.** Changer la priorité Bluetooth, et
  certaines actions sur les appareils, font demander une confirmation par le
  casque et peuvent le déconnecter un instant. L'application affiche cette
  confirmation, puis se rebranche dès que macOS a retrouvé le casque.
- **Une action sur les appareils qui déloge le Mac.** Si tu connectes un
  troisième appareil alors que le Mac occupe une des deux places, le casque
  peut quitter le Mac. L'action est permise ; ensuite l'application reste
  débranchée et affiche le bouton « Connect to this Mac ». Elle ne reprend pas
  la place d'elle-même, ce qui annulerait ce que tu viens de demander
  **(mon choix)**.
- **Power off** agit en un clic, sans boîte de confirmation : le bouton est
  isolé en bas du panneau, et un appui sur le bouton du casque annule l'erreur
  **(mon choix)**.

## 3. Buts, non-buts, anti-buts

### Buts

- Chacune des six fonctions demandées est accessible en deux clics au plus
  depuis la barre de menus.
- Le panneau montre l'état réel du casque, avec environ une seconde de délai au
  plus.
- L'application se fait oublier : elle démarre, se connecte et se reconnecte
  sans intervention.

### Non-buts

- **Allumer le casque.** Impossible : un casque éteint coupe son Bluetooth.
- Les autres réglages de l'application Sony (Speak-to-Chat, commandes tactiles,
  assistant vocal, 360 Reality Audio, mise à jour du firmware, etc.). La
  bibliothèque en couvre plusieurs ; ils pourront venir plus tard.
- Raccourcis clavier globaux. Possible plus tard.
- Les autres modèles Sony. Rien ne les bloque volontairement, mais seul ton
  WH-1000XM6 est testé.
- Distribuer l'application à d'autres personnes : pas de notarisation Apple,
  pas d'App Store. Elle est construite et signée localement pour ton Mac.

### Anti-buts (ce qui en ferait un échec même si « ça marche »)

- Couper ou dégrader le son pendant un usage normal. Seules les actions qui
  l'impliquent par nature peuvent interrompre le son : changer la priorité
  Bluetooth, changer d'appareil, éteindre.
- Modifier un réglage du casque que tu n'as pas demandé. À la connexion,
  l'application lit l'état ; elle n'écrit rien.
- Figer la barre de menus pendant une opération Bluetooth.
- Accéder au réseau ou envoyer la moindre donnée. L'application ne parle qu'au
  casque.

## 4. Contraintes

- **Machine cible** : ton Mac, macOS 27.2, Apple Silicon. Outils déjà présents :
  Xcode 27.2, Swift 6.4, CMake 4.5. Cible de déploiement : macOS 27 uniquement
  **(mon choix)**, puisque l'application est pour toi.
- **Casque** : WH-1000XM6, firmware 3.1.5, déjà jumelé avec le Mac.
- **Le protocole Sony n'est pas public.** L'application repose sur le travail de
  rétro-ingénierie du projet open source `mos9527/SonyHeadphonesClient`
  (bibliothèques `libmdr` et `libmdr-bt`, licence MIT). Une mise à jour du
  firmware par Sony peut casser une fonction ; le correctif viendra alors le
  plus souvent d'une mise à jour de cette bibliothèque.
- **Autorisation Bluetooth** : macOS demandera une fois d'autoriser
  l'application à utiliser le Bluetooth. Cela impose un vrai paquet `.app` avec
  une description d'usage Bluetooth.
- **Contraintes de la bibliothèque** :
  - elle expose une API C stable (`mdr-c/Headphones.h`, version d'ABI 11) ;
  - elle se compile en C++20 avec CMake ;
  - elle n'offre aucune garantie multi-thread : un seul fil d'exécution doit
    posséder la connexion et l'objet casque ;
  - elle n'avance que lorsqu'on l'interroge (`mdrHeadphonesPoll`), sans jamais
    bloquer ;
  - sa couche Bluetooth macOS (`IOBluetooth`, canal RFCOMM, UUID de service V2)
    a besoin que la boucle principale de l'application tourne.
- **Fichiers générés** : jamais d'emoji dans le code, les commentaires ou les
  messages de commit (ta règle globale).

### Points non vérifiés à ce jour

Mise à jour du 2026-12-14 : les points 1 à 3 ont été vérifiés sur le casque,
voir `docs/manual-checks.md`. Les points 1 et 2 sont confirmés. Le point 3 a
révélé un conflit, tranché dans la section « Comportement » (le Mac cède).
La liste d'origine est conservée ci-dessous.

1. La connexion depuis macOS 27 au WH-1000XM6 en firmware 3.1.5. La fiche du
   projet annonce le modèle supporté ; la note sur l'equalizer date du firmware
   3.0.0.
2. Le réglage de priorité Bluetooth sur ce modèle. La bibliothèque le propose,
   mais la fiche du WH-1000XM6 ne le liste pas. S'il n'est pas offert par le
   casque, la section est masquée et je te le signale.
3. La cohabitation avec l'application Sony du téléphone quand les deux sont
   connectées au casque en même temps. Si elles se gênent, il faudra choisir
   entre garder l'état à jour en permanence sur le Mac et laisser la main au
   téléphone : ce choix sera le tien, et je m'arrête pour te le poser.
4. L'equalizer : d'après la fiche, le casque n'accepte qu'une partie des
   préréglages (Heavy, Clear, Hard, Soft), le mode personnalisé et tes réglages
   enregistrés. Le panneau n'affiche que les préréglages annoncés par le casque.

## 5. Approches envisagées

| | Approche | Avantage | Inconvénient |
|---|---|---|---|
| A | Installer une application existante | Aucun travail | Ce n'est pas la tienne ; le client de référence est une fenêtre complète, pas une icône de barre de menus ; les petits projets récents ne sont pas vérifiables |
| **B** | **Application Swift de barre de menus, basée sur `libmdr`** | Le protocole est déjà décodé, testé sur le XM6 et maintenu ; on n'écrit que l'interface et le lien avec la bibliothèque | Une dépendance C++ à compiler et à garder à jour |
| C | Tout réécrire en Swift, protocole compris | Aucune dépendance | Des semaines à refaire un travail existant ; fragile à chaque firmware |

**Choix : B.** Tu as dit vouloir ta propre application **(toi)**. Entre B et C,
B donne le même résultat visible avec beaucoup moins de risque **(mon choix,
tu m'as laissé le « comment »)**.

## 6. Architecture

Trois couches, chacune avec un seul rôle :

```
 +-------------------------------+
 |  Interface (SwiftUI)          |   panneau de la barre de menus
 |  lit un etat, envoie des      |
 |  intentions                   |
 +---------------+---------------+
                 |  protocole Swift HeadphoneControlling
 +---------------v---------------+
 |  Service casque (Swift)       |   possede la connexion ; un seul fil ;
 |  boucle d'interrogation       |   traduit evenements -> etat
 +---------------+---------------+
                 |  API C (mdr-c)
 +---------------v---------------+
 |  libmdr + libmdr-bt (C++)     |   protocole Sony + Bluetooth macOS
 |  sous-module Git epingle      |
 +-------------------------------+
```

- **Bibliothèque** : ajoutée comme sous-module Git dans `vendor/`, épinglée sur
  le commit `6d6296ad` (2026-12-08). On compile seulement les cibles `mdr` et
  `mdr-bt` depuis les sources, sans le client graphique du projet, ses tests ni
  ses outils. Aucun binaire téléchargé. La notice de licence MIT est conservée.
- **Service casque** : seul code qui touche l'API C. Il possède la connexion et
  l'objet casque sur un fil d'exécution dédié, fait tourner la boucle
  d'interrogation, et publie vers l'interface un état immuable (batterie, mode
  de bruit, equalizer, appareils, etc.). Les commandes de l'interface y entrent
  sous forme d'intentions (« passer en Ambient ») ; il les applique puis les
  valide auprès du casque. Il gère aussi connexion, reconnexion et erreurs.
  Il distingue trois situations : casque introuvable, casque présent mais pas
  connecté au Mac, casque connecté au Mac. Il n'ouvre son canal de contrôle que
  dans la troisième, et suit les connexions et déconnexions signalées par macOS
  pour passer de l'une à l'autre.
- **Interface** : `MenuBarExtra` SwiftUI en style fenêtre (nécessaire pour les
  curseurs de l'equalizer). Elle ne connaît que le protocole Swift
  `HeadphoneControlling`, jamais la bibliothèque. C'est ce qui permet de la
  tester avec un faux casque.

Gestion des erreurs : une erreur fatale de la bibliothèque impose de détruire
et recréer l'objet casque. Le service le fait seul et repasse par l'état
« connexion en cours ». L'interface n'affiche qu'un état simple : non connecté,
connexion, connecté, erreur avec une phrase lisible.

## 7. Ordre de construction

Le risque est concentré dans la liaison avec le casque, donc on la prouve
d'abord :

1. **Preuve de liaison.** Compiler la bibliothèque, puis un petit programme en
   ligne de commande qui se connecte à ton casque, lit la batterie et le mode
   de bruit, et change le mode une fois. Il lève les points non vérifiés 1 et 2,
   et le point 3 avec l'application Sony ouverte sur ton téléphone.
   Si cette étape échoue, on s'arrête et on en reparle avant d'aller plus loin.
2. **Squelette de l'application** : icône, panneau, connexion et reconnexion
   automatiques, batterie, contrôle du bruit.
3. **Listening mode et equalizer.**
4. **Appareils, priorité Bluetooth, extinction**, avec les confirmations
   demandées par le casque.
5. **Finitions** : lancement au démarrage, états d'erreur, icône.

Chaque étape laisse une application utilisable.

## 8. Tests

- **Automatisés** : la logique entre l'état du casque et l'interface est testée
  avec un faux casque qui implémente `HeadphoneControlling` (transitions de
  connexion, réglages grisés, confirmation avant déconnexion). La bibliothèque
  a ses propres tests ; on ne les refait pas.
- **Sur le vrai casque** : une liste de vérifications manuelles par fonction,
  rejouée à chaque étape. Ces essais changent réellement les réglages du casque
  et peuvent couper le son un instant ; l'état d'origine est remis à la fin.
  Je te préviens avant de les lancer.

## 9. Ce qui est laissé au constructeur

- La structure du projet (projet Xcode ou paquet Swift avec script
  d'assemblage du `.app`) et la façon de lier les bibliothèques statiques.
- La cadence de la boucle d'interrogation et la stratégie exacte de reconnexion.
- Le découpage des fichiers et des types Swift.
- Le dessin de l'icône et les détails de mise en page du panneau.
- Bac à sable macOS activé ou non, tant que l'autorisation Bluetooth fonctionne.
- Les options CMake exactes pour ne compiler que le nécessaire.
