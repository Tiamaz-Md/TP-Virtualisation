# Rôle `minio`

MinIO en service systemd natif, mono-noeud : installation contrôlée des binaires, service
démarré avec un compte système dédié, buckets, compte applicatif limité à un seul bucket par
une politique S3, et ports réservés au réseau du laboratoire. Une réexécution ne modifie
rien et n'efface aucune donnée.

## Variables

| Variable | Défaut | Rôle |
|---|---|---|
| `minio_data_dir` | `/srv/minio/data` | répertoire des données (jamais supprimé) |
| `minio_api_port` | `9000` | port de l'API S3 |
| `minio_console_port` | `9001` | port de la console d'administration |
| `minio_root_user` | `fsacadmin` | compte administrateur du service |
| `minio_app_user` | `fsacapp` | compte applicatif |
| `minio_app_bucket` | `raw` | unique bucket accessible au compte applicatif |
| `minio_app_policy` | `fsacapp-raw` | nom de sa politique S3 |
| `minio_policy_dir` | `/etc/minio/policies` | fichiers de politique déposés |
| `minio_buckets` | `[raw, processed, warehouse]` | buckets attendus |
| `minio_binaries` | — (obligatoire) | `version` et `sha256` de `minio` et `mc` |
| `minio_firewall_manage` | `true` | active ufw et n'ouvre que les ports du service |
| `minio_allowed_sources` | `[]` | réseaux autorisés à joindre l'API et la console |
| `vault_minio_root_password`, `vault_minio_app_password` | — (**Vault**) | mots de passe |

Valeurs du TP : `inventory/group_vars/objectstorage/main.yml` (variables) et
`inventory/group_vars/objectstorage/vault.yml` (secrets chiffrés).

## Déroulement

1. vérifier sur le contrôleur la somme SHA-256 de chaque binaire de `files/`, refuser
   tout fichier absent ou modifié ;
2. créer le compte système `minio` et le répertoire de données ;
3. copier les binaires dans `/usr/local/bin`, puis revérifier leur SHA-256 sur la cible ;
4. générer `/etc/minio.env` (secrets, `root:minio`, `0640`, `no_log: true`) et l'unité
   `/etc/systemd/system/minio.service` à partir des templates ; les handlers rechargent
   systemd puis redémarrent le service, uniquement si un de ces fichiers a changé ;
5. activer et démarrer le service, attendre que l'API réponde (`/minio/health/live`) ;
6. ouvrir les ports du service vers `minio_allowed_sources` uniquement (ufw, SSH autorisé
   avant l'activation) ;
7. créer les buckets manquants (`mc mb --ignore-existing`, jamais de suppression) ;
8. créer le compte applicatif avec son mot de passe Vault (`no_log: true`), déposer sa
   politique S3 (`templates/policy-app.json.j2`), la charger et l'attacher.

Les commandes `mc` utilisent le compte administrateur par variable d'environnement
(`MC_HOST_local`, `vars/main.yml`) : aucun identifiant n'apparaît dans une ligne de commande
lancée par le rôle, à l'exception de la création du compte applicatif (`mc admin user add`
attend le secret en argument), tâche protégée par `no_log: true`.

## Pare-feu

Le service écoute sur toutes les interfaces (les commandes `mc` passent par `127.0.0.1`) :
l'accès distant est filtré par ufw — SSH autorisé, ports `9000/tcp` et `9001/tcp` ouverts
seulement vers `minio_allowed_sources`, tout le reste refusé. Le rôle est prévu pour une
cible Ubuntu/Debian ; pour un filtrage confié à un pare-feu tiers, fixer
`minio_firewall_manage: false`.

## Test

`ansible-playbook tests/s3.yml --ask-vault-pass` : buckets attendus et restés privés, ports
ouverts uniquement vers les réseaux autorisés, dépôt/lecture/suppression d'un objet et refus
d'accès aux autres buckets avec le compte applicatif.
