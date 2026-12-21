# Publier le dépôt en open source

Le dépôt est en ligne depuis le 2026-12-20 : https://github.com/Mouaadag/xm6menu. La recette Homebrew est dans un second dépôt, https://github.com/Mouaadag/homebrew-tap, depuis le 2026-12-21.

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

## Ce qui est en ligne

- `Mouaadag/xm6menu` : la branche locale `public`, poussée sous le nom `main`. Les versions sont des étiquettes (`v1.0.0`) posées sur cette branche.
- `Mouaadag/homebrew-tap` : la recette `Formula/xm6menu.rb`, qui construit l'application depuis une étiquette du premier dépôt.

Ne jamais pousser `main`, `feat/xm6-menu` ni `docs/conception` : ils portent l'ancien historique.

## Mettre à jour la branche `public`

Après de nouveaux changements sur la branche de travail, reporter l'état des fichiers sur `public` par un commit de plus. Remplacer `<branche>` par le nom de la branche de travail :

```bash
git checkout public
```

```bash
git restore --source=<branche> --staged --worktree .
```

```bash
git commit -m "Describe the change"
```

```bash
git checkout <branche>
```

Puis `git push origin public:main`. La branche `public` ne reçoit ainsi que des états de fichiers, jamais l'ancien historique. Ne pas recréer `public` à partir de zéro : elle est en ligne, il faudrait forcer le push.

## Publier une nouvelle version

1. Changer `CFBundleShortVersionString` dans `Resources/XM6Menu-Info.plist`, commiter, puis mettre à jour `public` comme ci-dessus.
2. Poser l'étiquette sur `public` et la pousser avec la branche (ici pour une version 1.0.1) :

```bash
git tag -a v1.0.1 public -m "XM6Menu 1.0.1"
```

```bash
git push origin public:main
```

```bash
git push origin v1.0.1
```

3. Dans la recette, remplacer `tag:` par la nouvelle étiquette et `revision:` par le commit qu'elle désigne :

```bash
git rev-parse 'v1.0.1^{commit}'
```

La recette se modifie dans la copie du tap que Homebrew garde sur le Mac (`brew --repository mouaadag/tap` en donne le dossier). Vérifier avec `brew upgrade xm6menu`, puis commiter et pousser depuis ce dossier.

À savoir sur la recette :

- Elle télécharge fmt elle-même, à la version que la bibliothèque Sony demande (étiquette et commit figés dans le bloc `resource`), parce que Homebrew construit sans accès au réseau. Si le sous-module passe à une version de la bibliothèque qui demande un autre fmt, changer ce bloc.
- Elle donne à SwiftPM le vrai compilateur (`ENV["CC"]`) : la compilation du module C échoue à travers l'enveloppe de compilateur de Homebrew.
- Elle signe l'application de façon ad hoc. Pour son propre Mac, `scripts/install.sh` reste préférable : avec le certificat local, l'accès Bluetooth est conservé d'une construction à l'autre.

## Distribuer une application toute faite

Le dépôt ne propose que la construction depuis les sources, à la main ou par Homebrew. Proposer un téléchargement prêt à l'emploi demande un compte Apple Developer payant : sans signature « Developer ID » ni notarisation par Apple, macOS refuse d'ouvrir une application téléchargée. Le certificat local décrit dans le README ne vaut que sur le Mac où il a été créé.

## Une fois publié

- Les rapports de `XM6Probe` contiennent les noms et adresses Bluetooth des appareils : demander aux personnes qui signalent un problème de les relire avant de les joindre.
- Le protocole n'étant pas officiel, une mise à jour du casque peut casser l'application : indiquer dans les signalements la version du micrologiciel.
