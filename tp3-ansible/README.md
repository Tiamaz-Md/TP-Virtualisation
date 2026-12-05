# TP3 — Ansible : automatisation et industrialisation des configurations

**Module** : Virtualisation et Cloud Computing — Master BD2C (FSAC), 2026/2027
**Objectif** : transformer des installations manuelles en services reproductibles (Nginx,
PostgreSQL, MinIO) sur les VM du TP2, et préparer le catalogue **FSACCloud**.

Tout ce qui est publié ici est du code et de la configuration : inventaires, playbooks,
rôles, templates, tests. Les sorties complètes (« preuves ») et le compte rendu sont conservés
localement, hors dépôt.

## Environnement

| Machine | Rôle | Système | Adresse | VM du TP2 |
|---|---|---|---|---|
| contrôleur | exécute Ansible (compte non root, `sudo`) | Ubuntu 26.10, Python 3.14, ansible-core 2.22.1 | `192.168.122.1` sur le réseau libvirt | hôte KVM |
| `web01` | serveur web (Nginx) | Ubuntu 24.04, Python 3.12 | `192.168.122.101` | `vm-web` |
| `db01` | base de données (PostgreSQL) | Rocky Linux 9, Python 3.9 | `192.168.122.102` | `vm-db-rocky` |
| `s01` | stockage objet (MinIO) | Ubuntu 24.04, Python 3.12 | `192.168.122.103` | `vm-admin` |

- Collection : `community.postgresql` 5.1.4 (`requirements.yml`, version figée).
- Connexion : compte `etudiant` créé par Cloud-Init, authentification par clé SSH, élévation
  `sudo` sans mot de passe (`ansible.cfg`). Le préfixe `192.168.122.` du sujet est conservé
  (réseau NAT libvirt) ; pour d'autres adresses, seules les lignes `ansible_host` changent.
- Clés d'hôte : `ansible.cfg` garde `host_key_checking = True`. Les clés des VM sont contrôlées
  puis inscrites dans `known_hosts` du contrôleur par `scripts/04-trust-ssh-keys.sh`.
- Binaires MinIO : `minio` `RELEASE.2025-10-15T17-29-55Z` et `mc` `RELEASE.2025-08-13T08-35-41Z`,
  construits depuis les sources officielles (voir [Préparation](#préparation)).
- Les adresses sont fixes : réservation DHCP par `scripts/02-reserve-ip.sh`.

## Arborescence

```
tp3-ansible/                      toutes les commandes sont lancées depuis ce dossier
├── ansible.cfg                   inventaire, rôles, connexion SSH, sortie
├── site.yml                      point d'entrée : les quatre rôles
├── requirements.yml              collections Galaxy
├── inventory/
│   ├── hosts.ini  hosts.yml      le même inventaire aux deux formats
│   ├── group_vars/
│   │   ├── all/main.yml          projet, outils de base
│   │   ├── webservers.yml        port, racine du site
│   │   ├── dbservers/            main.yml (base, compte) + vault.yml (secret chiffré)
│   │   └── objectstorage/        main.yml (ports, buckets, binaires) + vault.yml (secrets)
│   └── host_vars/web01.yml       variable propre à web01
├── playbooks/                    common, facts, multiplatform, loops, web, database
├── templates/                    index.html.j2, nginx.conf.j2 (exercices 7 à 9)
├── roles/
│   ├── common/                   outils, répertoire, utilisateurs
│   ├── nginx/                    service, site, serveur virtuel, handlers
│   ├── postgresql/               cluster, base, compte applicatif à droits minimaux
│   └── minio/                    service systemd, buckets, compte applicatif, pare-feu
├── tests/                        http.yml, postgresql.yml, s3.yml
└── scripts/                      01 à 04 : Ansible, adresses fixes, binaires, clés SSH des VM
```

Chaque rôle contient `tasks/`, `handlers/`, `defaults/`, `meta/`, `templates/` (et `vars/`,
`files/` si besoin) ainsi qu'un `README.md` qui décrit ses variables.

## Préparation

```bash
./scripts/01-install-ansible.sh          # ansible-core 2.22.1 dans un venv + collections
sudo ./scripts/02-reserve-ip.sh <vm> <ip>   # bail DHCP statique (redémarrer la VM ensuite)
./scripts/03-build-minio.sh              # binaires minio et mc -> roles/minio/files/ (jamais versionnés)
./scripts/04-trust-ssh-keys.sh           # clés SSH des VM vérifiées, puis inscrites dans known_hosts
```

- **Ansible** : le sujet indique `sudo apt install -y ansible` ; la distribution du contrôleur
  ne propose par `apt` qu'une version bêta (`ansible-core 2.22.0~beta2`). La version stable est
  donc installée depuis PyPI dans un environnement virtuel (`~/.venvs/ansible`), les commandes
  restant accessibles par des liens dans `~/.local/bin`.
- **Adresses fixes** : l'inventaire désigne les VM par leur adresse ; un bail dynamique peut
  changer à chaque démarrage. Le script associe l'adresse voulue à l'adresse MAC de la VM
  (`virsh net-update … --live --config`) sans rien modifier dans l'invité.
- **Clés SSH des VM** : avec `host_key_checking = True`, Ansible n'accepte que les machines
  dont la clé est déjà inscrite dans `known_hosts`. Le script compare, pour chaque VM, les
  clés présentées par son serveur SSH (`ssh-keyscan`) à celles lues dans la VM
  (`/etc/ssh/ssh_host_*_key.pub`) ; en cas d'accord seulement, il affiche les empreintes et
  remplace les anciennes entrées de l'adresse. Il est à relancer après chaque création ou
  recréation de VM, qui change ses clés.
- **Binaires MinIO** : le sujet prévoit des binaires fournis par l'enseignant. `dl.min.io` ne
  les distribue plus (HTTP 410). Le script construit donc les deux derniers tags de release
  publiés depuis les dépôts officiels, avec la chaîne Go déclarée par chaque projet. Les sommes
  SHA-256 sont notées dans l'inventaire et vérifiées par le rôle avant installation puis après
  transfert. Pour des binaires fournis : les placer dans `roles/minio/files/` et mettre à jour
  `version` et `sha256`.
- **Secrets** : `ansible-vault create inventory/group_vars/dbservers/vault.yml` (puis
  `objectstorage/vault.yml`). Les fichiers chiffrés sont publiés ; le mot de passe Vault, lui,
  reste hors du dépôt. Les commandes utilisent `--ask-vault-pass` (saisie interactive) ou
  `--vault-password-file <fichier>`.

## Exercices

Les commandes sont celles du sujet ; les résultats indiqués sont ceux observés.

### 1 — Architecture et connexion

`ansible --version`, `sudo apt install -y ansible` (voir Préparation), `virsh list --all`,
`virsh net-dhcp-leases default`, clés SSH des trois VM contrôlées
(`scripts/04-trust-ssh-keys.sh`), première connexion `ssh etudiant@…`, puis sur chaque VM :
`cloud-init status --wait`, `python3 --version`, `sudo -n true`.

Résultat : `pong` sur les trois VM (`ansible all -m ping`), cloud-init `done` partout.
Empreintes des trois VM (ed25519) :

| Machine | Empreinte |
|---|---|
| `web01` | `SHA256:oQpfQRIB+sS2Fd+nvh+Y3wZsROKarCTa6Qu4ellUTAo` |
| `db01` | `SHA256:zs4Aifm2C2kVjGwFwUjhfO42c0KJBumwrzocUIH5th0` |
| `s01` | `SHA256:dQls98vPmxUaZbHx2ptBNpXpa6JKUdPCsw9s6usPU4A` |

Avec une clé qui ne correspond pas, la connexion est refusée
(`REMOTE HOST IDENTIFICATION HAS CHANGED`).

> **Pourquoi aucun agent Ansible ? Pourquoi Python et SSH ?**
> Ansible est *agentless* : il utilise SSH, déjà présent sur tout serveur Linux, comme canal de
> transport authentifié et chiffré, et y transfère de petits programmes Python (les modules)
> qui sont exécutés puis supprimés. Rien n'installe ni n'écoute en permanence sur les cibles :
> pas d'agent à mettre à jour ou à sécuriser, seul le contrôleur se maintient. Python 3 est le
> seul prérequis côté cible, SSH le seul canal ouvert.

### 2 — Inventaires

`inventory/hosts.ini`, `inventory/hosts.yml`, `ansible.cfg`. Commandes : `ansible-inventory
--list`, `ansible-inventory --graph`, `ansible all --list-hosts`, `ansible all -m ping`.

Résultat : `web01`, `db01`, `s01` répondent. Groupe logique ajouté : `appstack` (web + base de
données), qui cible 2 hôtes. Comparaison des deux formats : mêmes hôtes et mêmes variables ;
seule différence, avec INI un sous-groupe déclaré par `[groupe:children]` n'est pas aussi enfant
direct de `all`.

> **Le ping Ansible utilise-t-il ICMP ? Quelle différence entre groupe et hôte ?**
> Non : le module `ping` est un script Python qui renvoie `pong`. Il valide la connexion SSH,
> l'exécution de Python sur la cible et les droits du compte ; il ne dit rien d'un éventuel
> filtrage ICMP. Un hôte est une machine nommée de l'inventaire (ses variables dans
> `host_vars/`) ; un groupe est un ensemble d'hôtes qui partagent des variables (`group_vars/`)
> et les plays qui le ciblent (`hosts: webservers`). Un hôte peut appartenir à plusieurs groupes.

### 3 — Commandes ad hoc

`ansible all -m command -a hostname`, `uptime`, `df -h`, `ansible all -m setup -a
"filter=ansible_distribution*"`, `ansible all -m package -a "name=git state=present" -b`,
`ansible all -m file -a "path=/opt/fsaccloud state=directory mode=0755" -b`.

Résultat : mémoire et distribution de chaque VM relevées (Ubuntu 24.04 / Rocky 9) ; `curl`
installé, `/opt/fsaccloud` créé et compte `etudiant` présent sur les trois VM ; deuxième passage
des mêmes commandes en `ok` (rien à faire). Sans `-b`, `cat /etc/shadow` échoue
(`Permission denied`) ; avec `-b` la tâche passe. `command` n'utilise pas de shell : `||` est
transmis tel quel à la commande ; `shell` l'interprète.

> **Différence entre command, package et file ?**
> `command` exécute une commande brute, sans décrire d'état : rien ne garantit qu'une seconde
> exécution soit sans effet, et l'état `changed` n'est pas fiable. `package` et `file`
> décrivent un état attendu (paquet installé, répertoire existant avec ses droits) et ne font
> que ce qui manque. Les modules sont donc idempotents ; `command` reste un recours, encadré par
> `creates:` ou `removes:`.

### 4 — Premier playbook

`playbooks/common.yml` : `ansible-playbook playbooks/common.yml --syntax-check`, `--check
--diff`, puis exécution. Travail en autonomie : groupe `bd2c`, `etudiant` ajouté sans retirer
ses autres groupes (`append: true`), `/opt/fsaccloud/info.txt`.

Résultat : `failed=0` ; deuxième exécution `changed=0`. `id -nG etudiant` montre le groupe `bd2c`
ajouté à côté des groupes existants (`sudo` sous Ubuntu, `wheel` sous Rocky). En mode `--check`,
la tâche qui ajoute l'utilisateur au groupe échoue (« Group bd2c does not exist ») : le groupe
n'est pas réellement créé par la simulation, le mode check est partiel.

> **Différence entre play et task ? Que signifie become ?**
> Un play associe des machines (`hosts:`) à une liste de tâches, avec des options communes
> (`become`, variables, handlers) ; une tâche est un appel de module ; un playbook est une liste
> de plays. `become: true` élève les privilèges (`sudo` par défaut) pour les tâches du play :
> nécessaire pour installer un paquet, écrire dans `/etc` ou piloter un service.

### 5 — Variables et faits

`inventory/group_vars/all/main.yml`, `playbooks/facts.yml`, `inventory/host_vars/web01.yml`.
Commandes : `ansible all -m setup -a "filter=ansible_distribution*"`,
`ansible-playbook playbooks/facts.yml`.

Résultat : `FSACCloud : web01 : Ubuntu 24.04`, `FSACCloud : db01 : Rocky 9.9`,
`FSACCloud : s01 : Ubuntu 24.04` ; `server_name` ne vaut que pour `web01` (tâche *skipped* sur
les deux autres). `common.yml` tire désormais ses valeurs de l'inventaire : `failed=0`,
`changed=0`.

> **Différence entre variable et fait ? Pourquoi externaliser ?**
> Une variable est une valeur *fournie* (inventaire, play, rôle, ligne de commande) ; un fait
> est une valeur *constatée* sur la machine par le module `setup` (distribution, mémoire,
> adresses). Externaliser dans `group_vars/` et `host_vars/` sépare le code des données : un
> même playbook sert plusieurs environnements et chaque groupe ou machine a ses propres valeurs,
> sans rien d'écrit en dur.

### 6 — Conditions et boucles

`playbooks/multiplatform.yml`, `playbooks/loops.yml`. Travail en autonomie : liste de paquets
(`tree`, `jq`), groupes et utilisateurs en boucle.

Résultat : le cache des paquets n'est mis à jour que par le gestionnaire de la distribution
(`apt` sous Debian, `dnf` sous RedHat), l'autre tâche est *skipped* ; deuxième exécution de
`loops.yml` à `changed=0`. Les comptes et le groupe de test sont retirés après l'exercice.

> **Pourquoi utiliser when ? Que représente item ?**
> `when` conditionne une tâche : une tâche inapplicable est *skipped* au lieu d'échouer ou
> d'agir inutilement. C'est ce qui rend un playbook multi-plateforme. `item` est l'élément
> courant de la boucle `loop` (un paquet, un groupe, un utilisateur…).

### 7 — Déployer Nginx

`playbooks/web.yml` (première version : paquet, service, page statique par `copy`).
Commande : `ansible-playbook playbooks/web.yml`, puis `curl http://192.168.122.101`.

Résultat : la page attendue est servie ; après modification de la page dans le playbook, elle
est mise à jour ; `systemctl is-active nginx` → `active`, `is-enabled` → `enabled`.

> **Différence entre started et enabled ?**
> `started` agit sur l'instant présent (le service tour), `enabled` sur le démarrage automatique
> à l'amorçage. Un service peut être activé sans tourner, ou tourner sans être activé. Un
> service de production a besoin des deux.

### 8 — Templates Jinja2

`templates/index.html.j2`, `templates/nginx.conf.j2`, `inventory/group_vars/webservers.yml`.
Travail en autonomie : racine du site, page générée, serveur virtuel
`/etc/nginx/conf.d/fsaccloud.conf` (`backup: true` : un fichier déjà présent et différent est
conservé sous `fsaccloud.conf.<horodatage>` avant remplacement) ; le rechargement est demandé
par la tâche et exécuté par les handlers après `nginx -t` (exercice 9).

Résultat : `curl -H "Host: fsaccloud.local" http://192.168.122.101:8080` renvoie la page du
projet avec les valeurs de `web01` (« Serveur : web01 », « Distribution : Ubuntu 24.04 »,
adresse IP) ; la configuration générée contient `listen 8080; server_name fsaccloud.local;`.
Deuxième exécution : `changed=0`, aucun rechargement. Une configuration modifiée à la main
sur le serveur est remplacée, et sa copie conservée
(`fsaccloud.conf.5292.2026-12-05@16:26:23~`).

> **Pourquoi template plutôt que copy ?**
> `copy` transfère un fichier tel quel ; `template` évalue les expressions `{{ }}` avec les
> variables et les faits de l'hôte. Un seul modèle produit un fichier propre à chaque machine
> (port, nom, adresse). `copy` et son `content:` ne font aucune substitution.

### 9 — Handlers et idempotence

`playbooks/web.yml` avec `notify: Recharger Nginx`, handlers `Valider Nginx` (`nginx -t`) et
`Recharger le service Nginx` (`reloaded`), tous deux à l'écoute du même nom.

Résultat : sans modification, aucun handler ne s'exécute ; après `web_port` 8080 → 8081, les
deux handlers s'exécutent et la page est servie sur le nouveau port ; avec `web_port` 99999,
`nginx -t` échoue, le play s'arrête et Nginx continue de servir la configuration précédente ;
après restauration, rechargement et `HTTP 200` sur le port 8080.

> **Pourquoi ne pas redémarrer systématiquement ?**
> Un redémarrage à chaque exécution coupe les connexions en cours, marque le play `changed`
> même quand rien n'a bougé et noie les journaux : l'idempotence disparaît. Un *reload* suffit à
> relire la configuration, et un handler ne s'exécute que si une tâche a réellement changé
> quelque chose.

### 10 — Rôles réutilisables

`ansible-galaxy role init roles/common` (puis `nginx`, `postgresql`, `minio`, un rôle par
commande), `roles/common`, `roles/nginx`, `site.yml`. Commandes :
`ansible-playbook site.yml --syntax-check`, puis exécution limitée aux serveurs web.

Résultat : `site.yml --limit web01` → `web01 : ok=14 changed=6`, handlers de Nginx exécutés,
`HTTP 200` ; deuxième exécution `ok=12 changed=0`. Le site installé par défaut est désactivé :
seul le serveur virtuel du projet répond.

> **Pourquoi defaults plutôt que vars pour les paramètres personnalisables ?**
> `defaults/main.yml` a la priorité la plus basse : toute variable d'inventaire, de play ou
> d'hôte la remplace. `vars/main.yml` a une priorité très haute, que presque rien ne dépasse.
> Les paramètres que l'utilisateur doit pouvoir régler vont donc dans `defaults`, `vars` étant
> réservé aux valeurs internes du rôle.

### 11 — PostgreSQL et Vault

`playbooks/database.yml`, `requirements.yml`, `ansible-galaxy collection install -r
requirements.yml`, `mkdir -p inventory/group_vars/dbservers`, `ansible-vault create
inventory/group_vars/dbservers/vault.yml`. Travail en autonomie : `roles/postgresql`, droits
limités au nécessaire, PostgreSQL local, `pg_hba.conf`, pare-feu et réseau isolés.

Résultat : `database.yml` → `db01 : ok=6 changed=5` ; rôle via `site.yml --limit db01` →
`ok=20 changed=6` puis, en deuxième exécution, `changed=0`. La base `fsaccloud` appartient à
`postgres`, `fsacapp` dispose de `CONNECT,TEMPORARY` sur la base et de `USAGE,CREATE` sur le
schéma `public`, ni superutilisateur ni créateur de bases ou de rôles ; mot de passe stocké
sous forme `SCRAM-SHA-256` ; règle `pg_hba.conf` ajoutée : `host fsaccloud fsacapp
127.0.0.1/32 scram-sha-256`. `tests/postgresql.yml` : écriture et lecture d'une ligne avec le
compte applicatif, création de rôle refusée, connexion à la base `postgres` refusée.

> **Pourquoi ne pas utiliser postgres pour une application ? Pourquoi Vault et no_log ?**
> `postgres` est le superutilisateur du cluster : il peut tout lire et tout détruire, et la
> moindre faille de l'application devient un compromis total. Le compte applicatif n'a que les
> droits dont l'application a besoin. Vault chiffre le secret *au repos* : le fichier du dépôt
> est illisible sans le mot de passe. `no_log: true` le masque *à l'usage* : ni sa valeur ni le
> résultat de la tâche n'apparaissent dans la sortie d'Ansible.

### 12 — MinIO : stockage objet S3

`roles/minio` (`defaults`, `vars`, `tasks`, `handlers`, `templates`, `files`), variables dans
`inventory/group_vars/objectstorage/`, secrets dans `vault.yml` chiffré. Commandes :
`ansible-playbook site.yml --syntax-check --limit objectstorage`, puis exécution.

Résultat : première exécution `s01 : ok=38 changed=16` (sommes SHA-256 des binaires vérifiées,
service systemd `minio` actif et activé, `HTTP 200` sur `/minio/health/live`, buckets `raw`,
`processed`, `warehouse` créés) ; deuxième exécution `changed=0`. Un objet déposé avant la
réexécution est toujours présent après. `tests/s3.yml` : les trois buckets sont présents et
privés, les ports 9000 et 9001 ne sont ouverts que vers le réseau du laboratoire, le compte
applicatif dépose, relit et supprime un objet dans `raw` et se voit refuser `processed`.

Livrables : rôle, variables, templates, handlers, preuves des tests S3 et résultats des deux
exécutions. Contrôle supplémentaire : provenance et SHA-256 des binaires vérifiés avant
installation. Pas de disque de données dédié disponible : les données restent sur le disque
système, dans `/srv/minio/data`. HTTP uniquement, réseau du laboratoire.

> **Quelle différence entre stockage objet et stockage bloc ?**
> Le stockage bloc présente à une machine un disque brut, qu'elle formate et monte : c'est un
> système de fichiers, rapide et cohérent, mais lié à une seule machine à la fois. Le stockage
> objet expose une API HTTP (S3) : des objets, identifiés par leur nom, rangés dans des buckets.
> N'importe quel nombre de machines y accède en même temps, sans système de fichiers partagé.
> Le bloc convient à un disque de démarrage ou à une base de données ; l'objet aux données
> servies à plusieurs applications ou produites en grand volume.
>
> **Quel est le rôle des buckets, des politiques S3 et du client mc ?**
> Un bucket est l'unité de rangement et de gestion des droits : il contient les objets et porte
> sa politique d'accès. Une politique S3 est un document JSON qui accorde des actions
> (`s3:GetObject`, `s3:PutObject`…) sur des ressources à des comptes : c'est l'outil du moindre
> privilège. `mc` est le client en ligne de commande : il parle l'API S3 et l'API
> d'administration de MinIO pour créer des buckets, déposer, lire et supprimer des objets, gérer
> les comptes et les politiques.
>
> **Pourquoi séparer les identifiants administrateur et applicatif ?**
> Le compte administrateur peut tout faire, y compris supprimer des buckets et créer des
> comptes. Il ne doit servir qu'à l'exploitation. Une application utilise un compte limité à son
> bucket : si son secret fuite ou si elle est compromise, le périmètre du dommage reste borné.
>
> **Comment garantir la persistance et l'idempotence ?**
> Les données vivent dans un répertoire dédié, que le rôle ne touche jamais. Toute tâche décrit
> un état et ne signale `changed` que si quelque chose change : les buckets et les comptes ne
> sont créés que s'ils manquent, rien n'est jamais supprimé, et le service ne redémarre que si
> un binaire ou un fichier de configuration a changé.
>
> **Pourquoi un serveur unique ne constitue-t-il pas une architecture hautement disponible ?**
> C'est un point unique de défaillance : la machine, son disque ou son réseau tombe, le service
> disparaît ; ses capacités sont aussi bornées à une seule machine. Une architecture disponible
> répartit les données sur plusieurs noeuds avec réplication et place plusieurs instances derrière
> un équilibreur de charge. Le déploiement mono-noeud convient à un laboratoire, pas à une
> production.

### 13 — Mini-projet FSACCloud

`site.yml`, `ansible-playbook site.yml --syntax-check --ask-vault-pass`, puis le playbook deux
fois. Travail en autonomie : repartir de VM initialisées par Cloud-Init, déployer les quatre
rôles, documenter dépendances et paramètres, ajouter des tests HTTP, PostgreSQL et S3.

Résultat (VM neuves déployées par le pipeline du TP2, cloud-init `done`, adresses réservées
et clés SSH contrôlées à nouveau) :

| Exécution / test | Résultat |
|---|---|
| `site.yml` (1re) | `web01 : ok=14 changed=7` · `db01 : ok=20 changed=14` · `s01 : ok=38 changed=18` · `failed=0`, `unreachable=0` |
| `site.yml` (2e) | `changed=0` sur les trois VM, aucun handler |
| `tests/http.yml` | page du projet servie en `HTTP 200` sur le port 8080 de `web01` |
| `tests/postgresql.yml` | écriture et lecture avec `fsacapp`, rôle interdit, base `postgres` inaccessible |
| `tests/s3.yml` | buckets présents et privés, ports filtrés, dépôt/lecture/suppression et refus hors de `raw` |

Restrictions d'accès : PostgreSQL n'écoute que sur `127.0.0.1` ; les ports 9000 et 9001 de
MinIO ne répondent qu'au réseau du laboratoire ; le port 80 ne sert plus rien.

> **Comment intégrer site.yml à GitLab CI/CD puis à Terraform ?**
> En CI/CD, le dépôt devient la source de vérité : un *job* du pipeline lance
> `ansible-playbook site.yml --syntax-check`, puis `--check --diff` (simulation) sur une
> branche, et l'exécution réelle après fusion sur la branche principale. Le mot de passe Vault
> arrive par une variable protégée du CI et la clé SSH du contrôleur par un secret : rien dans
> le dépôt ni dans `.gitlab-ci.yml`. Les handlers ne rechargeant les services que lorsqu'une
> tâche a changé, chaque livraison se fait sans coupure. Avec Terraform ou OpenTofu, chacun
> garde son rôle : l'IaC crée et détruit les ressources (VM, disques, réseaux), Ansible
> configure ce qui se trouve dedans. L'enchaînement se fait par un `provisioner "local-exec"`
> après la création, ou — plus sûr — par un job distinct qui lit les sorties de Terraform
> (`outputs.tf` : adresses IP) et les remet à l'inventaire d'Ansible. Ansible ne crée pas de
> VM, Terraform n'installe pas de paquet : les deux états restent cohérents.

## Écarts par rapport au sujet, et pourquoi

| Sujet | Réalisation | Motif |
|---|---|---|
| `sudo apt install -y ansible` | ansible-core 2.22.1 par `pip`, dans un venv | `apt` ne propose qu'une version bêta |
| dossier `tp03-ansible/` | `tp3-ansible/` | arborescence imposée pour le dépôt |
| `ansible_user=clouduser` | `etudiant` | compte créé par Cloud-Init au TP2 |
| `--ask-vault-pass` | idem, ou `--vault-password-file` | même mot de passe, saisie non interactive |
| `s01` | VM `vm-admin` (hostname `admin01`) | VM du TP2 réutilisée ; `s01` est le nom Ansible |
| binaires fournis par l'enseignant | construits depuis les sources officielles | `dl.min.io` ne les distribue plus |
| disque de données dédié | répertoire sur le disque système | aucun disque supplémentaire disponible |
| groupe `dbservers.yml` + `vault.yml` | dossier `dbservers/main.yml` + `vault.yml` | un seul emplacement par groupe (voir Pièges) |
| `no_log: true` en paramètre du module | mot-clé de tâche | paramètre refusé par ansible-core |
| `password_encryption` | `PGOPTIONS` limité à la session | option retirée de `community.postgresql` |
| `database:` / `login_database` | `login_db` | seuls noms acceptés par la collection |
| `/etc/minio.env` en `0600` root | `root:minio` en `0640` | le service lit le fichier sous l'identité `minio` |
| port 80 (site par défaut de Nginx) | site par défaut désactivé | seul le serveur virtuel du projet répond |

## Pièges constatés (ansible-core 2.22, community.postgresql 5.1)

- **`group_vars/<groupe>.yml` et `group_vars/<groupe>/` ne se cumulent pas** : dès que le
  dossier existe, le fichier voisin est ignoré (variable « undefined » sans explication).
- **`no_log` est un mot-clé de tâche**, au même niveau que `name` ; passé au module, il est
  refusé (« Unsupported parameters »).
- **Dès qu'un fichier Vault est dans l'inventaire**, toute commande `ansible`, même ad hoc,
  réclame le mot de passe Vault.
- **`command` n'utilise pas de shell** : `||`, `;` et `>` sont transmis tels quels ; `stdin` est
  un paramètre de `shell`, pas de `command`.
- **`copy: checksum:` est un SHA-1** : le contrôle SHA-256 d'un fichier copié passe par `stat`
  sur la cible.
- **En boucle sur `register.results`**, l'élément d'origine est `item.item.*`.
- **`ansible-galaxy role init`** accepte un seul rôle par commande ; `--force` réinitialise le
  dossier et vide `files/`.
- **Le mode `--check` est partiel** : une tâche dépendant d'un objet créé par une tâche simulée
  échoue ; ce n'est pas une garantie de succès.
- **Inventaire INI / YAML** : seuls les enfants directs de `all` diffèrent (voir exercice 2).
- **VM recréée, nouvelles clés SSH** : avec `host_key_checking = True`, Ansible refuse alors la
  connexion (`REMOTE HOST IDENTIFICATION HAS CHANGED`). Relancer `scripts/04-trust-ssh-keys.sh`.
- **Réservation DHCP libvirt** : `virsh net-update` sans `--config` ne survit pas à un
  redémarrage du réseau, et une réservation ne reprend pas une adresse déjà louée à une autre
  MAC. Redémarrer le réseau, VM éteintes, avant de réserver les adresses de VM recréées.
- **Image cloud Rocky sous `virt-install --graphics none`** : sans périphérique d'affichage,
  l'invité ne démarre pas ; `--video virtio` est nécessaire.

## Diagnostic rapide

| Symptôme | Cause probable | À vérifier |
|---|---|---|
| `UNREACHABLE!` | VM éteinte, adresse changée, ou clé SSH inconnue du contrôleur | `virsh list --all`, `virsh net-dhcp-leases default`, puis `scripts/02-reserve-ip.sh` et `scripts/04-trust-ssh-keys.sh` |
| `REMOTE HOST IDENTIFICATION HAS CHANGED` | VM recréée : nouvelles clés d'hôte | `scripts/04-trust-ssh-keys.sh` |
| `Permission denied` | compte incorrect, ou élévation impossible | `ansible all -m command -a id`, `sudo -n true` sur la VM ; `-b` pour les tâches privilégiées |
| `Cannot resolve '…' to an action or module` | collection absente | `ansible-galaxy collection list`, puis `ansible-galaxy collection install -r requirements.yml` |
| `... is undefined` | nom erroné, variable dans le mauvais dossier (`group_vars/<groupe>.yml` ignoré si `group_vars/<groupe>/` existe), ou variable de `defaults/` utilisée hors de son rôle | `ansible-inventory --list`, `ansible <hôte> -m debug -a var=<nom>` |
| `Attempting to decrypt but no vault secrets found` | coffre chiffré lu sans mot de passe | `--ask-vault-pass` ou `--vault-password-file <fichier>` |
| Service en échec après une tâche | configuration refusée par le service | `systemctl status <service>` et `journalctl -u <service> -e` sur la cible (`nginx -t` pour Nginx) |

## Sécurité

- Secrets uniquement dans Ansible Vault (`vault.yml`), `no_log: true` sur les tâches qui les
  manipulent ; mots de passe aléatoires, générés hors dépôt.
- Identifiants `mc` transmis par variable d'environnement ; aucune valeur dans les playbooks.
- Connexion : authentification par clé SSH uniquement, contrôle des clés d'hôte actif
  (`host_key_checking = True`) ; SELinux, AppArmor et pare-feu des cibles ne sont pas désactivés.
- Moindre privilège : compte applicatif PostgreSQL limité à sa base et à ses objets ; compte
  MinIO limité au bucket `raw` par une politique S3 ; `minio` est un compte système sans shell.
- Réseau : PostgreSQL local uniquement ; MinIO filtré par `ufw`, ports ouverts vers le seul
  réseau du laboratoire.
- Binaires vérifiés par SHA-256 sur le contrôleur et sur la cible ; absence ou différence = refus.
- Binaires, mot de passe Vault, preuves et compte rendu ne sont jamais versionnés (`.gitignore`).

## Tests

```bash
ansible-playbook tests/http.yml --ask-vault-pass          # depuis le contrôleur (fonctionne aussi sans secret)
ansible-playbook tests/postgresql.yml --ask-vault-pass    # sur db01, avec le compte applicatif
ansible-playbook tests/s3.yml --ask-vault-pass            # sur s01, comptes admin et applicatif
```

## Reproduire

1. Vérifier les prérequis du contrôleur et des VM (exercice 1), puis `scripts/01`, `02`, `03`.
2. Renseigner les adresses dans `inventory/hosts.yml` et `hosts.ini`, puis lancer
   `scripts/04-trust-ssh-keys.sh` et contrôler les empreintes affichées.
3. Créer ses propres fichiers `vault.yml` (trois variables `vault_db_password`,
   `vault_minio_root_password`, `vault_minio_app_password`).
4. `ansible-playbook site.yml --ask-vault-pass`, une deuxième fois, puis les trois tests.
