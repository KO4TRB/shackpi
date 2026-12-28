# ShackPi (Hamlib-Free Edition)

A lightweight, touch-friendly Raspberry Pi web dashboard and direct hardware rig controller built without `rigctld` or Hamlib daemons.

## Features
- **Zero Hamlib / Zero Port Locks:** Communicates directly with the **Icom IC-7300** via native binary CI-V serial (`pyserial`, auto-baud detection) and keys the **Digirig Lite** via native Linux `/dev/hidraw` CM108 GPIO3 hardware PTT.
- **On-Demand Port Release:** One-tap **START RIG / STOP RIG** button cleanly opens or releases USB serial and HID interfaces so desktop apps (WSJT-X, JS8Call, Fldigi) never collide on ports.
- **2m / VHF Digital Suite Launcher:** Start, stop, and monitor **Direwolf TNC** (`-t 0` with live classic white-background colored log console), **PacketSMS** (`:5050`), **Pat Winlink** (`:8080`), **QSSTV**, and **Fldigi** from one screen.
- **Kiosk Desktop Shortcuts:** Includes `Start ShackPi` (dedicated full-screen kiosk window) and `Stop ShackPi` desktop icons.

## Hardware Setup
- **HF Rig:** Icom IC-7300 connected via USB (`10c4:ea60` -> `/dev/rig_ic7300`, `CI-V USB Port` set to `Unlink from [REMOTE]`).
- **2m / VHF Interface:** Digirig Lite (`0d8c:0012` -> `/dev/rig_digirig_lite`, ALSA `plughw:Device,0`, `PTT CM108`).

## Quick Install
```bash
git clone https://github.com/KO4TRB/shackpi.git
cd shackpi
chmod +x install.sh
./install.sh
```
Open `http://127.0.0.1:5000` (or `http://<pi-ip>:5000` from your phone/tablet).
