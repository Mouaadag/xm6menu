# Publier le dépôt en open source

Rien n'est publié tant que ces étapes ne sont pas faites : le dépôt est local, sans dépôt distant.

## Ce qui est déjà prêt

- `LICENSE` : licence MIT, au nom de « XM6Menu contributors ». La bibliothèque dont dépend le projet est elle aussi sous MIT.
- `THIRD-PARTY-NOTICES.md` : licences de SonyHeadphonesClient et de fmt.
- `README.md` en anglais et `README.fr.md` en français, avec un avertissement : projet indépendant de Sony, marques citées, absence de garantie.
- `.gitignore` : les dossiers de construction (`build/`, `.build/`) et de travail (`.superpowers/`) ne sont pas suivis.
- La bibliothèque Sony n'est pas copiée dans le dépôt : c'est un sous-module Git qui pointe vers son dépôt public, à une version figée.
- Les fichiers suivis ne contiennent ni adresse Bluetooth réelle, ni nom d'appareil personnel, ni chemin de dossier personnel (vérifié par recherche le 2026-12-14).

## À décider avant de publier

### 1. L'historique Git (décidé le 2026-12-14)

Choix retenu : **un historique neuf**, signé de l'identité Git habituelle. La branche locale `public` contient l'état des fichiers en un seul commit ; c'est elle qui sera poussée. L'historique complet reste sur `main` et `feat/xm6-menu`, en local uniquement.

Pourquoi ne pas pousser l'historique complet : d'anciennes versions de fichiers y contiennent deux noms d'appareils personnels et un fragment d'identifiant du casque. Ils ont été retirés des fichiers actuels, donc de la branche `public`.

L'adresse e-mail de l'auteur est visible sur le commit public. Pour la masquer plus tard, GitHub fournit une adresse anonyme de la forme `<numéro>+<pseudo>@users.noreply.github.com` (Settings > Emails).

### 2. La licence

MIT est permissive : chacun peut réutiliser le code, y compris dans un produit fermé, en conservant la mention de copyright. Pour imposer que les versions modifiées restent libres, choisir plutôt la GPL v3 ; la dépendance sous MIT reste compatible. Le nom du titulaire dans `LICENSE` peut être remplacé par un nom propre.

### 3. Le nom

« XM6Menu » reprend une partie du nom d'un produit Sony. C'est courant pour des outils compagnons, et l'avertissement du README précise l'absence de lien avec Sony ; un nom sans référence au modèle écarte tout risque de réclamation.

### 4. Les documents de conception

`docs/superpowers/` (conception et plan) et `docs/manual-checks.md` décrivent comment le projet a été construit, en français. Ils peuvent être publiés tels quels ou retirés ; ils ne contiennent pas de donnée personnelle.

## Publier sur GitHub

Ces étapes supposent un compte GitHub. Remplacer `<pseudo>` par le nom du compte.

### Étape 1 : vérifier la branche `public`

Elle existe déjà. Elle doit contenir un seul commit :

```bash
git log --oneline public
```

Si le code a changé depuis sa création, la mettre à jour d'abord (voir « Mettre à jour la branche `public` » plus bas).

### Étape 2 : créer le dépôt et pousser

Créer un dépôt vide sur https://github.com/new (sans README ni licence, ils existent déjà), puis :

```bash
git remote add origin https://github.com/<pseudo>/xm6menu.git
```

Pousser la branche `public` sous le nom `main` du dépôt distant :

```bash
git push -u origin public:main
```

Ne jamais pousser `main`, `feat/xm6-menu` ni `docs/conception` : ils portent l'ancien historique.

### Étape 3 : vérifier la page du dépôt

Sur GitHub, l'onglet des commits ne doit montrer qu'un commit, et le dossier `vendor/SonyHeadphonesClient` doit apparaître comme un lien vers le dépôt de la bibliothèque.

### Étape 4 : vérifier depuis une copie neuve

```bash
git clone --recurse-submodules https://github.com/<pseudo>/xm6menu.git /tmp/xm6menu-check
```

Puis, dans cette copie, `scripts/build-libmdr.sh` et `swift test` doivent réussir. C'est la preuve qu'un inconnu peut construire le projet.

### Étape 5 : présenter le dépôt

- Description et sujets (« topics ») sur la page GitHub : `macos`, `menu-bar`, `sony`, `wh-1000xm6`, `swiftui`.
- Une capture d'écran du panneau dans le README aide beaucoup ; la prendre sur des données d'exemple avec `XM6Menu --preview connected`, pas sur ses propres appareils.

## Mettre à jour la branche `public`

Après de nouveaux changements sur la branche de travail (ici `main`, une fois le travail fusionné), reporter l'état des fichiers sur `public` par un commit de plus :

```bash
git checkout public
```

```bash
git restore --source=main --staged --worktree .
```

```bash
git commit -m "Describe the change"
```

```bash
git checkout main
```

Puis `git push origin public:main`. La branche `public` ne reçoit ainsi que des états de fichiers, jamais l'ancien historique.

## Distribuer une application toute faite

Le dépôt ne propose que la construction depuis les sources. Proposer un téléchargement prêt à l'emploi demande un compte Apple Developer payant : sans signature « Developer ID » ni notarisation par Apple, macOS refuse d'ouvrir une application téléchargée. Le certificat local décrit dans le README ne vaut que sur le Mac où il a été créé.

## Une fois publié

- Les rapports de `XM6Probe` contiennent les noms et adresses Bluetooth des appareils : demander aux personnes qui signalent un problème de les relire avant de les joindre.
- Le protocole n'étant pas officiel, une mise à jour du casque peut casser l'application : indiquer dans les signalements la version du micrologiciel.
