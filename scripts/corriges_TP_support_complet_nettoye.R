# ============================================================
# Script : corriges_TP_support_complet_nettoye.R
# Auteur : Vital KIBANGU
# Objet  : Corrigés structurés des exercices et TP
# ============================================================

required_packages <- c("dplyr", "ggplot2", "FactoMineR", "factoextra")
missing <- required_packages[!vapply(required_packages, requireNamespace, logical(1), quietly = TRUE)]
if (length(missing) > 0) {
  stop(sprintf("Packages manquants : %s", paste(missing, collapse = ", ")))
}

invisible(lapply(required_packages, library, character.only = TRUE))
dir.create("outputs", showWarnings = FALSE, recursive = TRUE)

# Exercice 1 - Statistiques descriptives
data(iris)
resume <- iris |>
  group_by(Species) |>
  summarise(across(where(is.numeric), list(moy = mean, sd = sd), .names = "{.col}_{.fn}"))
print(resume)

# TP - ACP
acp <- FactoMineR::PCA(iris[, 1:4], graph = FALSE)
print(acp$eig)
p <- factoextra::fviz_pca_ind(acp, habillage = iris$Species)
print(p)
ggsave("outputs/acp_iris.png", p, width = 8, height = 5, dpi = 120)
