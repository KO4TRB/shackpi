# 📻 ShackPi — Mobile Ham Radio Digital Hub & Rig Control

Turn a **\$15 Raspberry Pi Zero 2 W** (or Pi 4 / Pi 5) and a single USB cable into a complete, iPhone-friendly digital mode station and rig-control server—**no monitor, keyboard, or VNC app required.**

Control your transceiver, send/receive HF Winlink email & Radiograms, monitor 300-baud HF APRS packets, and run WSJT-X (FT8) or Fldigi + Flmsg directly from **Safari or Chrome on your phone, tablet, or laptop.**

💖 **Support Development & Updates:** [Sponsor @KO4TRB on GitHub](https://github.com/sponsors/KO4TRB)

---

## 🔥 Features

* **📱 Built for Mobile Browsers (`:5000`):** Fast, dark-mode touch dashboard designed for your iPhone or iPad. Check live VFO frequency/mode, tap band presets (`80m/40m/20m Winlink`, `30m APRS`, `FT8`), step the VFO, or QSY directly.
* **✉️ Full HF Winlink + ARDOP (`:8080` / `:8514`):** Pre-configured Pat Winlink web inbox + `ardopcf` soundcard modem with automatic CAT frequency/mode switching, PTT control, and live audio waterfall.
* **📡 300-Baud HF Packet & APRS IGate (`Direwolf`):** Built-in live scrolling packet decoder console right on your dashboard, with optional APRS-IS IGate forwarding and automatic soundcard conflict protection.
* **🖥️ Browser-Based WSJT-X (FT8) & Fldigi + Flmsg (`:6080`):** Launch full desktop WSJT-X or Fldigi + Flmsg inside a lightweight virtual display streamed straight to your phone or laptop browser via noVNC—plus a one-tap **Stop GUI Apps** button to reclaim RAM instantly.
* **⚡ Tuned for Pi Zero 2 W Stability:** Automatically configures `dwc2` USB host mode, 32 kHz low-bandwidth ALSA audio profiles (eliminating USB 1.1 hub collisions on Icom radios), 1 GB swap, and Wi-Fi power-save lock.

---

## 🔌 Hardware Note (Pi Zero 2 W + IC-7300)

* **Use an Externally Powered USB 2.0 Hub:** When running ShackPi on a **Raspberry Pi Zero 2 W** (or Pi 3) with an **Icom IC-7300**, connect the radio through an **externally powered USB 2.0 hub** rather than a passive OTG adapter. This prevents the Zero 2 W's `dwc_otg` controller from dropping the internal USB hub (`usb_set_interface failed (-110)` / `cp210x status: -71`) during full-power ARDOP/Winlink transmissions.

---

## 🚀 Quick Install (Raspberry Pi OS 64-bit Lite)

1. Flash a fresh **Raspberry Pi OS 64-bit Lite** microSD card and plug in your transceiver's USB CAT/Audio cable.
2. Install `git`, clone this repository, and run the interactive installer:
   ```bash
   sudo apt update && sudo apt install -y git
   git clone https://github.com/KO4TRB/shackpi.git
   cd shackpi
   ./install.sh
   ```
3. Follow the prompts for your **Callsign, Grid Square, Winlink Password, APRS Passcode, and Radio Model**, then open `http://shackpi.local:5000` on your phone or browser!

---

## 73 de KO4TRB
Questions, radio profiles, or feature requests? Open an issue or support the project via [GitHub Sponsors](https://github.com/sponsors/KO4TRB).
