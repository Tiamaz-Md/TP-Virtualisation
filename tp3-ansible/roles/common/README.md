# Rôle `common`

Configuration commune à tous les serveurs du projet : outils de base, répertoire du projet,
utilisateurs et fichier d'information. C'est la version réutilisable de `playbooks/common.yml` :
aucune valeur n'est figée, tout passe par des variables.

## Variables

| Variable | Défaut | Rôle |
|---|---|---|
| `common_packages` | `[git, curl, vim]` | paquets installés (module `package`, apt ou dnf selon la cible) |
| `common_users` | `[{name: etudiant}]` | comptes créés sur chaque serveur |
| `project_directory` | — (`group_vars/all`) | répertoire du projet, `/opt/fsaccloud` |
| `project_name` | — (`group_vars/all`) | écrit dans `info.txt` |

## Tâches

1. installer les outils de base ; 2. créer le répertoire du projet ; 3. créer les
utilisateurs ; 4. écrire `info.txt` avec le nom du projet.

## Utilisation

```yaml
- name: Configuration commune
  hosts: all
  become: true
  roles:
    - common
```
