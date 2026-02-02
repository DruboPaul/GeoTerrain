# ============================================================
# GeoTerrain R Package Installer
# Run with: sudo Rscript install_r_packages.R
# ============================================================

# Set CRAN mirror
options(repos = c(CRAN = "https://cloud.r-project.org/"))

# List of required packages
packages <- c(
  # Core Shiny
  "shiny",
  "bslib",
  "thematic",
  "shinycssloaders",
  
  # Spatial packages
  "sf",
  "terra",
  "sp",
  "raster",
  "gstat",
  "leaflet",
  
  # 3D Visualization
  "rayshader",
  "rgl",
  
  # Plotting
  "ggplot2",
  "viridis",
  
  # Data handling
  "dplyr",
  "readxl",
  "zip"
)

# Install packages
cat("Installing", length(packages), "packages...\n")

for (pkg in packages) {
  if (!requireNamespace(pkg, quietly = TRUE)) {
    cat("Installing:", pkg, "\n")
    tryCatch({
      install.packages(pkg, dependencies = TRUE)
    }, error = function(e) {
      cat("  ERROR installing", pkg, ":", e$message, "\n")
    })
  } else {
    cat("Already installed:", pkg, "\n")
  }
}

# Verify installation
cat("\n============================================\n")
cat("Verification:\n")
cat("============================================\n")

for (pkg in packages) {
  if (requireNamespace(pkg, quietly = TRUE)) {
    cat("✓", pkg, "\n")
  } else {
    cat("✗", pkg, "- FAILED\n")
  }
}

cat("\nPackage installation complete!\n")
