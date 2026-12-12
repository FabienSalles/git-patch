#!/usr/bin/env bash
#
# atelier.sh : fabrique le materiel local de l'exercice git-patch.
#
# Cree, dans le repertoire courant :
#   interne/          le depot interne de l'equipe. Son historique ne doit
#                     jamais sortir : messages avec tickets, auteurs internes,
#                     noms de machines internes.
#   publication.git   le depot public (bare). Il joue le role de la forge
#                     publique.
#   public/           le clone de publication.git dans lequel on prepare
#                     chaque publication.
#
# Le script est idempotent : il supprime et recree ces trois dossiers.
#
# bash atelier.sh --solution : fabrique un atelier neuf dans solution/ (votre
# travail n'est pas touche), puis y rejoue la correction pas a pas.
#
set -euo pipefail

MODE="${1:-}"
RACINE="$(pwd)"
[ "$MODE" = "--solution" ] && RACINE="$RACINE/solution" && mkdir -p "$RACINE"
INTERNE="$RACINE/interne"
PUBLICATION="$RACINE/publication.git"
PUBLIC="$RACINE/public"

rm -rf "$INTERNE" "$PUBLICATION" "$PUBLIC"

horodate() {
  export GIT_AUTHOR_DATE="2026-02-02T$1:00+01:00"
  export GIT_COMMITTER_DATE="2026-02-02T$1:00+01:00"
}

identite() {
  export GIT_AUTHOR_NAME="$1" GIT_AUTHOR_EMAIL="$2"
  export GIT_COMMITTER_NAME="$1" GIT_COMMITTER_EMAIL="$2"
}

logo() {
  printf '\211PNG\r\n\032\n\000\000\000\rIHDR\000\000\000\001\000\000\000\001\010\006\000\000\000%s' "$1"
}

# --- 1. le depot interne ------------------------------------------------------
git init -q -b main "$INTERNE"
cd "$INTERNE"
git config commit.gpgsign false
git config core.autocrlf false

identite "Alice Martin" "alice.martin@interne.local"
mkdir -p src infra
cat > README.md <<'EOT'
# Catalogue

Application de consultation du catalogue.
EOT
cat > src/catalogue.yaml <<'EOT'
catalogue:
  - produit: velo
    prix: 450
  - produit: trottinette
    prix: 320
EOT
cat > src/obsolete.yaml <<'EOT'
ancien_format: true
EOT
cat > infra/deploy.yml <<'EOT'
build:
  serveur: srv-build-07.interne.local
  utilisateur: deploy-catalogue
EOT
horodate 09:00
git add .
git commit -q -m "feat: catalogue initial (TICKET-101)"

identite "Bruno Keller" "bruno.keller@interne.local"
cat > src/contact.yaml <<'EOT'
contact:
  email: contact@exemple.org
  telephone: "+33 1 00 00 00 00"
EOT
horodate 10:00
git add src/contact.yaml
git commit -q -m "feat: page contact (TICKET-112)"
PREMIERE_SYNC="$(git rev-parse HEAD)"

identite "Alice Martin" "alice.martin@interne.local"
mkdir -p assets
logo "v1" > assets/logo.png
horodate 11:00
git add assets/logo.png
git commit -q -m "feat: ajout du logo (TICKET-130)"

identite "Bruno Keller" "bruno.keller@interne.local"
cat > src/catalogue.yaml <<'EOT'
catalogue:
  - produit: velo
    prix: 470
  - produit: trottinette
    prix: 320
  - produit: casque
    prix: 45
EOT
cat > src/tarifs.yaml <<'EOT'
tarifs:
  annee: 2026
  remise_etudiant: 10
EOT
horodate 14:00
git add src
git commit -q -m "feat: tarifs 2026 (TICKET-131, valide avec Marc en comite)"

identite "Alice Martin" "alice.martin@interne.local"
mkdir -p deploy
cat > deploy/hosts.yml <<'EOT'
hotes:
  production: app-catalogue-01.interne.local
  recette: app-catalogue-rec.interne.local
EOT
cat > infra/deploy.yml <<'EOT'
build:
  serveur: srv-build-09.interne.local
  utilisateur: deploy-catalogue
EOT
logo "v2" > assets/logo.png
horodate 15:00
git add deploy infra assets
git commit -q -m "chore: hotes de deploiement, nouveau serveur de build et nouveau logo (TICKET-140)"

identite "Bruno Keller" "bruno.keller@interne.local"
sed -i.bak 's/+33 1 00 00 00 00/+33 1 23 45 67 89/' src/contact.yaml && rm src/contact.yaml.bak
git rm -q src/obsolete.yaml
horodate 16:00
git add src
git commit -q -m "fix: numero de telephone, suppression de l'ancien format (TICKET-141)"

git tag v1.0 "$PREMIERE_SYNC"

# --- 2. le depot public : une premiere publication, sans historique interne ---
git init -q --bare -b main "$PUBLICATION"

identite "Equipe publication" "publication@exemple.org"
git clone -q -c core.autocrlf=false "$PUBLICATION" "$PUBLIC" 2>/dev/null
cd "$PUBLIC"
git config commit.gpgsign false
git -C "$INTERNE" archive "$PREMIERE_SYNC" -- . ':!infra' | tar -x -C "$PUBLIC"
horodate 17:00
git add .
git commit -q -m "sync: interne@$(git -C "$INTERNE" rev-parse --short "$PREMIERE_SYNC")" \
  --trailer "Source-SHA=$PREMIERE_SYNC"
git push -q origin main

unset GIT_AUTHOR_NAME GIT_AUTHOR_EMAIL GIT_COMMITTER_NAME GIT_COMMITTER_EMAIL
unset GIT_AUTHOR_DATE GIT_COMMITTER_DATE

if [ "$MODE" = "--solution" ]; then
  montre() { printf '\n\033[1m$ %s\033[0m\n' "$1"; eval "$1"; }
  etape() { printf '\n\033[1;33m== %s ==\033[0m\n' "$1"; }
  note() { printf '\033[2m# %s\033[0m\n' "$1"; }

  cd "$PUBLIC"
  etape "2. Retrouver le point de depart (dans public/)"
  montre "git log -1"
  montre "A=\$(git log -1 --format='%(trailers:key=Source-SHA,valueonly)'); echo \"\$A\""

  cd "$INTERNE"
  etape "3. Produire le patch (dans interne/)"
  montre "git log --oneline \"\$A\"..main"
  montre "git diff --stat \"\$A\"..main"
  montre "git diff --stat \"\$A\"..main -- ':!infra/'"
  note "infra/deploy.yml a disparu de la liste"
  montre "git diff \"\$A\"..main -- ':!infra/' > ../sync.patch"

  cd "$PUBLIC"
  etape "4. Relire le patch (dans public/)"
  montre "cat ../sync.patch"
  note "deploy/hosts.yml ajoute des noms de machines internes (*.interne.local) : la regle 1 interdit de le publier"
  cd "$INTERNE"
  montre "git diff \"\$A\"..main -- ':!infra/' ':!deploy/' > ../sync.patch"
  cd "$PUBLIC"
  montre "grep -n 'interne\\.local' ../sync.patch || echo 'patch propre'"
  montre "git apply --stat ../sync.patch"
  montre "git apply --summary ../sync.patch"

  etape "5. Verifier que le patch s'applique"
  montre "git apply --check ../sync.patch || true"
  note "sans --binary, on ne peut pas appliquer un patch qui contient un fichier binaire (ici assets/logo.png) :"
  note "git diff n'y ecrit que 'Binary files ... differ', sans le contenu du fichier, git apply n'a rien pour le recreer"
  montre "grep -n 'Binary files' ../sync.patch"
  cd "$INTERNE"
  montre "git diff --binary \"\$A\"..main -- ':!infra/' ':!deploy/' > ../sync.patch"
  cd "$PUBLIC"
  note "avec --binary, git diff encode le contenu du fichier dans le patch, dans un bloc 'GIT binary patch'"
  montre "grep -n -A1 'GIT binary patch' ../sync.patch"
  montre "git apply --check ../sync.patch && echo 'le patch s applique'"

  etape "6. Appliquer et committer"
  montre "git apply --index ../sync.patch"
  montre "git status --short"
  montre "B=\$(git -C ../interne rev-parse main); C=\$(git -C ../interne rev-parse --short main); echo \"\$B \$C\""
  montre "git -c user.name='Equipe publication' -c user.email='publication@exemple.org' commit -q -m \"sync: interne@\$C\" --trailer \"Source-SHA=\$B\""

  etape "7. Verifier, puis publier"
  montre "git log --format='%h %an %s%n%(trailers)'"
  montre "diff -r -x .git -x infra -x deploy ../interne . && echo 'identique hors exclusions'"
  montre "grep -r 'interne.local' --exclude-dir=.git . || echo 'aucun nom de machine interne'"
  montre "git push -q origin main && git -C ../publication.git log --oneline main"

  etape "8. Pourquoi pas git format-patch ici ?"
  cd "$INTERNE"
  montre "git format-patch \"\$A\"..main"
  note "un fichier par commit, la ou git diff produisait une seule difference"
  montre "head -5 0001-*.patch"
  montre "head -5 ../sync.patch"
  note "From: et Subject: emportent l'auteur et le message internes, sync.patch ne contient que le code"
  montre "rm 0*.patch"

  printf '\nSolution rejouee dans %s\n' "$RACINE"
  exit 0
fi

echo "Atelier pret dans $RACINE"
echo
echo "--- interne : git log --oneline --all ---"
git -C "$INTERNE" log --oneline --all
echo
echo "--- public : git log ---"
git -C "$PUBLIC" log --format='%h %s%n%(trailers)'
