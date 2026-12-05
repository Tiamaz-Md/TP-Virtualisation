#!/usr/bin/env bash
# 03-build-minio.sh — TP3 : construire les binaires minio et mc (linux/amd64) depuis les
# sources officielles, puis les placer dans roles/minio/files/.
#
# Pourquoi : le sujet prévoit des binaires fournis par l'enseignant. À défaut (et parce que
# dl.min.io ne distribue plus les binaires — HTTP 410, projets archivés), on construit les
# deux derniers tags de release publiés, avec la chaîne Go déclarée par chaque projet.
# Provenance : dépôts officiels github.com/minio/minio et github.com/minio/mc, à un tag précis.
# Les binaires ne sont jamais versionnés (dépôt Git) ; leurs sommes SHA-256 sont notées dans
# inventory/group_vars/objectstorage/main.yml et vérifiées par le rôle avant installation.
#
# Usage : ./scripts/03-build-minio.sh        (sur le contrôleur ; apt installe Go si besoin)
set -euo pipefail

MINIO_TAG="${MINIO_TAG:-RELEASE.2025-10-15T17-29-55Z}"   # dernière release de minio
MC_TAG="${MC_TAG:-RELEASE.2025-08-13T08-35-41Z}"         # dernière release de mc
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BUILD="${BUILD:-$HOME/bd2c/build-minio}"

command -v go >/dev/null 2>&1 || {
  echo ">> installation de Go (golang-go)"
  sudo apt-get update -qq && sudo apt-get install -y golang-go
}

mkdir -p "$BUILD/bin" && cd "$BUILD"     # bin/ reçoit les exécutables
clone() {   # clone <url> <tag> <dossier> : copie superficielle du seul tag demandé
  [ -d "$3/.git" ] || git clone -q --depth 1 --branch "$2" "$1" "$3"
}

build() {   # build <dossier> <binaire> <chaîne go.mod> : recette du Makefile amont
  local dir="$1" bin="$2" toolchain="$3"
  ( cd "$dir"
    echo ">> $dir : $(git describe --tags 2>/dev/null) — commit $(git rev-parse HEAD)"
    local ldflags
    # MINIO_RELEASE / MC_RELEASE : préfixe posé par les constructions de release amont
    # (lu par gen-ldflags.go), sinon le binaire s'annonce « DEVELOPMENT.<date du commit> ».
    ldflags="$(MINIO_RELEASE=RELEASE MC_RELEASE=RELEASE GIT_CONFIG_COUNT=1 \
               GIT_CONFIG_KEY_0=advice.detachedHead GIT_CONFIG_VALUE_0=false \
               go run buildscripts/gen-ldflags.go)"
    # La première exécution télécharge la chaîne Go manquante (golang.org/toolchain via
    # le proxy) : un incident réseau transitoire justifie un nouvel essai.
    local ok=0 attempt
    for attempt in 1 2 3; do
      if CGO_ENABLED=0 GOTOOLCHAIN="$toolchain" go build -tags kqueue -trimpath \
           --ldflags "$ldflags" -o "$BUILD/bin/$bin"; then
        ok=1; break
      fi
      echo "   échec de la compilation (tentative $attempt/3), nouvel essai…"
    done
    [ "$ok" = 1 ] )
}

echo ">> Récupération des sources"
clone https://github.com/minio/minio.git "$MINIO_TAG" minio
clone https://github.com/minio/mc.git "$MC_TAG" mc

# Chaîne Go indiquée par « toolchain » dans le go.mod de chaque tag
MINIO_GO="$(awk '$1 == "toolchain" {print $2}' minio/go.mod)"
MC_GO="$(awk '$1 == "toolchain" {print $2}' mc/go.mod)"
build minio minio "${MINIO_GO:-local}"
build mc mc "${MC_GO:-local}"

echo ">> Installation dans roles/minio/files/"
mkdir -p "$ROOT/roles/minio/files"
install -m 0755 bin/minio "$ROOT/roles/minio/files/minio"
install -m 0755 bin/mc "$ROOT/roles/minio/files/mc"
"$ROOT/roles/minio/files/minio" --version
"$ROOT/roles/minio/files/mc" --version | head -1
echo ">> Sommes de contrôle (à reporter dans inventory/group_vars/objectstorage/main.yml)"
( cd "$ROOT/roles/minio/files" && sha256sum minio mc )
