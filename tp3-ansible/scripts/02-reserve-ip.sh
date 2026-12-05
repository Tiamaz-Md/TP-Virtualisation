#!/usr/bin/env bash
# 02-reserve-ip.sh — TP3 : fixer l'adresse IP d'une VM par bail DHCP statique (réseau libvirt).
#
# L'inventaire Ansible désigne les VM par leur adresse IP ; un bail DHCP dynamique peut
# changer à chaque redémarrage. La réservation ci-dessous associe l'adresse choisie à
# l'adresse MAC de la VM, sans rien modifier à l'intérieur de l'invité.
#
# Usage : sudo ./scripts/02-reserve-ip.sh <nom-vm> <adresse-ip>     (puis redémarrer la VM)
# Plan du TP : web01 = .101, db01 = .102, s01 = .103 (réseau default 192.168.122.0/24)
set -euo pipefail

VM="${1:?usage : $0 <nom-vm> <adresse-ip>}"
IP="${2:?usage : $0 <nom-vm> <adresse-ip>}"
NET="${NET:-default}"
VIRSH="sudo virsh -c qemu:///system"

# Colonne MAC de la ligne correspondant au réseau ($3 = nom du réseau, $5 = adresse MAC)
MAC="$($VIRSH domiflist "$VM" | awk -v n="$NET" '$2 == "network" && $3 == n {print $5}')"
[ -n "$MAC" ] || { echo "Aucune interface de $VM sur le réseau $NET"; exit 1; }

# Une seule réservation par VM : toute entrée qui reprend la même MAC, le même nom ou la
# même adresse (VM recréée, ancien bail) est retirée avant d'ajouter la réservation courante.
# libvirt refuse en effet un doublon sur l'un quelconque de ces trois éléments.
# --live --config : la réservation s'applique aussitôt ET survit à un redémarrage du réseau
# (sans --config, net-update ne modifie que l'état en cours d'exécution).
exists=0
while read -r mac name ip; do
  if [ "$mac" = "$MAC" ] && [ "$ip" = "$IP" ] && [ "$name" = "$VM" ]; then
    exists=1
    continue
  fi
  if [ "$mac" = "$MAC" ] || [ "$name" = "$VM" ] || [ "$ip" = "$IP" ]; then
    $VIRSH net-update "$NET" delete ip-dhcp-host "<host mac='$mac'/>" --live --config
  fi
done < <($VIRSH net-dumpxml "$NET" | sed -n "s/^.*<host mac='\([^']*\)' name='\([^']*\)' ip='\([^']*\)'.*$/\1 \2 \3/p")
[ "$exists" = 1 ] || $VIRSH net-update "$NET" add ip-dhcp-host "<host mac='$MAC' name='$VM' ip='$IP'/>" --live --config

echo ">> $VM : $MAC -> $IP"
$VIRSH net-dumpxml --inactive "$NET" | grep "<host "
echo ">> Le bail s'applique au prochain renouvellement DHCP (redémarrage de la VM)."
