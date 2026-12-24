#!/bin/bash
set -e

PI_USER=$(whoami)
INSTALL_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "=========================================="
echo "   ShackPi (Hamlib-Free) Installer        "
echo "=========================================="

read -p "Enter your Callsign [KO4TRB]: " CALLSIGN
CALLSIGN=${CALLSIGN:-KO4TRB}
CALLSIGN=$(echo "$CALLSIGN" | tr '[:lower:]' '[:upper:]')

echo "=== 1. Installing System Dependencies (Zero Hamlib Daemon) ==="
sudo apt update
sudo apt install -y python3-flask python3-serial python3-psutil git curl usbutils alsa-utils

echo "=== 2. Installing Persistent USB udev Rules ==="
sudo tee /etc/udev/rules.d/99-shackpi.rules > /dev/null << 'UDEV'
# Icom IC-7300 USB Serial (Silicon Labs CP2102)
SUBSYSTEM=="tty", ATTRS{idVendor}=="10c4", ATTRS{idProduct}=="ea60", SYMLINK+="rig_ic7300", MODE="0666"

# Digirig Lite (C-Media CM108 Audio + HID GPIO3 PTT)
SUBSYSTEM=="hidraw", ATTRS{idVendor}=="0d8c", ATTRS{idProduct}=="0012", SYMLINK+="rig_digirig_lite", MODE="0666"
SUBSYSTEM=="hidraw", ATTRS{idVendor}=="0d8c", ATTRS{idProduct}=="013c", SYMLINK+="rig_digirig_lite", MODE="0666"

# USB GPS Dongle (u-blox)
SUBSYSTEM=="tty", ATTRS{idVendor}=="1546", SYMLINK+="shack_gps", MODE="0666"
UDEV

sudo udevadm control --reload-rules
sudo udevadm trigger

echo "=== 3. Updating Station Callsign ==="
python3 -c "import json; p='$INSTALL_DIR/config.json'; c=json.load(open(p)); c['callsign']='$CALLSIGN'; json.dump(c, open(p,'w'), indent=2)"

echo "=== 4. Configuring Passwordless Service Control & Systemd ==="
echo "$PI_USER ALL=(ALL) NOPASSWD: /usr/bin/systemctl start shackpi, /usr/bin/systemctl stop shackpi, /usr/bin/systemctl restart shackpi" | sudo tee /etc/sudoers.d/shackpi-control > /dev/null
sudo chmod 0440 /etc/sudoers.d/shackpi-control

sudo tee /etc/systemd/system/shackpi.service > /dev/null << EOF
[Unit]
Description=ShackPi Hamlib-Free Rig Control
After=network.target

[Service]
User=$PI_USER
WorkingDirectory=$INSTALL_DIR
ExecStart=/usr/bin/python3 $INSTALL_DIR/app.py
Restart=always
RestartSec=3

[Install]
WantedBy=multi-user.target
