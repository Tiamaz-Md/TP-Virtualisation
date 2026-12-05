#!/usr/bin/env bash
# 01-install-ansible.sh — TP3 : préparer le contrôleur Ansible (hôte KVM, compte non root).
#
# Le sujet indique « sudo apt install -y ansible ». Ubuntu 26.10 ne propose par apt qu'une
# version bêta (ansible-core 2.22.0~beta2) : on installe ansible-core stable depuis PyPI
# dans un environnement virtuel, puis les collections du projet (requirements.yml).
# Les commandes ansible* restent accessibles sans activer le venv via ~/.local/bin
# (répertoire présent dans le PATH par défaut sur Ubuntu).
#
# Usage : ./scripts/01-install-ansible.sh
set -euo pipefail

VENV="${VENV:-$HOME/.venvs/ansible}"
ANSIBLE_CORE_VERSION="${ANSIBLE_CORE_VERSION:-2.22.1}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"

if [ ! -x "$VENV/bin/pip" ]; then
  echo ">> création de l'environnement virtuel $VENV"
  python3 -m venv "$VENV"
fi
"$VENV/bin/pip" install --quiet --upgrade pip
echo ">> installation d'ansible-core $ANSIBLE_CORE_VERSION"
"$VENV/bin/pip" install --quiet "ansible-core==$ANSIBLE_CORE_VERSION"

mkdir -p "$HOME/.local/bin"
for bin in "$VENV"/bin/ansible*; do
  ln -sfn "$bin" "$HOME/.local/bin/$(basename "$bin")"
done

cd "$ROOT"
echo ">> installation des collections (requirements.yml)"
# Appel direct du binaire du venv : ~/.local/bin n'est pas forcément dans le PATH
# d'un shell non interactif.
"$VENV/bin/ansible-galaxy" collection install -r requirements.yml

"$VENV/bin/ansible" --version | head -3
