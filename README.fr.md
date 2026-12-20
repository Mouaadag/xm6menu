# XM6Menu

*[English version](README.md)*

Une petite application de barre de menus pour piloter un casque Sony WH-1000XM6 depuis un Mac. Sony ne propose son application (Sound Connect) que sur téléphone ; XM6Menu en reprend l'essentiel.

<p align="center">
  <img src="docs/images/panel-light.png" width="300" alt="Le panneau de XM6Menu en apparence claire : contrôle du bruit, mode d'écoute, égaliseur, appareils, connexion Bluetooth">
  <img src="docs/images/panel-dark.png" width="300" alt="Le panneau de XM6Menu en apparence sombre, avec le son ambiant et une courbe d'égaliseur personnalisée">
</p>

<p align="center"><em>Le panneau, affiché avec des données d'exemple.</em></p>

## Ce que fait l'application

Une icône de casque dans la barre de menus ouvre un panneau qui permet de :

- passer entre réduction de bruit, son ambiant et désactivé, et régler le niveau du son ambiant ;
- choisir le listening mode ;
- choisir un préréglage d'égaliseur et régler les bandes des préréglages personnalisés ;
- voir les appareils reliés au casque, basculer la lecture de l'un à l'autre, en connecter un ;
- choisir la priorité de la connexion Bluetooth (qualité sonore ou stabilité) ;
- éteindre le casque ;
- voir le niveau de batterie.

Le panneau montre l'état réel du casque : un changement fait sur le casque ou sur le téléphone y apparaît en une seconde environ.

## Prérequis

- macOS 27 sur Apple Silicon ;
- Xcode (outils en ligne de commande Swift) ;
- CMake.

## Installer avec Homebrew

```bash
brew install mouaadag/tap/xm6menu
```

```bash
xm6menu
```

La première commande télécharge les sources et construit l'application sur le Mac : il faut Xcode, et compter une à deux minutes. La seconde copie `XM6Menu.app` dans `/Applications` et la lance. Au premier lancement, macOS demande l'accès au Bluetooth.

Pour mettre à jour : `brew upgrade xm6menu`, puis de nouveau `xm6menu`. macOS redemande l'accès au Bluetooth après chaque mise à jour, car une application construite ainsi n'a pas de signature stable.

Il n'existe pas de téléchargement tout fait. Les sections suivantes décrivent la même construction, à la main.

## Construire

```bash
git clone --recurse-submodules https://github.com/Mouaadag/xm6menu.git
```

```bash
cd xm6menu
```

Dans un dépôt déjà cloné sans ses sous-modules, lancer d'abord `git submodule update --init`.

```bash
scripts/build-libmdr.sh
scripts/bundle-app.sh XM6Menu XM6Menu
```

Le résultat est `build/XM6Menu.app`. Les tests se lancent avec `swift test`, après `scripts/build-libmdr.sh`.

## Installer

```bash
scripts/install.sh
```

Le script construit l'application, arrête la copie en cours d'exécution s'il y en a une, copie `XM6Menu.app` dans `/Applications` et la lance. Un autre dossier peut être donné en argument. L'installation dans `/Applications` est nécessaire pour que l'option `Launch at login` fonctionne. Au premier lancement, macOS demande l'accès au Bluetooth.

### Casque renommé

XM6Menu mémorise l'adresse Bluetooth du casque dans les préférences locales du Mac pour le retrouver après un changement de nom. Si tu as déjà renommé ton casque avant le premier lancement ou si plusieurs appareils portent le même nom, utilise `Choose headphones` pour identifier ton WH-1000XM6. Les derniers chiffres de l'adresse permettent de distinguer deux noms identiques.

Ce menu utilise les services Bluetooth déjà connus de macOS. Si le casque renommé manque dans la liste, connecte-le dans les réglages Bluetooth du Mac puis rouvre le panneau. Le choix du casque ne déclenche pas de connexion audio.

## Limites

- **Allumer le casque depuis le Mac est impossible.** Un casque éteint n'écoute plus rien.
- **Un seul contrôleur à la fois.** Le casque n'accepte qu'une application de contrôle en même temps, et la dernière arrivée l'emporte. Quand l'application Sony du téléphone prend la main, XM6Menu cède et ne la reprend pas tout seul : il se reconnecte quand on ouvre son panneau, ce qui prend quelques secondes, et reste en retrait pendant la veille du Mac. Il se reconnecte en revanche au lancement de l'application et quand le casque revient après avoir été déconnecté du Mac (éteint, hors de portée). À l'inverse, ouvrir le panneau déconnecte l'application Sony du téléphone si elle est en cours d'utilisation.
- **L'application ne tire jamais le casque vers le Mac de sa propre initiative.** Si le casque n'est pas relié au Mac, le panneau le dit et propose `Connect to this Mac`.
- **Le protocole n'est pas officiel.** Il a été reconstitué par le projet libre SonyHeadphonesClient ; une mise à jour du casque peut le changer.
- **L'accès Bluetooth est redemandé après chaque recompilation** tant que l'application n'a pas de signature stable (voir ci-dessous).

## Regarder le panneau sans casque

`XM6Menu --preview <scénario> [--dark]` ouvre le panneau dans une vraie fenêtre, avec des données d'exemple (scénarios : `connected`, `ambient-custom-eq`, `alert`, `yielded`, `not-connected`, `choose-headset`, `crowded`...). C'est la seule façon fidèle de juger le visuel : les effets de verre (Liquid Glass) sont dessinés par le système à l'écran, et les images de `--snapshots` les laissent en blanc.

Le panneau fait défiler les réglages lorsque la place manque. Les confirmations et les boutons du bas restent visibles. Le scénario `crowded` simule huit appareils et une alerte. `XM6Menu --check-layout` contrôle les largeurs et quatre hauteurs de panneau. Ajouter `--save <fichier.png>` à `--preview` enregistre une image du panneau puis quitte ; les images en haut de cette page ont été faites ainsi.

## Signature stable

Sans certificat, l'application reçoit une signature de circonstance qui change à chaque construction, et macOS redemande l'accès Bluetooth. Pour l'éviter, créer une fois un certificat de signature local :

1. Ouvrir Trousseaux d'accès, menu Trousseaux d'accès > Assistant de certification > Créer un certificat.
2. Nom : `XM6Menu Local Signing`. Type d'identité : Racine auto-signée. Type de certificat : **Signature de code** (le menu propose « S/MIME (messagerie) » par défaut : ce type ne peut pas signer une application).
3. Valider. Le certificat arrive dans le trousseau « session ».

`scripts/bundle-app.sh` l'utilise dès qu'il existe et l'indique dans sa dernière ligne. À la première signature, macOS demande le mot de passe de session pour autoriser `codesign` à utiliser la clé : choisir « Toujours autoriser ». L'accès Bluetooth est demandé une dernière fois, puis reste acquis.

## Diagnostic

Pour vérifier la taille du vrai panneau, quitte XM6Menu puis lance `/Applications/XM6Menu.app/Contents/MacOS/XM6Menu --check-live` dans le terminal. L'application affiche les données de connexion et la hauteur minimale calculée. Clique sur l'icône du casque pour mesurer le panneau ouvert (`Menu panel`) et la zone des réglages (`Settings viewport`). Ce diagnostic ne modifie aucun réglage du casque.

`XM6Probe` parle au casque comme l'application et écrit un rapport texte.

```bash
scripts/bundle-app.sh XM6Probe XM6Probe
```

```bash
open -W build/XM6Probe.app --args --out "$PWD/build/probe.txt"
```

Avec `--watch <secondes>`, il fait tourner le même contrôleur que l'application et consigne chaque changement. Les options sont décrites en tête de `Sources/XM6Probe/Probe.swift`, et les essais déjà faits dans `docs/manual-checks.md`.

## Organisation du code

- `vendor/SonyHeadphonesClient` : bibliothèque `libmdr` (protocole Sony), en sous-module Git à une version figée.
- `Sources/CMDR` : exposition de l'interface C de la bibliothèque à Swift.
- `Sources/MDRBridge` : seul code Swift qui parle à la bibliothèque et au Bluetooth.
- `Sources/HeadphoneKit` : modèle, logique de liaison et état observé par l'interface, sans dépendance au matériel.
- `Sources/XM6Menu` : l'application.
- `docs/superpowers/specs` : le document de conception.

## Licences

XM6Menu est distribué sous licence MIT, voir `LICENSE`. Il s'appuie sur SonyHeadphonesClient et sur fmt, tous deux sous licence MIT ; leurs textes sont dans `THIRD-PARTY-NOTICES.md`.

## Avertissement

Projet indépendant, sans lien avec Sony. « Sony », « WH-1000XM6 » et « Sound Connect » sont des marques de leurs propriétaires. Le protocole utilisé n'est pas documenté par Sony : l'application est fournie sans garantie, à utiliser à ses propres risques.
