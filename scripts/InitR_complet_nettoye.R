# ============================================================
# Script : InitR_complet_nettoye.R
# Auteur : Vital KIBANGU
# Objet  : Support exécutable pour l'initiation à R (2 jours)
# ============================================================

required_packages <- c("dplyr", "ggplot2", "readr", "tidyr", "broom")
missing <- required_packages[!vapply(required_packages, requireNamespace, logical(1), quietly = TRUE)]
if (length(missing) > 0) {
  stop(sprintf("Packages manquants : %s", paste(missing, collapse = ", ")))
}

invisible(lapply(required_packages, library, character.only = TRUE))

dir.create("outputs", showWarnings = FALSE, recursive = TRUE)
set.seed(123)

# Section 1 - Données simulées reproductibles
donnees <- tibble(
  secteur = sample(c("Industrie", "Services", "Public"), 200, replace = TRUE),
  revenu = rnorm(200, mean = 2500, sd = 400),
  score = rnorm(200, mean = 50, sd = 10)
)

# Section 2 - Préparation
donnees_prop <- donnees |>
  mutate(revenu = round(revenu, 2)) |>
  group_by(secteur) |>
  summarise(revenu_moyen = mean(revenu), score_moyen = mean(score), .groups = "drop")

print(donnees_prop)

# Section 3 - Visualisation
g <- ggplot(donnees, aes(x = revenu, fill = secteur)) +
  geom_histogram(alpha = 0.6, bins = 25, position = "identity") +
  theme_minimal()

print(g)
ggsave("outputs/hist_revenu.png", g, width = 8, height = 5, dpi = 120)
