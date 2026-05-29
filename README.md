# Flask Excel Dashboard

Cette version remplace le vieux dashboard statique par une vraie API Flask qui lit automatiquement tous les fichiers Excel présents dans `data/` et `reports/`, puis les fusionne en mémoire dans un DataFrame pandas unique.

## Fonctionnalités

- Lecture de tous les fichiers `.xlsx` et `.xls`
- Gestion de plusieurs feuilles par fichier
- Colonnes `source_file` et `source_sheet`
- Nettoyage automatique des noms de colonnes
- Fusion sans fake data
- Cache mémoire pour éviter de relire les fichiers à chaque requête
- Endpoint de refresh manuel
- Exports CSV et JSON
- Dashboard dynamique avec fetch()

## Structure

```text
app.py
data/
reports/
templates/
static/
exports/
requirements.txt
README.md
```

## Installation

```powershell
pip install -r requirements.txt
```

## Lancement

```powershell
python app.py
```

Puis ouvrir :

```text
http://127.0.0.1:5000/
```

## Endpoints API

- `GET /api/files`
- `GET /api/sheets`
- `GET /api/data`
- `GET /api/summary`
- `GET /api/by-source`
- `GET /api/top?column=...&limit=10`
- `GET /api/filter?column=...&value=...`
- `GET /api/search?q=...`
- `GET /api/numeric-stats?column=...`
- `GET /api/date-stats?date_column=...`
- `GET /api/export/csv`
- `GET /api/export/json`
- `GET /api/refresh`

## Notes de performance

- Les fichiers sont lus une seule fois au démarrage et mis en cache en mémoire.
- `/api/refresh` recharge tout le dataset si de nouveaux fichiers arrivent.
- Les endpoints de filtrage et de recherche travaillent sur le DataFrame déjà chargé.
