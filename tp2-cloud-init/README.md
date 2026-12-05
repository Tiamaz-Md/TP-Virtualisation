# TP2 — Cloud-Init : personnalisation et automatisation des VM

**Module** : Virtualisation et Cloud Computing — Master BD2C (FSAC)
Réutilise l'image généralisée du TP1 (`ubuntu-template-v1.qcow2` → copie de travail `base-cloud.qcow2`, 2,16 Gio) : cloud-init 26.2 + datasource NoCloud déjà configurés.

## Workflow (profils + inventaire + templates Jinja2)

```
        inventaire/vms.yaml                 profiles/*.yaml
   (nom, hostname, cpu, ram, os, profil)    (packages, service, role, …)
                 │                                │
                 └──────────┬─────────────────────┘
                            ▼
              templates/  user-data.j2 + network-config.j2
                            │
                   scripts/generate.py
                            ▼
     output/<vm>/ : user-data, meta-data, network-config + seed-<vm>.iso
                            │
                   scripts/deploy.sh
                            ▼
                     KVM / libvirt (virt-install --import)
```

## Arborescence

```
tp2-cloud-init/
├── images/                  Image de base généralisée (base-cloud.qcow2, conservée sur l'hôte KVM)
├── cloud-init/              Configurations NoCloud de référence (partie I)
│   ├── user-data.yaml           users + clé SSH + ssh_pwauth:false + nginx + motd + runcmd
│   ├── meta-data.yaml           instance-id / local-hostname
│   └── network-config.yaml      format v2 — statique 192.168.122.200/24 (variante DHCP testée d'abord)
├── profiles/
│   ├── web.yaml                 nginx + service nginx + role web
│   ├── database.yaml            postgresql + service + role database
│   ├── admin.yaml               htop/tcpdump/tree/ncdu/net-tools + role administration
│   └── database-rocky.yaml      compte d'accès seul (role database) : PostgreSQL est installé par Ansible (TP3)
├── templates/
│   ├── user-data.j2             variables {{ hostname }}, {{ username }}, {{ ssh_public_key }},
│   │                            boucle {% for pkg in packages %}, runcmd conditionnel ({{ service }}),
│   │                            sudo_group et package_update optionnels (défauts Ubuntu)
│   └── network-config.j2        interface paramétrable (défaut ens2 relevé sur les VM)
├── inventaire/
│   └── vms.yaml                 vm-web/web01, vm-db/db01, vm-admin/admin01 (nom, cpu, ram, os, profil)
│                                et vm-db-rocky/db01 (Rocky Linux 9 : image, sudo_group, package_update)
├── scripts/
│   ├── generate.py              rend Jinja2 -> output/ + construit les ISO seed (volid cidata)
│   └── deploy.sh                copies indépendantes de l'image de base + virt-install --import
├── output/                      Artefacts générés (user-data, meta-data, network-config, seed ISO)
│   ├── vm-web/  ├── vm-db/  ├── vm-admin/  └── vm-db-rocky/
└── README.md                    Ce fichier
```

## Usage (sur l'hôte KVM)

```bash
# Environnement Python (une fois) : python3 -m venv .venv && ./.venv/bin/pip install Jinja2 PyYAML
./scripts/generate.py                                  # inventaire + profils -> output/ + seeds
./scripts/deploy.sh --dry-run                          # aperçu des commandes de déploiement
./scripts/deploy.sh                                    # déploie les VM de l'inventaire absentes de libvirt
./scripts/deploy.sh --only vm-web                      # une seule VM
```

`deploy.sh` refuse d'écraser un disque existant et ignore les VM déjà définies ; il affiche l'IP (bail DHCP) de chaque VM démarrée.

## Invité Rocky Linux 9 (ajouté pour le TP3)

Le TP3 demande une base de données sous Rocky Linux 9. Même pipeline, avec deux différences portées par l'inventaire :

| Entrée | Rôle |
|---|---|
| `image: rocky-base.qcow2` | image cloud officielle `Rocky-9-GenericCloud-Base-9.9`, au lieu de l'image généralisée du TP1 (`images/METADATA.md`) |
| `sudo_group: wheel` | sous Rocky les administrateurs appartiennent à `wheel`, pas à `sudo` |
| `package_update: false` | image cloud récente : pas de mise à jour des listes au premier démarrage |

`profiles/database-rocky.yaml` ne déclare aucun paquet : Cloud-Init prépare le compte d'accès, l'installation et la configuration de PostgreSQL sont confiées au rôle Ansible `roles/postgresql` du TP3.

Constats utiles pour une image cloud sous `virt-install --graphics none` : l'invité Rocky n'a pas d'agent QEMU (l'adresse vient alors du bail DHCP, `domifaddr --source lease`) et l'image ne démarre pas sans périphérique d'affichage, d'où `--video virtio` dans `deploy.sh`.

## Résultats (détails dans le compte rendu local `RAPPORT.md`)

- VM déployées **sans aucune intervention dans les invités** : hostname, utilisateur par clé (`ssh_pwauth: false`, `PasswordAuthentication no`), réseau (DHCP puis statique vérifiée), paquets et services
- Mini-projet déployé simultanément : **web01** (nginx actif, HTTP 200), **db01** (PostgreSQL 16.15 actif), **admin01** (htop 3.3.0, tree 2.1.1) — motd personnalisé par rôle
- Diagnostic : `cloud-init schema` (erreur YAML détectée hors ligne), `analyze show` (durées par étage), cas d'erreur volontaire (`degraded done`, user-data ignoré) corrigé puis instance propre recréée
- Instances déployées pendant la séance : `bd2c-web` (192.168.122.68), `bd2c-db` (.247), `bd2c-admin` (.252) — mêmes configurations que l'inventaire actuel (`vm-web`, `vm-db`, `vm-admin`)
- **2026-12-05 (TP3)** : `vm-web` (web01), `vm-admin` (admin01) et `vm-db-rocky` (db01, Rocky Linux 9.9) redéployées par le pipeline, `cloud-init status` à `done` (datasource `nocloud`) sur les trois, puis configurées par Ansible
