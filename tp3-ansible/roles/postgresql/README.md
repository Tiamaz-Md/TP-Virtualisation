# Rôle `postgresql`

Installation de PostgreSQL, création de la base du projet et d'un compte applicatif aux
droits minimaux. Le même rôle sert Ubuntu (apt, paquet `postgresql`) et Rocky Linux
(dnf, paquet `postgresql-server` + initialisation du cluster) grâce à des variables chargées
selon la famille de distribution (`vars/Debian.yml`, `vars/RedHat.yml`).

## Variables

| Variable | Défaut | Rôle |
|---|---|---|
| `postgresql_service` | `postgresql` | service à activer |
| `postgresql_db` | `fsaccloud` | base du projet |
| `postgresql_app_user` | `fsacapp` | compte applicatif |
| `vault_db_password` | — (**Vault**) | mot de passe du compte applicatif |
| `postgresql_packages` | selon distribution | paquets à installer |

## Déroulement

1. charger les variables de la distribution, installer les paquets ;
2. sous Rocky uniquement, initialiser le cluster (`postgresql-setup --initdb`, tâche protégée
   par `creates:`) ;
3. activer et démarrer le service ;
4. créer la base puis le compte applicatif (mot de passe SCRAM, `no_log: true`) ;
5. attribuer les droits nécessaires uniquement (tableau ci-dessous) ;
6. autoriser le compte applicatif à se connecter par le socket TCP local (`pg_hba.conf`),
   puis recharger la configuration par un handler.

## Droits du compte applicatif

| Objet | Droit de `fsacapp` | `PUBLIC` |
|---|---|---|
| base `fsaccloud` | `CONNECT`, `TEMPORARY` | retirés |
| schéma `public` de `fsaccloud` | `USAGE`, `CREATE` | retirés |
| base de maintenance `postgres` | aucun | `CONNECT`, `TEMPORARY` retirés |

`fsacapp` n'est ni superutilisateur, ni autorisé à créer des bases ou des rôles. PostgreSQL
reste local : `listen_addresses` n'est pas modifié et aucun port n'est ouvert.

## Connexions

Le rôle ajoute à `pg_hba.conf` (repéré par `SHOW hba_file`) une seule règle :
`host fsaccloud fsacapp 127.0.0.1/32 scram-sha-256`. Le compte applicatif ne peut donc pas
se connecter à une autre base (`FATAL: no pg_hba.conf entry`), ni depuis une autre machine.
Le mot de passe est stocké sous forme SCRAM-SHA-256 : la collection n'expose plus d'option
`password_encryption` (community.postgresql 5.x), le réglage est posé pour la seule session
du module par `PGOPTIONS`, sans modifier le serveur.

## Sécurité

- le mot de passe est chiffré par Ansible Vault (`inventory/group_vars/dbservers/vault.yml`) ;
- `no_log: true` empêche son affichage dans les journaux Ansible ;
- les modules PostgreSQL s'exécutent sous l'identité système `postgres` (authentification
  `peer` sur le socket local) : aucun mot de passe d'administration n'est nécessaire.

## Test

`ansible-playbook tests/postgresql.yml --ask-vault-pass`
