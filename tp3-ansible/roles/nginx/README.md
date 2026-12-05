# Rôle `nginx`

Installation de Nginx, publication du site statique du projet et déploiement d'un serveur
virtuel à partir d'un template Jinja2. Le site installé par défaut est désactivé : seul le
serveur virtuel du projet répond. Toute modification de la configuration est validée
(`nginx -t`) puis rechargée par un handler — uniquement lorsque quelque chose a changé.

## Variables

| Variable | Défaut | Rôle |
|---|---|---|
| `nginx_conf_template` | `nginx.conf.j2` | template du serveur virtuel |
| `nginx_conf_path` | `/etc/nginx/conf.d/fsaccloud.conf` | fichier déployé |
| `web_port` | `80` | port d'écoute |
| `document_root` | `/var/www/html` | racine du site |
| `server_name` | `localhost` | nom de serveur (`host_vars`) |

Valeurs du TP : `inventory/group_vars/webservers.yml` et `inventory/host_vars/web01.yml`.

## Utilisation

```yaml
- name: Serveurs web
  hosts: webservers
  become: true
  roles:
    - nginx
```

Test : `ansible-playbook tests/http.yml` (HTTP 200 sur le port `web_port` de chaque serveur).
