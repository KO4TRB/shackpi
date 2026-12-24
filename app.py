import json, os, subprocess, psutil
from flask import Flask, jsonify, render_template, request
from rig_serial import DirectRig

app = Flask(__name__)
BASE_DIR = os.path.dirname(os.path.abspath(__file__))
CONFIG_PATH = os.path.join(BASE_DIR, "config.json")

def load_config():
    with open(CONFIG_PATH, "r") as f:
        return json.load(f)

def save_config(cfg):
    with open(CONFIG_PATH, "w") as f:
        json.dump(cfg, f, indent=2)

config = load_config()
rig = DirectRig()
rig_enabled = False

def proc_running(match_str):
    for p in psutil.process_iter(["name", "cmdline"]):
        try:
            cmd = " ".join(p.info.get("cmdline") or [])
            if match_str in (p.info.get("name") or "") or match_str in cmd:
                return True
        except Exception:
            pass
    return False

def get_cpu_temp():
    try:
        with open("/sys/class/thermal/thermal_zone0/temp", "r") as f:
            return f"{int(f.read().strip()) / 1000.0:.1f}°C"
    except Exception:
        return "N/A"

@app.route("/")
def index():
    return render_template("index.html", config=config)

@app.route("/api/status")
def status():
    rig_stat = rig.get_status() if rig_enabled else {"online": False, "freq": 0, "mode": "STOPPED"}
    mem = psutil.virtual_memory()
    return jsonify({
        "callsign": config.get("callsign", "KO4TRB"),
        "active_profile": config.get("active_profile"),
        "rig_enabled": rig_enabled,
        "rig": rig_stat,
        "apps": {
            "direwolf": proc_running("direwolf"),
            "packetsms": proc_running("PacketSMS"),
            "pat": proc_running("pat http"),
            "qsstv": proc_running("qsstv"),
            "fldigi": proc_running("fldigi")
        },
        "cpu": f"{psutil.cpu_percent()}%",
        "ram": f"{mem.percent}%",
        "temp": get_cpu_temp()
    })

@app.route("/api/rig/toggle", methods=["POST"])
def toggle_rig():
    global rig_enabled
    action = (request.json or {}).get("action", "start")
    if action == "start":
        key = config.get("active_profile", "ic7300")
        rig_enabled = True
        ok = rig.connect(config["profiles"][key])
        return jsonify({"ok": ok, "rig_enabled": rig_enabled})
    rig_enabled = False
    with rig.lock:
        rig.disconnect_unlocked()
    return jsonify({"ok": True, "rig_enabled": rig_enabled})

@app.route("/api/profile", methods=["POST"])
def switch_profile():
    key = (request.json or {}).get("profile")
    if key not in config["profiles"]:
        return jsonify({"ok": False}), 400
    config["active_profile"] = key
    save_config(config)
    ok = rig.connect(config["profiles"][key]) if rig_enabled else True
    return jsonify({"ok": ok, "active_profile": key})

@app.route("/api/tune", methods=["POST"])
def tune():
    if not rig_enabled:
        return jsonify({"ok": False}), 400
    data = request.json or {}
    if "freq" in data:
        rig.set_freq(int(data["freq"]))
    if "mode" in data:
        rig.set_mode(data["mode"])
    return jsonify({"ok": True, "rig": rig.get_status()})

@app.route("/api/ptt", methods=["POST"])
def ptt():
    if not rig_enabled:
        return jsonify({"ok": False}), 400
    tx = bool((request.json or {}).get("tx", False))
    return jsonify({"ok": rig.set_ptt(tx), "tx": tx})

@app.route("/api/app", methods=["POST"])
def control_app():
    global rig_enabled
    data = request.json or {}
    app_name = data.get("app")
    action = data.get("action", "start")
    env = os.environ.copy()
    env["DISPLAY"] = ":0"

    if action == "stop":
        targets = {"direwolf": "direwolf", "packetsms": "PacketSMS", "pat": "pat http", "qsstv": "qsstv", "fldigi": "fldigi"}
        if app_name in targets:
            subprocess.run(["pkill", "-f", targets[app_name]])
        return jsonify({"ok": True})

    if config.get("active_profile") == "digirig_lite" and rig_enabled:
        rig_enabled = False
        with rig.lock:
            rig.disconnect_unlocked()

    if app_name == "direwolf":
        subprocess.Popen(["stdbuf", "-oL", "direwolf", "-t", "0", "-c", os.path.expanduser("~/direwolf.conf")], stdout=open("/tmp/direwolf.log", "w"), stderr=subprocess.STDOUT)
    elif app_name == "packetsms":
        ps_dir = os.path.expanduser("~/PacketSMS")
        py_bin = os.path.join(ps_dir, "venv/bin/python")
        if not os.path.exists(py_bin):
            py_bin = "/usr/bin/python3"
        subprocess.Popen([py_bin, os.path.join(ps_dir, "app.py")], cwd=ps_dir, stdout=open("/tmp/packetsms.log", "w"), stderr=subprocess.STDOUT)
    elif app_name == "pat":
        subprocess.Popen(["pat", "http", "--addr=0.0.0.0:8080"], stdout=open("/tmp/pat.log", "w"), stderr=subprocess.STDOUT)
    elif app_name == "qsstv":
        subprocess.Popen(["qsstv"], env=env)
    elif app_name == "fldigi":
        subprocess.Popen(["fldigi"], env=env)
    return jsonify({"ok": True})


@app.route("/api/direwolf/log")
def direwolf_log():
    try:
        with open("/tmp/direwolf.log", "r", errors="replace") as f:
            lines = f.readlines()[-80:]
        return jsonify({"ok": True, "log": "".join(lines)})
    except Exception:
        return jsonify({"ok": False, "log": "Direwolf log not started yet..."})

if __name__ == "__main__":

    app.run(host="0.0.0.0", port=5000)
