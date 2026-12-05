# `images/` — images de base (copies locales, présentes ici)

| Fichier | Taille virtuelle / fichier | SHA-256 | Emplacements |
|---|---|---|---|
| `base-cloud.qcow2` | 15 Gio / 2,16 Go (2 345 566 208 octets) | `4abc0ab64eb41d9c0dd21508e7e7c24abcee7e40a9173dfd43e57daee50e379a` | **ce dossier** • hôte KVM : `/var/lib/libvirt/images/base-cloud.qcow2` |
| `rocky-base.qcow2` | 10 GiB / 649 199 616 octets | `4f88f4209de50813d8054ab97309e7169a580206a0c4ea04f375d36c4846d50e` | **ce dossier** • hôte KVM : `/var/lib/libvirt/images/rocky-base.qcow2` |

`base-cloud.qcow2` = copie **compressée** (`qemu-img convert -c`) du template généralisé du TP1
(`ubuntu-template-v1.qcow2`, qui reste intact). Image de base utilisée par
`scripts/deploy.sh` pour créer un disque indépendant par VM (`virt-install --import`).

`rocky-base.qcow2` = image cloud officielle **Rocky Linux 9.9** (« GenericCloud Base »),
téléchargée depuis `download.rockylinux.org` le 2026-12-05 pour l'invité `db01` du TP3.
Contrôles faits avant le premier démarrage : somme SHA-256 identique au fichier `CHECKSUM`
publié avec l'image, et signature GPG de ce fichier `CHECKSUM` valide (« Good signature »,
clé de publication « Rocky Enterprise Software Foundation - Release key 2022 »). Image non
modifiée : un disque indépendant en est copié pour chaque VM (`image: rocky-base.qcow2`
dans `inventaire/vms.yaml`).
