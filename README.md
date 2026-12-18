# ShackPi — Mobile Ham Radio Digital Hub

All-in-one headless digital mode & rig-control dashboard built for Raspberry Pi Zero 2 W, Pi 4, and Pi 5.

## Features
- **Mobile Rig Control (`:5000`):** Live VFO readout, direct QSY, VFO step buttons, and HF/VHF band presets via Hamlib `rigctld`.
- **HF Winlink + ARDOP (`:8080` / `:8514`):** Pre-wired Pat Winlink web inbox + `ardopcf` modem with automatic CAT/PTT control.
- **300-Baud HF Packet & APRS IGate (`direwolf`):** Live packet monitor console embedded directly in the web dashboard.
- **Browser-Based WSJT-X & Fldigi + Flmsg (`:6080`):** One-tap launch into a lightweight virtual desktop streamed straight to Safari/Chrome via noVNC.

## Quick Install (Raspberry Pi OS 64-bit Lite)
1. Connect your transceiver's USB CAT/Audio cable to the Raspberry Pi.
2. Clone this repository and run the interactive installer:
   ```bash
   git clone <YOUR_PRIVATE_REPO_URL>
   cd shackpi-release
   ./install.sh
   ```
3. Open `http://<your-pi-hostname>.local:5000` on your phone or browser.
