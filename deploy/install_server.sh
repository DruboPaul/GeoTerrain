#!/bin/bash
# ============================================================
# GeoTerrain Oracle Cloud Server Setup Script
# Run this on a fresh Ubuntu 22.04 VM (Oracle Cloud Free Tier)
# ============================================================

set -e  # Exit on any error

echo "=============================================="
echo "  GeoTerrain Server Setup - Starting..."
echo "=============================================="

# Update system
echo "[1/7] Updating system packages..."
sudo apt update && sudo apt upgrade -y

# Install system dependencies for R spatial packages
echo "[2/7] Installing system dependencies..."
sudo apt install -y \
    software-properties-common \
    dirmngr \
    gnupg \
    apt-transport-https \
    ca-certificates \
    libcurl4-openssl-dev \
    libssl-dev \
    libxml2-dev \
    libfontconfig1-dev \
    libharfbuzz-dev \
    libfribidi-dev \
    libfreetype6-dev \
    libpng-dev \
    libtiff5-dev \
    libjpeg-dev \
    libgdal-dev \
    gdal-bin \
    libgeos-dev \
    libproj-dev \
    proj-data \
    proj-bin \
    libudunits2-dev \
    libv8-dev \
    libprotobuf-dev \
    protobuf-compiler \
    libsodium-dev \
    libsecret-1-dev \
    libgl1-mesa-dev \
    libglu1-mesa-dev \
    xvfb \
    x11-utils \
    mesa-utils

# Add R repository and install R
echo "[3/7] Installing R 4.x..."
wget -qO- https://cloud.r-project.org/bin/linux/ubuntu/marutter_pubkey.asc | sudo tee -a /etc/apt/trusted.gpg.d/cran_ubuntu_key.asc
sudo add-apt-repository "deb https://cloud.r-project.org/bin/linux/ubuntu $(lsb_release -cs)-cran40/" -y
sudo apt update
sudo apt install -y r-base r-base-dev

# Install Shiny Server
echo "[4/7] Installing Shiny Server..."
sudo R -e "install.packages('shiny', repos='https://cloud.r-project.org/')"
wget https://download3.rstudio.org/ubuntu-18.04/x86_64/shiny-server-1.5.21.1012-amd64.deb
sudo dpkg -i shiny-server-1.5.21.1012-amd64.deb
rm shiny-server-1.5.21.1012-amd64.deb

# Install all R packages
echo "[5/7] Installing R packages (this takes 10-15 minutes)..."
sudo Rscript /srv/shiny-server/geoterrain/deploy/install_r_packages.R

# Configure Shiny Server
echo "[6/7] Configuring Shiny Server..."
sudo cp /srv/shiny-server/geoterrain/deploy/shiny-server.conf /etc/shiny-server/shiny-server.conf

# Configure firewall
echo "[7/7] Opening firewall port 3838..."
sudo iptables -I INPUT -p tcp --dport 3838 -j ACCEPT
sudo apt install -y iptables-persistent
sudo netfilter-persistent save

# Start Shiny Server
echo "Starting Shiny Server..."
sudo systemctl restart shiny-server
sudo systemctl enable shiny-server

echo ""
echo "=============================================="
echo "  ✅ SETUP COMPLETE!"
echo "=============================================="
echo ""
echo "Your GeoTerrain app is now live at:"
echo "  http://YOUR_SERVER_IP:3838/geoterrain/"
echo ""
echo "To check status: sudo systemctl status shiny-server"
echo "To view logs: sudo tail -f /var/log/shiny-server/*.log"
echo ""
