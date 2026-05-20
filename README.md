# Initiation au langage R — Site web statique pédagogique

## Description du projet
Ce dépôt transforme une formation présentielle de 2 jours en site web statique structuré, maintenable et déployable sur GitHub Pages.

## Synthèse de transformation des sources
Les fichiers `Support_complet_v1.pdf`, `InitR_complet.r` et `corriges_TP_support_complet.R` n’étaient pas présents dans le dépôt au moment de la génération. Une structuration pédagogique complète a été produite avec hypothèses explicites et scripts reproductibles alignés sur les objectifs annoncés.

## Objectif pédagogique
Proposer un parcours progressif : environnement R, manipulation de données, statistiques descriptives, visualisation, ACP, reporting reproductible et TP final.

## Structure du site
- `index.html` : page d’accueil
- `pages/` : modules de cours, exercices, corrigés
- `scripts/` : scripts R nettoyés
- `rmarkdown/` : rapport de corrigés (.Rmd + HTML)
- `assets/` : CSS/JS/images

## Prérequis
- Navigateur web moderne
- R >= 4.2 recommandé
- Packages : dplyr, ggplot2, readr, tidyr, broom, FactoMineR, factoextra, rmarkdown

## Installation locale
Ouvrir `index.html` dans un navigateur.

## Rendu du rapport R Markdown
```bash
Rscript -e "rmarkdown::render('rmarkdown/corriges_TP_support_complet.Rmd')"
```

## Déploiement GitHub Pages
1. Pousser le dépôt sur GitHub.
2. Ouvrir **Settings > Pages**.
3. Choisir la branche `main`.
4. Choisir la racine du dépôt comme source.
5. Accéder au site via l’URL GitHub Pages.

## Commandes utiles
```bash
python -m http.server 8000
Rscript scripts/InitR_complet_nettoye.R
Rscript scripts/corriges_TP_support_complet_nettoye.R
```

## Auteur
Vital KIBANGU

## Maintenance
Mettre à jour les exemples R, vérifier les liens internes et maintenir la cohérence entre pages HTML, scripts et rapport R Markdown.
