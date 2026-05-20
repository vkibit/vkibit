# Validation technique

## Fichiers créés
- Structure complète du site statique (`index.html`, `pages/`, `assets/`)
- Scripts R nettoyés dans `scripts/`
- Rapport `rmarkdown/corriges_TP_support_complet.Rmd`
- Fichier HTML d'accès aux corrigés
- Documentation (`README.md`, `data/README.md`, `outputs/README.md`)

## Contrôles réalisés
- Vérification d'existence des fichiers.
- Vérification de la structure des liens relatifs entre pages.
- Vérification de base du chargement CSS/JS.
- Vérification de cohérence syntaxique du Rmd.

## Points non vérifiables dans l'environnement
- Rendu R Markdown automatique impossible : `Rscript` absent.
- Exécution des scripts R non testée localement pour la même raison.
- Audit détaillé des sources d'origine impossible (fichiers sources absents du dépôt).

## Commandes de finalisation
```bash
Rscript -e "rmarkdown::render('rmarkdown/corriges_TP_support_complet.Rmd')"
Rscript scripts/InitR_complet_nettoye.R
Rscript scripts/corriges_TP_support_complet_nettoye.R
python -m http.server 8000
```
