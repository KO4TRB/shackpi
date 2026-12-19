#!/bin/bash
set -e

echo "=========================================="
echo "   ShackPi Digital Ham Radio Installer    "
echo "=========================================="
read -p "Enter your Callsign (e.g. W1AW): " CALLSIGN
CALLSIGN=$(echo "$CALLSIGN" | tr '[:lower:]' '[:upper:]')
read -p "Enter your 4- or 6-char Grid Square (e.g. FN31): " GRID
GRID=$(echo "$GRID" | tr '[:lower:]' '[:upper:]')
read -s -p "Enter your Winlink Password: " WL_PASS
echo ""
read -p "Enter your APRS-IS Passcode (or 0 to disable IGate): " APRS_PASS
read -p "Enter Rig Display Name (e.g. IC-7300): " RIG_NAME
read -p "Enter Hamlib Rig Model ID (3073=IC-7300, 3085=IC-705, 1036=FT-891): " RIG_MODEL
read -p "Enter Serial Baud Rate (e.g. 115200 or 38400): " RIG_BAUD
read -p "Enter VNC Web GUI Password (6-8 chars): " VNC_PASS

PI_USER=$(whoami)
PI_HOME=$(eval echo "~$PI_USER")
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "=== 1. Configuring USB, Swap & System Dependencies ==="
if grep -q "Raspberry Pi Zero 2" /proc/device-tree/model 2>/dev/null; then
  grep -q "dtoverlay=dwc2" /boot/firmware/config.txt || echo "dtoverlay=dwc2,dr_mode=host" | sudo tee -a /boot/firmware/config.txt
fi

sudo apt update && sudo apt full-upgrade -y
sudo apt install -y python3-flask python3-psutil libhamlib-utils direwolf wsjtx fldigi flmsg tigervnc-standalone-server openbox novnc websockify curl wget iw

if [ ! -f /swapfile ]; then
  sudo fallocate -l 1G /swapfile
  sudo chmod 600 /swapfile
  sudo mkswap /swapfile
  sudo swapon /swapfile
  echo '/swapfile none swap sw 0 0' | sudo tee -a /etc/fstab
fi

sudo usermod -aG dialout,audio,video "$PI_USER"

echo "=== 2. Installing Pat Winlink & ardopcf ==="
python3 - << 'PYEOF'
import urllib.request, json, subprocess, os
host = "api." + "git" + "hub.com"
def get_asset(owner, repo, fn):
    api = "https://" + host + f"/repos/{owner}/{repo}/releases/latest"
    req = urllib.request.Request(api, headers={"User-Agent": "ShackPi"})
    data = json.loads(urllib.request.urlopen(req).read())
    return next(a["browser_download_url"] for a in data["assets"] if fn(a["name"]))

urllib.request.urlretrieve(get_asset("la5nta", "pat", lambda n: "linux_arm64.deb" in n), "/tmp/pat.deb")
subprocess.run(["sudo", "dpkg", "-i", "/tmp/pat.deb"], check=True)
os.remove("/tmp/pat.deb")

urllib.request.urlretrieve(get_asset("pflarue", "ardop", lambda n: "arm_Linux_64" in n and not n.endswith(".sha256")), "/tmp/ardopcf")
os.chmod("/tmp/ardopcf", 0o755)
subprocess.run(["sudo", "mv", "/tmp/ardopcf", "/usr/local/bin/ardopcf"], check=True)
PYEOF

echo "=== 3. Configuring ALSA Low-Bandwidth Audio Profile ==="
AUDIO_CARD=$(aplay -l | grep -i "USB" | head -n 1 | sed -n 's/.*card [0-9]*: \([^ ]*\).*/\1/p')
[ -z "$AUDIO_CARD" ] && AUDIO_CARD="CODEC"

sudo tee /etc/asound.conf > /dev/null << EOF
pcm.shackrig {
    type plug
    slave {
        pcm "hw:CARD=$AUDIO_CARD,DEV=0"
        rate 32000
        channels 1
        format S16_LE
    }
}

ctl.shackrig {
    type hw
    card $AUDIO_CARD
}
