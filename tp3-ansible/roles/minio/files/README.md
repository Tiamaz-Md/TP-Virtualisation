# `files/` — binaires de MinIO

`minio` et `mc` sont placés ici, **jamais versionnés** (voir `.gitignore`).

| Fichier | Version (tag source) | Origine |
|---|---|---|
| `minio` | `RELEASE.2025-10-15T17-29-55Z` | sources officielles `github.com/minio/minio`, commit `9e49d5e` |
| `mc` | `RELEASE.2025-08-13T08-35-41Z` | sources officielles `github.com/minio/mc`, commit `7394ce0` |

Construction : `./scripts/03-build-minio.sh`. Les sommes SHA-256 sont déclarées dans
`inventory/group_vars/objectstorage/main.yml` et vérifiées par le rôle avant installation
et après transfert. Pour utiliser des binaires fournis par l'enseignant : les copier ici,
puis mettre à jour `version` et `sha256` dans l'inventaire.
