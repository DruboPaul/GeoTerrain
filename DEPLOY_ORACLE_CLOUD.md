# 🚀 GeoTerrain - Oracle Cloud Deployment Guide

Complete guide to deploy GeoTerrain on Oracle Cloud Free Tier (100% Free Forever).

---

## 📋 Prerequisites

- Email address for Oracle Cloud account
- Credit/Debit card (for verification only - ₹0 will be charged)
- SSH client (Windows: use built-in `ssh` command or PuTTY)

---

## Part 1: Create Oracle Cloud Account

### Step 1: Sign Up
1. Go to [https://www.oracle.com/cloud/free/](https://www.oracle.com/cloud/free/)
2. Click **"Start for Free"**
3. Fill in your details:
   - Email
   - Country: Bangladesh (or your country)
   - Name
4. Verify your email
5. Add payment method (₹0 charged - verification only)
6. Choose **Home Region**: `ap-mumbai-1` (Mumbai) - closest to Bangladesh

### Step 2: Wait for Approval
- Usually instant, sometimes 1-2 hours
- You'll receive an email when ready

---

## Part 2: Create Free Virtual Machine

### Step 1: Login to Oracle Cloud Console
1. Go to [https://cloud.oracle.com/](https://cloud.oracle.com/)
2. Enter your Cloud Account Name (from signup email)
3. Login with your credentials

### Step 2: Create VM Instance
1. From the main menu, click **"Create a VM instance"**
2. Configure:

| Setting | Value |
|---------|-------|
| **Name** | `geoterrain-server` |
| **Compartment** | (default) |
| **Placement** | (default) |
| **Image** | Click **Change Image** → Select **Ubuntu 22.04** → Click **Select Image** |
| **Shape** | Keep **VM.Standard.E2.1.Micro** (Always Free) ✅ |

### Step 3: Configure SSH Access
1. Under **Add SSH keys**, select **Generate a key pair**
2. Click **Save private key** - download the `.key` file
3. Keep this file safe! You need it to connect

### Step 4: Create Instance
1. Click **Create**
2. Wait 2-3 minutes for status to show **RUNNING**
3. Copy the **Public IP Address** (e.g., `129.154.xxx.xxx`)

---

## Part 3: Connect to Your Server

### On Windows (PowerShell or CMD):
```powershell
# Navigate to where you saved the key file
cd Downloads

# Connect via SSH
ssh -i your-key-file.key ubuntu@YOUR_SERVER_IP
```

### First Time Connection:
- Type `yes` when asked about fingerprint
- You're now connected to your server!

---

## Part 4: Upload GeoTerrain to GitHub

### On Your Local Computer:
1. Create a new GitHub repository named `GeoTerrain`
2. Upload the entire `GeoTerrain_App` folder
3. Make sure all files are uploaded including the `deploy` folder

---

## Part 5: Install GeoTerrain on Server

### Run these commands one by one:

```bash
# 1. Clone your GitHub repository
cd /srv/shiny-server
sudo git clone https://github.com/YOUR_USERNAME/GeoTerrain.git geoterrain

# 2. Set permissions
sudo chown -R shiny:shiny /srv/shiny-server/geoterrain

# 3. Make install script executable
sudo chmod +x /srv/shiny-server/geoterrain/deploy/install_server.sh

# 4. Run the installation (takes 20-30 minutes)
sudo /srv/shiny-server/geoterrain/deploy/install_server.sh
```

☕ **This will take 20-30 minutes. Go have some tea!**

---

## Part 6: Configure Oracle Cloud Firewall

### Step 1: Open Port in Security List
1. Go to Oracle Cloud Console
2. Navigate to: **Networking → Virtual Cloud Networks**
3. Click on your VCN (auto-created)
4. Click on your **Subnet**
5. Click on your **Security List**
6. Click **Add Ingress Rules**
7. Add this rule:

| Field | Value |
|-------|-------|
| Source CIDR | `0.0.0.0/0` |
| Destination Port Range | `3838` |
| Description | `Shiny Server` |

8. Click **Add Ingress Rules**

---

## ✅ Your App is Now Live!

Open your browser and go to:
```
http://YOUR_SERVER_IP:3838/geoterrain/
```

Replace `YOUR_SERVER_IP` with your actual server IP address.

---

## 🔧 Troubleshooting

### Check if Shiny Server is running:
```bash
sudo systemctl status shiny-server
```

### View error logs:
```bash
sudo tail -100 /var/log/shiny-server/*.log
```

### Restart Shiny Server:
```bash
sudo systemctl restart shiny-server
```

### If 3D doesn't work (rgl issues):
```bash
# Enable virtual display for headless 3D rendering
echo "export DISPLAY=:99" | sudo tee -a /etc/environment
sudo Xvfb :99 -screen 0 1024x768x24 &
sudo systemctl restart shiny-server
```

---

## 📱 Access from Anywhere

Share this URL with anyone:
```
http://YOUR_SERVER_IP:3838/geoterrain/
```

They can use GeoTerrain from their browser - no installation needed!

---

---

# 🚀 জিওটেরেইন - ওরাকল ক্লাউড ডেপ্লয়মেন্ট গাইড (বাংলা)

Oracle Cloud Free Tier-এ GeoTerrain চালু করার সম্পূর্ণ নির্দেশিকা (১০০% বিনামূল্যে, চিরকাল)।

---

## 📋 প্রয়োজনীয় জিনিস

- ইমেইল অ্যাড্রেস
- ক্রেডিট/ডেবিট কার্ড (শুধু ভেরিফিকেশনের জন্য - ₹০ কাটবে)
- SSH ক্লায়েন্ট (Windows-এ বিল্ট-ইন আছে)

---

## পার্ট ১: Oracle Cloud অ্যাকাউন্ট তৈরি

### ধাপ ১: সাইন আপ
1. যান [https://www.oracle.com/cloud/free/](https://www.oracle.com/cloud/free/)
2. **"Start for Free"** ক্লিক করুন
3. আপনার তথ্য দিন
4. ইমেইল ভেরিফাই করুন
5. পেমেন্ট মেথড যোগ করুন (₹০ কাটবে)
6. **Home Region**: `ap-mumbai-1` (Mumbai) সিলেক্ট করুন

---

## পার্ট ২: ফ্রি VM তৈরি করুন

1. Oracle Cloud Console-এ লগইন করুন
2. **"Create a VM instance"** ক্লিক করুন
3. নাম দিন: `geoterrain-server`
4. **Image**: Ubuntu 22.04 সিলেক্ট করুন
5. **Shape**: VM.Standard.E2.1.Micro (Always Free) রাখুন
6. SSH key ডাউনলোড করুন
7. **Create** ক্লিক করুন
8. Public IP কপি করুন

---

## পার্ট ৩: সার্ভারে কানেক্ট করুন

Windows PowerShell-এ:
```powershell
ssh -i your-key-file.key ubuntu@YOUR_SERVER_IP
```

---

## পার্ট ৪: GeoTerrain ইনস্টল করুন

```bash
# GitHub থেকে ক্লোন করুন
cd /srv/shiny-server
sudo git clone https://github.com/YOUR_USERNAME/GeoTerrain.git geoterrain

# পারমিশন সেট করুন
sudo chown -R shiny:shiny /srv/shiny-server/geoterrain

# ইনস্টল স্ক্রিপ্ট চালান (২০-৩০ মিনিট)
sudo chmod +x /srv/shiny-server/geoterrain/deploy/install_server.sh
sudo /srv/shiny-server/geoterrain/deploy/install_server.sh
```

---

## পার্ট ৫: ফায়ারওয়াল সেটআপ

1. Oracle Cloud Console → Networking → Virtual Cloud Networks
2. Subnet → Security List → Add Ingress Rules
3. Source: `0.0.0.0/0`, Port: `3838`

---

## ✅ আপনার অ্যাপ লাইভ!

ব্রাউজারে যান:
```
http://YOUR_SERVER_IP:3838/geoterrain/
```

এই লিংক যেকোনো মানুষকে শেয়ার করতে পারবেন!

---
