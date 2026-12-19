import os, json, socket, subprocess, psutil
from flask import Flask, render_template, request, jsonify

app = Flask(__name__)
RIGCTLD_HOST, RIGCTLD_PORT = "127.0.0.1", 4532
SERVICES = ["rigctld", "ardopcf", "pat", "direwolf"]
BASE_DIR = os.path.dirname(os.path.abspath(__file__))

def get_station_info():
    cfg_path = os.path.join(BASE_DIR, "station.json")
    if os.path.exists(cfg_path):
        with open(cfg_path) as f:
            return json.load(f)
    return {"callsign": "N0CALL", "rig_name": "HF Transceiver"}

def send_rigctl(cmd):
    try:
        res = subprocess.run(["rigctl", "-m", "2", "-r", f"{RIGCTLD_HOST}:{RIGCTLD_PORT}"] + cmd.split(), capture_output=True, text=True, timeout=4)
        lines = [l.strip() for l in res.stdout.splitlines() if l.strip() and not l.startswith("rigctld:")]
        return "\n".join(lines) if res.returncode == 0 and lines else None
    except Exception:
        return None

@app.route("/")
def index():
    return render_template("index.html", station=get_station_info())

@app.route("/api/status")
def status():
    freq = send_rigctl("f")
    mode_raw = send_rigctl("m")
    mode = mode_raw.splitlines()[0] if mode_raw else "OFFLINE"
    mem = psutil.virtual_memory()
    try:
        c = int(open("/sys/class/thermal/thermal_zone0/temp").read().strip()) / 1000.0
        temp = f"{c:.1f}°C / {c * 9/5 + 32:.1f}°F"
    except Exception:
        temp = "N/A"
    return jsonify({
        "temp": temp,
        "ram": f"{mem.percent}% ({mem.used // (1024*1024)}MB / {mem.total // (1024*1024)}MB)",
        "cpu": f"{psutil.cpu_percent()}%",
        "rig_online": freq is not None,
        "freq": int(freq) if freq and freq.isdigit() else 0,
        "mode": mode,
        "services": {s: subprocess.run(["systemctl", "is-active", s], capture_output=True, text=True).stdout.strip() == "active" for s in SERVICES}
    })

@app.route("/api/logs/direwolf")
def direwolf_logs():
    res = subprocess.run(["journalctl", "-u", "direwolf", "-n", "25", "--no-pager", "-o", "cat"], capture_output=True, text=True)
    return jsonify({"logs": res.stdout.strip() or "No Direwolf packets decoded yet..."})

@app.route("/api/rig", methods=["POST"])
def control_rig():
    d = request.json
    if "step" in d:
        cur = send_rigctl("f")
        if cur and cur.isdigit():
            send_rigctl(f"F {int(cur) + int(d['step'])}")
    if "freq" in d:
        send_rigctl(f"F {int(d['freq'])}")
    if "mode" in d:
        send_rigctl(f"M {d['mode']} 0")
    return jsonify({"ok": True})

@app.route("/api/service", methods=["POST"])
def control_service():
    d = request.json
    svc, act = d.get("service"), d.get("action")
    if svc in SERVICES and act in ["start", "stop", "restart"]:
        if act in ["start", "restart"]:
            if svc == "direwolf": subprocess.run(["sudo", "systemctl", "stop", "ardopcf"])
            elif svc == "ardopcf": subprocess.run(["sudo", "systemctl", "stop", "direwolf"])
        subprocess.run(["sudo", "systemctl", act, svc])
        return jsonify({"ok": True})
    return jsonify({"ok": False}), 400

@app.route("/api/launch/<app_name>", methods=["POST"])
def launch_gui(app_name):
    if app_name in ["wsjtx", "fldigi", "stop"]:
        subprocess.Popen([os.path.join(BASE_DIR, "launch-gui.sh"), app_name])
        return jsonify({"ok": True})
    return jsonify({"ok": False}), 400

if __name__ == "__main__":
    app.run(host="0.0.0.0", port=5000)
