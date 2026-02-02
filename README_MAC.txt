# How to Run GeoTerrain on macOS

The core application (app.R) works on Mac, but the ".bat" and ".exe" files are for Windows only.

Step 1: Install R
-----------------
1. Download and install R for macOS from: https://cran.r-project.org/bin/macosx/
2. (Recommended) Install RStudio Desktop for Mac.

Step 2: Install Libraries (First Time Only)
-------------------------------------------
1. Open R or RStudio.
2. File -> Open File -> Select "install_deps.R".
3. Click "Source" or select all text and Run.
   (Wait for installation to complete. It may ask to install 'XQuartz' for 3D graphics, say Yes).

Step 3: Run the App
-------------------
1. Open "run.R" in RStudio.
2. Click "Run App" (or select all code and Run).

Alternatively via Terminal:
1. Open Terminal.
2. Navigate to this folder: `cd /path/to/GeoTerrain_App`
3. Run: `Rscript run.R`
