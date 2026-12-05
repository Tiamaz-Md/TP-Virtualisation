#!/usr/bin/env bash
# 04-trust-ssh-keys.sh — TP3 : inscrire dans ~/.ssh/known_hosts les clés SSH des VM de
# l'inventaire, après contrôle (ansible.cfg garde host_key_checking = True).
#
# Pour chaque VM, les clés présentées par son serveur SSH (ssh-keyscan) sont comparées à
# celles lues dans la VM (fichiers /etc/ssh/ssh_host_*_key.pub) : en cas d'accord seulement,
# elles remplacent les anciennes entrées de son adresse. Une VM recréée possède de nouvelles
# clés ; sans cette mise à jour, Ansible refuse de s'y connecter
# (« REMOTE HOST IDENTIFICATION HAS CHANGED »).
#
# Usage : ./scripts/04-trust-ssh-keys.sh        (contrôleur ; VM démarrées, cloud-init terminé)
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PYTHON="$HOME/.venvs/ansible/bin/python"; [ -x "$PYTHON" ] || PYTHON=python3
cd "$ROOT"
# Mêmes paramètres de connexion qu'Ansible (lues dans ansible.cfg) ; le « ~ » de la clé est
# développé si la version d'Ansible le laisse tel quel
cfg() { ansible-config dump --only-changed 2>/dev/null | awk -F' = ' -v n="$1" '$1 ~ "^" n "\\(" {print $2}'; }
KEY="$(cfg DEFAULT_PRIVATE_KEY_FILE)"
LOGIN="$(cfg DEFAULT_REMOTE_USER)"
[ -n "$KEY" ] || KEY="$HOME/.ssh/bd2c_tp2"
[ -n "$LOGIN" ] || LOGIN=etudiant
KEY="${KEY/#\~/$HOME}"
KH="$HOME/.ssh/known_hosts"
TMP="$(mktemp)"
trap 'rm -f "$TMP"' EXIT

# Hôtes et adresses de l'inventaire YAML
HOSTS="$("$PYTHON" - "$ROOT/inventory/hosts.yml" <<'PY'
import sys, yaml
inv = yaml.safe_load(open(sys.argv[1], encoding="utf-8"))
for group in inv["all"]["children"].values():
    for name, variables in group.get("hosts", {}).items():
        print(name, variables.get("ansible_host", name))
PY
)"

[ -f "$KH" ] || { : > "$KH"; chmod 600 "$KH"; }
rc=0
while read -r name ip; do
  # Clés présentées sur le réseau par le serveur SSH de la VM (les lignes de commentaire
  # de ssh-keyscan sont ignorées)
  wire="$( (ssh-keyscan -T 5 -t ed25519,ecdsa,rsa "$ip" 2>/dev/null || true) | awk '!/^#/ {print $2, $3}' | sort)"
  # Clés lues dans la VM ; cette lecture n'utilise pas known_hosts (première confiance
  # limitée à un fichier temporaire, aussitôt supprimé). ssh -n : la connexion ne consomme
  # pas l'entrée de la boucle.
  inside="$( (ssh -n -i "$KEY" -o BatchMode=yes -o ConnectTimeout=8 -o LogLevel=ERROR \
                   -o StrictHostKeyChecking=accept-new -o UserKnownHostsFile="$TMP" \
                   "$LOGIN@$ip" 'cat /etc/ssh/ssh_host_*_key.pub' || true) | awk '{print $1, $2}')"
  ok=1
  while read -r type key; do
    grep -qxF "$type $key" <<< "$inside" || ok=0
  done <<< "$wire"
  if [ -z "$wire" ] || [ "$ok" != 1 ]; then
    echo "!! $name ($ip) : clés non concordantes ou VM injoignable, rien inscrit"
    rc=1
    continue
  fi
  ssh-keygen -R "$ip" -f "$KH" >/dev/null 2>&1 || true
  while read -r type key; do echo "$ip $type $key" >> "$KH"; done <<< "$wire"
  echo ">> $name ($ip) : clés du serveur SSH identiques à celles de la VM, inscrites dans known_hosts"
  awk -v ip="$ip" '$1 == ip' "$KH" | ssh-keygen -lf - | sed 's/^/     /'
done <<< "$HOSTS"
exit $rc
