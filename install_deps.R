# install_deps.R
# Installs all required packages for GeoTerrain

pkg_list <- c("shiny", "sf", "terra", "gstat", "ggplot2", "viridis", "rayshader", "rgl", "zip", "bslib", "thematic", "shinycssloaders", "leaflet", "readxl", "dplyr")

print("Checking and installing packages...")

for (pkg in pkg_list) {
  if (!require(pkg, character.only = TRUE)) {
    print(paste("Installing:", pkg))
    install.packages(pkg, repos = "https://cloud.r-project.org")
  } else {
    print(paste("Already installed:", pkg))
  }
}

print("All dependencies installed successfully.")
