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
  echo "NOTE: On Pi Zero 2 W + IC-7300, use an externally powered USB 2.0 hub to prevent dwc_otg USB resets during TX."
fi

if [ -f /boot/firmware/cmdline.txt ] && ! grep -q "usbcore.autosuspend=-1" /boot/firmware/cmdline.txt; then
  sudo sed -i 's/$/ usbcore.autosuspend=-1/' /boot/firmware/cmdline.txt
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
python3 - << 'INNERPY'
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
INNERPY

echo "=== 3. Configuring ALSA Low-Bandwidth Audio Profile ==="
AUDIO_CARD=$(aplay -l | grep -i "USB" | head -n 1 | sed -n 's/.*card [0-9]*: \([^ ]*\).*/\1/p')
[ -z "$AUDIO_CARD" ] && AUDIO_CARD="CODEC"

sudo tee /etc/asound.conf > /dev/null << ALSAEOF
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
ALSAEOF

echo "=== 4. Detecting Persistent Radio Serial Port ==="
SERIAL_DEV=$(ls /dev/serial/by-id/* 2>/dev/null | head -n 1)
[ -z "$SERIAL_DEV" ] && SERIAL_DEV="/dev/ttyUSB0"
echo "Using CAT Serial Device: $SERIAL_DEV"

EXTRA_ARGS=""
if [ "$RIG_MODEL" = "3073" ] || [ "$RIG_MODEL" = "3085" ]; then
  EXTRA_ARGS="--set-conf=post_write_delay=5,timeout=1000,retry=3"
fi

echo "=== 5. Configuring Pat Winlink, Direwolf & Station Metadata ==="
mkdir -p "$PI_HOME/.config/pat"
cat << PATEOF > "$PI_HOME/.config/pat/config.json"
{
  "mycall": "$CALLSIGN",
  "secure_login_password": "$WL_PASS",
  "auxiliary_addresses": [],
  "locator": "$GRID",
  "service_codes": ["PUBLIC"],
  "http_addr": "0.0.0.0:8080",
  "motd": ["ShackPi Winlink Gateway ($CALLSIGN)"],
  "connect_aliases": {
    "telnet": "telnet://{mycall}:CMSTelnet@cms.winlink.org:8772/wl2k"
  },
  "listen": [],
  "hamlib_rigs": {
    "shackrig": { "address": "127.0.0.1:4532", "network": "tcp" }
  },
  "ardop": {
    "addr": "127.0.0.1:8515",
    "arq_bandwidth": { "Forced": false, "Max": 500 },
    "rig": "shackrig",
    "ptt_ctrl": true,
    "beacon_interval": 0,
    "cwid_enabled": true
  }
}
PATEOF

cat << DWEOF > "$PI_HOME/direwolf.conf"
ADEVICE shackrig shackrig
ACHANNELS 1
CHANNEL 0
MYCALL $CALLSIGN-10
MODEM 300 1600:1800
PTT RIG 2 127.0.0.1:4532
AGWPORT 8000
KISSPORT 8001
DWEOF

if [ "$APRS_PASS" != "0" ] && [ -n "$APRS_PASS" ]; then
cat << IGEOF >> "$PI_HOME/direwolf.conf"
IGSERVER noam.aprs2.net
IGLOGIN $CALLSIGN-10 $APRS_PASS
PBEACON sendto=IG delay=0:30 every=15:00 symbol="igate" overlay=R lat=35.0000 long=-80.0000 comment="ShackPi HF IGate"
IGEOF
fi

cat << STEOF > "$SCRIPT_DIR/app/station.json"
{
  "callsign": "$CALLSIGN",
  "grid": "$GRID",
  "rig_name": "$RIG_NAME",
  "rig_model": "$RIG_MODEL",
  "baud": "$RIG_BAUD"
}
STEOF
chmod +x "$SCRIPT_DIR/app/launch-gui.sh"

echo "=== 6. Configuring VNC Web GUI (:6080) ==="
mkdir -p "$PI_HOME/.config/tigervnc"
echo "$VNC_PASS" | vncpasswd -f > "$PI_HOME/.config/tigervnc/passwd"
chmod 600 "$PI_HOME/.config/tigervnc/passwd"
cat << 'VNCEOF' > "$PI_HOME/.config/tigervnc/xstartup"
#!/bin/sh
unset SESSION_MANAGER
unset DBUS_SESSION_BUS_ADDRESS
exec openbox-session
VNCEOF
chmod +x "$PI_HOME/.config/tigervnc/xstartup"

echo "=== 7. Installing Systemd Services & USB Udev Watchdog ==="
echo 'ACTION=="add", SUBSYSTEM=="tty", ENV{ID_BUS}=="usb", RUN+="/bin/sh -c '\''sleep 2; /usr/bin/systemctl restart --no-block rigctld'\''"' | sudo tee /etc/udev/rules.d/99-shackpi-rigctld.rules > /dev/null

sudo tee /etc/systemd/system/rigctld.service > /dev/null << RIGEOF
[Unit]
Description=Hamlib rigctld for $RIG_NAME
After=network.target

[Service]
User=$PI_USER
Nice=-5
ExecStart=/usr/bin/rigctld -m $RIG_MODEL -r $SERIAL_DEV -s $RIG_BAUD -T 127.0.0.1 -t 4532 $EXTRA_ARGS
Restart=always
RestartSec=3
TimeoutStopSec=3

[Install]
WantedBy=multi-user.target
RIGEOF

sudo tee /etc/systemd/system/ardopcf.service > /dev/null << ARDEOF
[Unit]
Description=ARDOPCF Soundcard Modem
After=network.target rigctld.service

[Service]
User=$PI_USER
ExecStart=/usr/local/bin/ardopcf -G 8514 8515 shackrig shackrig -p RIG:2:127.0.0.1:4532
Restart=on-failure
RestartSec=3

[Install]
WantedBy=multi-user.target
ARDEOF

sudo tee /etc/systemd/system/pat.service > /dev/null << PATSVCEOF
[Unit]
Description=Pat Winlink Web Client
After=network.target rigctld.service ardopcf.service

[Service]
User=$PI_USER
WorkingDirectory=$PI_HOME
ExecStart=/usr/bin/pat http
Restart=always
RestartSec=3

[Install]
WantedBy=multi-user.target
PATSVCEOF

sudo tee /etc/systemd/system/direwolf.service > /dev/null << DWSVCEOF
[Unit]
Description=Direwolf 300-Baud HF Packet & APRS TNC
After=network.target rigctld.service

[Service]
User=$PI_USER
WorkingDirectory=$PI_HOME
ExecStart=/usr/bin/direwolf -c $PI_HOME/direwolf.conf -t 0
Restart=on-failure
RestartSec=3

[Install]
WantedBy=multi-user.target
DWSVCEOF

sudo tee /etc/systemd/system/shackpi-vnc.service > /dev/null << VNCSVCEOF
[Unit]
Description=ShackPi Virtual Desktop & noVNC (:6080)
After=network.target

[Service]
Type=forking
User=$PI_USER
ExecStartPre=-/usr/bin/vncserver -kill :1
ExecStart=/usr/bin/vncserver :1 -geometry 1440x900 -depth 16 -localhost yes
ExecStartPost=/bin/sh -c '/usr/bin/websockify --web=/usr/share/novnc/ 6080 localhost:5901 >/dev/null 2>&1 &'
ExecStop=/usr/bin/vncserver -kill :1
Restart=on-failure

[Install]
WantedBy=multi-user.target
VNCSVCEOF

sudo tee /etc/systemd/system/shackpi.service > /dev/null << APPEOF
[Unit]
Description=ShackPi Web Dashboard (:5000)
After=network.target rigctld.service

[Service]
User=$PI_USER
WorkingDirectory=$SCRIPT_DIR/app
ExecStart=/usr/bin/python3 $SCRIPT_DIR/app/app.py
Restart=always
RestartSec=3

[Install]
WantedBy=multi-user.target
APPEOF

sudo tee /etc/systemd/system/shackpi-wifi-powersave.service > /dev/null << 'WIFIEOF'
[Unit]
Description=Disable Wi-Fi Power Save for Low-Latency Rig Control
After=network.target

[Service]
Type=oneshot
ExecStart=-/usr/sbin/iw dev wlan0 set power_save off
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
WIFIEOF

echo "\"$PI_USER\" ALL=(ALL) NOPASSWD: /usr/bin/systemctl start rigctld, /usr/bin/systemctl stop rigctld, /usr/bin/systemctl restart rigctld, /usr/bin/systemctl start ardopcf, /usr/bin/systemctl stop ardopcf, /usr/bin/systemctl restart ardopcf, /usr/bin/systemctl start pat, /usr/bin/systemctl stop pat, /usr/bin/systemctl restart pat, /usr/bin/systemctl start direwolf, /usr/bin/systemctl stop direwolf, /usr/bin/systemctl restart direwolf" | sudo tee /etc/sudoers.d/shackpi > /dev/null
sudo chmod 0440 /etc/sudoers.d/shackpi

sudo udevadm control --reload-rules
sudo systemctl daemon-reload
sudo systemctl enable --now shackpi-wifi-powersave rigctld ardopcf pat shackpi-vnc shackpi

echo "=========================================="
echo " ✅ ShackPi Installation Complete!"
echo " Dashboard : http://$(hostname).local:5000"
echo " Pat Inbox : http://$(hostname).local:8080"
echo " Web GUI   : http://$(hostname).local:6080/vnc.html"
echo "=========================================="
