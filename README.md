# Transférer des modifications par patch : publier sans l'historique interne

> Le dépôt interne contient des messages de commit avec des numéros de ticket, des noms de collègues et des noms de machines internes. Le dépôt public ne doit recevoir que le code, sous la forme d'un commit de synchronisation. Vous allez produire ce commit avec `git diff` et `git apply`.

**Niveau** : intermédiaire | **Durée estimée** : 20 min

## Prérequis

- Git 2.32 ou plus (option `--trailer` de `git commit`). Vérifier avec `git --version`
- Savoir lire `git log` et `git diff` : jour 1, chapitre 06
- Un terminal bash. Sous Windows : Git Bash, pas PowerShell
- Aucun compte ni accès réseau au-delà du `git clone` initial : les deux dépôts sont fabriqués sur votre poste

## 1. Cloner l'exercice et fabriquer l'atelier

```bash
git clone https://github.com/FabienSalles/git-patch.git
cd git-patch
bash atelier.sh
```

Le script crée trois dossiers :

- `interne/` : le dépôt de l'équipe, 6 commits. Son historique ne doit jamais sortir ;
- `publication.git` : le dépôt public, qui joue le rôle de la forge publique. C'est un dépôt *nu* (sans répertoire de travail), comme ceux qu'héberge une forge ;
- `public/` : votre clone de `publication.git`, dans lequel vous préparez chaque publication.

Résultat attendu (fin de la sortie du script) :

```
--- interne : git log --oneline --all ---
847d180 fix: numero de telephone, suppression de l'ancien format (TICKET-141)
a5de277 chore: hotes de deploiement et nouveau logo (TICKET-140)
a04a270 feat: tarifs 2026 (TICKET-131, valide avec Marc en comite)
2c954d1 feat: ajout du logo (TICKET-130)
0b73d76 feat: page contact (TICKET-112)
022e1f3 feat: catalogue initial (TICKET-101)

--- public : git log ---
8c497d8 sync: interne@0b73d76
Source-SHA: 0b73d7629b0c745ab04a54c74fcb56799b2578a2
```

**Les deux dépôts n'ont aucun commit en commun**

```mermaid
flowchart RL
    I1(("TICKET-101"))
    I2(("TICKET-112"))
    I3(("TICKET-130"))
    I4(("TICKET-131"))
    I5(("TICKET-140"))
    I6(("TICKET-141"))
    I6 --> I5
    I5 --> I4
    I4 --> I3
    I3 --> I2
    I2 --> I1
    P1(("sync: interne@0b73d76"))
    R0(["<small>interne : main</small>"]) -.- I6
    R1(["<small>public : main</small>"]) -.- P1
    P1 -. "Source-SHA" .-> I2
```

Le seul lien entre les deux dépôts est une ligne du message du commit public : `Source-SHA: 0b73d76…`. Elle note le commit interne qui a été publié. Comme les deux historiques sont indépendants, Git ne peut pas calculer seul « ce qui manque » côté public (pas de `merge`, pas de `cherry-pick` possible entre eux) : il faut lui fournir un patch.

Règles de publication de l'équipe :

1. on publie tout le code, sauf ce qui contient un nom de machine interne (`*.interne.local`). Aujourd'hui, la règle exclut le dossier `infra/` ;
2. le dépôt public ne reçoit ni les messages, ni les auteurs internes : un seul commit `sync: interne@<sha court>`, signé `Equipe publication <publication@exemple.org>`, avec un trailer `Source-SHA` ;
3. on relit le patch avant de l'appliquer.

## 2. Retrouver le point de départ

Le patch doit contenir tout ce qui a changé dans `interne` **depuis la dernière publication**. Il faut donc connaître le commit interne déjà publié. Il est écrit dans le dernier commit public : on le lit, on ne le retient jamais de mémoire.

### Lire le message complet

```bash
cd public
git log -1
```

```
commit 8c497d8…
Author: Equipe publication <publication@exemple.org>

    sync: interne@0b73d76

    Source-SHA: 0b73d7629b0c745ab04a54c74fcb56799b2578a2
```

La dernière ligne est un **trailer** : une paire `Clé: valeur` placée en fin de message, séparée du reste par une ligne vide. C'est la même mécanique que `Signed-off-by:` ou `Co-authored-by:`. Git sait les lire et les écrire, ce qui en fait un endroit fiable pour ranger une métadonnée sans fichier à côté.

### Extraire seulement la valeur

```bash
git log -1 --format='%(trailers:key=Source-SHA,valueonly)'
```

Morceau par morceau :

| Morceau | Rôle |
|---|---|
| `git log` | parcourt l'historique à partir de `HEAD` |
| `-1` | s'arrête au premier commit, donc le plus récent (`-3` donnerait les trois derniers) |
| `--format='…'` | remplace l'affichage habituel par un gabarit. `%h` donnerait le SHA court, `%s` le sujet, `%an` l'auteur |
| `%(trailers)` | affiche tous les trailers du commit |
| `key=Source-SHA` | ne garde que les trailers dont la clé est `Source-SHA` |
| `valueonly` | n'affiche que la valeur, sans `Source-SHA: ` devant |

Résultat attendu :

```
0b73d7629b0c745ab04a54c74fcb56799b2578a2
```

Essayez sans `valueonly`, puis avec `%(trailers)` seul, pour voir la différence. Les guillemets simples autour du gabarit sont obligatoires : sans eux, le shell interpréterait les parenthèses.

Gardez cette valeur dans une variable :

```bash
A=$(git log -1 --format='%(trailers:key=Source-SHA,valueonly)')
echo "$A"
```

`$( … )` exécute la commande et récupère sa sortie. La variable vit dans votre terminal : si vous en ouvrez un autre, relancez la ligne.

`A` est un commit **du dépôt interne** : c'est pour cela que le trailer le stocke. Dans `public/`, ce SHA n'existe pas (`git show "$A"` y échoue, essayez). Il ne prend son sens qu'une fois dans `interne/`.

## 3. Produire le patch, dans le dépôt interne

Le patch se calcule là où se trouvent les deux états à comparer : dans `interne/`. Changez de dossier :

```bash
cd ../interne
git log --oneline
```

### Repérer les deux bornes

```bash
git log --oneline "$A"..main
```

`"$A"..main` liste les commits faits **après** `A`, jusqu'à `main` inclus. `A` lui-même n'en fait pas partie, puisqu'il est déjà publié. Ce sont donc exactement les commits qui manquent côté public. Attendu : les 4 commits TICKET-130 à TICKET-141.

Notez aussi la cible, qui servira au message du commit public :

```bash
B=$(git rev-parse main)
C=$(git rev-parse --short main)
echo "$B $C"
```

- `git rev-parse <nom>` traduit un nom (branche, tag, `HEAD`, `main~2`…) en SHA complet. Ici, `main` est la branche `main` **du dépôt dans lequel vous êtes**, `interne/`. C'est la commande qu'utilisent les scripts pour obtenir un identifiant exact ;
- `--short` donne la version courte (`847d180`), utile pour un message lisible.

### Écrire le patch

```bash
git diff "$A" main -- . ':!infra/' > ../sync.patch
```

Morceau par morceau :

| Morceau | Rôle |
|---|---|
| `git diff` | calcule une différence dans le dépôt courant, `interne/` |
| `"$A" main` | entre deux commits de ce dépôt : l'état déjà publié (`A`) et l'état actuel (`main` d'`interne`). Le résultat contient tout ce qui a changé entre les deux, en une seule différence, quel que soit le nombre de commits intermédiaires |
| `--` | sépare les commits des chemins. Tout ce qui suit est un chemin, même si un fichier s'appelait `main` |
| `.` | le chemin inclus : tout le dépôt |
| `':!infra/'` | le chemin exclu : tout ce qui est sous `infra/` |
| `> ../sync.patch` | écrit le résultat dans un fichier, à côté des deux dépôts, au lieu de l'afficher |

Le dépôt `public/` n'intervient pas dans ce calcul. Le patch est un simple fichier texte : il décrit comment passer de l'état `A` à l'état `main`. Comme `public/` contient exactement l'état `A` (hors exclusions), il pourra recevoir ce patch.

Ouvrez `../sync.patch` dans un éditeur ou avec `cat` : c'est du texte, le même que celui qu'affiche `git diff`. Chaque fichier commence par `diff --git a/… b/…`, suivi des lignes retirées (`-`) et ajoutées (`+`).

### Bien se servir des exclusions

`':!infra/'` est un **pathspec d'exclusion**. Le `:` annonce une option de pathspec, le `!` signifie « sauf ». Points à connaître :

- **Une exclusion a besoin d'une inclusion.** Le `.` dit « tout le dépôt », l'exclusion retire une partie de ce tout. Avec un Git récent, une exclusion seule fonctionne aussi, mais écrire le `.` rend l'intention lisible.
- **Les guillemets simples sont indispensables.** Dans bash et zsh, `!` déclenche l'historique du shell (`!infra` chercherait la dernière commande commençant par `infra`).
- **La forme longue fait la même chose** et se lit mieux dans un script : `':(exclude)infra/'`.
- **On peut en enchaîner plusieurs** : `-- . ':!infra/' ':!*.env' ':!docs/interne/'`.
- **Les motifs acceptent les jokers** : `':!*.env'` exclut tous les fichiers `.env`, à n'importe quel niveau.
- **Toujours tester avant d'écrire le patch**, avec `--stat`, qui liste les fichiers retenus sans le contenu :

  ```bash
  git diff --stat "$A" main -- . ':!infra/'
  ```

  Si un fichier exclu apparaît encore, l'exclusion est mal écrite.

Le même pathspec fonctionne avec `git log`, `git add`, `git status`, `git grep`, `git restore` : `git log --oneline -- . ':!docs/'` montre les commits qui touchent autre chose que la documentation.

## 4. Relire le patch avant de l'appliquer, dans le dépôt public

Le patch est prêt, retour dans le dépôt qui va le recevoir :

```bash
cd ../public
```

`git apply` sait **lire** un patch sans rien modifier. Toutes les commandes de cette étape et de la suivante sont sans effet sur vos fichiers.

```bash
git apply --stat ../sync.patch
git apply --summary ../sync.patch
```

- `--stat` : un fichier par ligne, avec le nombre de lignes ajoutées et retirées. Il donne la taille du changement.
- `--summary` : seulement les opérations sur les fichiers, `create mode` (création), `delete mode` (suppression), `rename` (renommage), `mode change` (droits). C'est la plus utile avant une publication : un nouveau fichier saute aux yeux, alors qu'il se noie dans un long `--stat`.

Lisez la sortie de `--summary` avec la règle 1 en tête. **Un fichier ne devrait pas partir.** Ouvrez-le dans `../interne` pour vérifier. Pour régénérer le patch, retournez dans `interne/` (`cd ../interne`), relancez la commande de l'étape 3 en ajoutant l'exclusion qui manque (voir « Bien se servir des exclusions »), puis revenez dans `public/` et relancez `--summary` : le fichier doit avoir disparu.

## 5. Vérifier que le patch s'applique

```bash
git apply --check ../sync.patch
```

`--check` simule l'application : il dit si chaque modification trouverait sa place dans les fichiers du dossier courant, sans rien écrire. Aucune sortie veut dire que tout s'appliquerait.

Ici, il échoue sur un fichier. Lisez le message d'erreur : il nomme le fichier et la raison. Indice : regardez comment ce fichier apparaît dans `../sync.patch`, puis cherchez dans `git diff --help` l'option qui écrit le contenu complet de ce type de fichier. Ajoutez-la à la commande de l'étape 3 (dans `interne/`), régénérez le patch, puis relancez `--check` depuis `public/` jusqu'à ce qu'il ne dise plus rien.

## 6. Appliquer et committer

### Appliquer

```bash
git apply --index ../sync.patch
git status
git diff --cached --stat
```

- `git apply` sans option modifie les fichiers du répertoire de travail seulement. Les fichiers créés ne sont pas suivis et les suppressions ne sont pas enregistrées : il faudrait ensuite des `git add` et `git rm`.
- `git apply --index` modifie les fichiers **et** l'index : créations, modifications et suppressions sont déjà prêtes à committer. `git status` les montre en vert.
- `git diff --cached` montre ce qui est dans l'index, donc ce que le prochain commit contiendra. C'est la dernière relecture possible.

Si `git apply` échoue alors que `--check` passait, rien n'est appliqué : `git apply` est tout ou rien, il ne laisse jamais un patch à moitié posé.

### Committer avec l'identité de publication

```bash
git -c user.name="Equipe publication" -c user.email="publication@exemple.org" \
  commit -m "sync: interne@$C" \
  --trailer "Source-SHA=$B"
```

Morceau par morceau :

| Morceau | Rôle |
|---|---|
| `git -c user.name="…" -c user.email="…"` | fixe une configuration **pour cette seule commande**, sans toucher à votre `~/.gitconfig`. L'auteur et le committer du commit seront `Equipe publication`. La commande suivante retrouve votre identité habituelle |
| `\` en fin de ligne | coupe une longue commande sur plusieurs lignes. Rien ne doit suivre le `\`, pas même un espace |
| `-m "sync: interne@$C"` | le sujet du commit. `$C` est le SHA court interne noté à l'étape 3, ici `847d180` |
| `--trailer "Source-SHA=$B"` | ajoute en fin de message la ligne `Source-SHA: <SHA complet>`. C'est elle que l'étape 2 lira à la prochaine publication |

Vérifiez ce que vous venez de créer :

```bash
git log -1
git log -1 --format='%(trailers:key=Source-SHA,valueonly)'
```

La seconde commande doit afficher la même valeur que `echo "$B"`.

## 7. Vérifier, puis publier

```bash
git log --format='%h %an %s%n%(trailers)'
diff -r -x .git -x infra -x deploy ../interne .
grep -r 'interne.local' --exclude-dir=.git . || echo "aucun nom de machine interne"
git push origin main
```

- `git log --format='%h %an %s%n%(trailers)'` : pour chaque commit, le SHA court (`%h`), l'auteur (`%an`), le sujet (`%s`), un retour à la ligne (`%n`) et les trailers. Attendu : deux commits `sync`, signés `Equipe publication`, chacun avec son `Source-SHA`.
- `diff -r -x .git -x infra -x deploy ../interne .` : ce n'est pas Git mais l'outil `diff` du système. `-r` compare les deux dossiers récursivement, `-x` ignore un nom. Aucune sortie veut dire que le dépôt public est identique à l'interne, hors exclusions.
- `grep -r 'interne.local' --exclude-dir=.git .` : cherche le motif dans tous les fichiers, sauf dans `.git`. `|| echo …` n'affiche le message que si `grep` n'a rien trouvé.
- `git push origin main` : envoie la branche `main` vers `publication.git`. On nomme toujours la branche : un `git push --all` ou `--tags` depuis un mauvais dépôt publierait d'autres références.

**Après la publication**

```mermaid
flowchart RL
    I2(("TICKET-112"))
    I6(("TICKET-141"))
    I6 -.-> I2
    P1(("sync: interne@0b73d76"))
    P2(("sync: interne@847d180"))
    P2 --> P1
    R0(["<small>interne : main</small>"]) -.- I6
    R1(["<small>public : main</small>"]) -.- P2
    P1 -. "Source-SHA" .-> I2
    P2 -. "Source-SHA" .-> I6
```

## 8. Pourquoi pas `git format-patch` ici ?

```bash
git -C ../interne format-patch -1 --stdout main | head -5
```

- `git -C ../interne` : exécute la commande **comme si vous étiez dans `../interne`**, sans faire de `cd`. Vous restez dans `public/`. C'est pratique pour une commande ponctuelle sur un autre dépôt, et c'est ce qu'utilisent les scripts. On aurait pu écrire toutes les étapes de l'exercice ainsi, au prix de commandes plus longues et de la question « dans quel dépôt est ce `main` ? » ;
- `git format-patch -1 main` produit un fichier par commit (ici le dernier de `main`, dans `interne`), au format d'un e-mail ;
- `--stdout` l'affiche au lieu d'écrire un fichier ;
- `| head -5` ne garde que les 5 premières lignes.

Regardez les lignes `From:` et `Subject:`. `git format-patch` et `git am` transportent l'auteur, la date et le message de chaque commit. C'est leur intérêt quand on veut conserver l'attribution (rapatrier la contribution d'une personne extérieure, par exemple), et exactement ce que la règle 2 interdit ici.

| | `git diff` + `git apply` | `git format-patch` + `git am` |
|---|---|---|
| Contenu | une seule différence entre deux états | un fichier par commit |
| Auteur et message | perdus, on recrée le commit | conservés |
| Commit créé à l'application | non, on committe soi-même | oui, un par patch |
| Usage ici | publier sans l'historique interne | rapatrier une contribution en gardant son auteur |

## Critères de réussite

- Le dépôt `publication.git` contient deux commits `sync`, sans aucun message, auteur ni nom de machine interne
- Le trailer `Source-SHA` du dernier commit public vaut le `git rev-parse main` d'`interne/`
- Vous savez expliquer ce que font `rev-parse`, `A..main`, `--format='%(trailers…)'`, un pathspec `':!…'`, `--summary`, `--check`, `--binary`, `--index`, `-c` et `--trailer`
- Vous savez dire pourquoi `git diff` / `git apply` plutôt que `git format-patch` / `git am` dans ce sens

## Variante

Ajoutez un commit dans `interne/` (un nouveau fichier `src/stock.yaml`), puis refaites une synchronisation complète sans relire cet énoncé.
