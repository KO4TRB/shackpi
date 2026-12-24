import os
import serial
import threading

class DirectRig:
    def __init__(self):
        self.lock = threading.Lock()
        self.ser = None
        self.hid_fd = None
        self.profile = None

    def connect(self, profile):
        with self.lock:
            self.disconnect_unlocked()
            self.profile = profile
            proto = profile.get("protocol")

            if proto == "cm108":
                return self._connect_cm108_unlocked()

            # Try configured baud first, then common IC-7300 USB CI-V bauds
            bauds = [profile.get("baud", 19200), 115200, 19200, 9600, 38400]
            seen = set()
            for b in bauds:
                if b in seen:
                    continue
                seen.add(b)
                try:
                    s = serial.Serial(
                        port=profile["port"],
                        baudrate=b,
                        timeout=0.25,
                        write_timeout=0.25
                    )
                    s.dtr = False
                    s.rts = False
                    import time; time.sleep(0.2)
                    self.ser = s
                    # Test CI-V frequency query at this baud
                    if self._civ_query_unlocked([0x03]):
                        profile["baud"] = b
                        return True
                    s.close()
                    self.ser = None
                except Exception as e:
                    print(f"[DirectRig] Serial error at {b}: {e}")
                    self.ser = None
            return False

    def _connect_cm108_unlocked(self):
        port = self.profile.get("port", "/dev/rig_digirig_lite")
        try:
            self.hid_fd = os.open(port, os.O_RDWR | os.O_NONBLOCK)
            return True
        except Exception as e:
            print(f"[DirectRig] CM108 hidraw open failed on {port}: {e}")
            self.hid_fd = None
            return False

    def disconnect_unlocked(self):
        if self.ser and self.ser.is_open:
            try:
                self.ser.dtr = False
                self.ser.rts = False
                self.ser.close()
            except Exception:
                pass
        self.ser = None

        if self.hid_fd is not None:
            try:
                os.write(self.hid_fd, bytes([0x00, 0x00, 0x00, 0x08, 0x00]))
                os.close(self.hid_fd)
            except Exception:
                pass
        self.hid_fd = None

    def _civ_query_unlocked(self, cmd_bytes):
        if not self.ser or not self.ser.is_open:
            return None
        rig_addr = int(self.profile.get("civ_addr", "94"), 16)
        frame = bytes([0xFE, 0xFE, rig_addr, 0xE0]) + bytes(cmd_bytes) + bytes([0xFD])
        try:
            self.ser.reset_input_buffer()
            self.ser.write(frame)
            buf = bytearray()
            while True:
                b = self.ser.read(1)
                if not b:
                    break
                buf.extend(b)
                start = buf.find(bytes([0xFE, 0xFE, 0xE0, rig_addr]))
                if start != -1 and buf.endswith(b"\xFD"):
                    return bytes(buf[start:])
            return None
        except Exception:
            return None

    def _civ_cmd(self, cmd_bytes):
        if not self.ser or not self.ser.is_open:
            if self.profile and not self.connect(self.profile):
                return None
        with self.lock:
            res = self._civ_query_unlocked(cmd_bytes)
            if res is None:
                self.disconnect_unlocked()
            return res

    @staticmethod
    def _bcd_to_hz(bcd_bytes):
        digits = ""
        for b in reversed(bcd_bytes):
            digits += f"{(b >> 4) & 0x0F}{b & 0x0F}"
        return int(digits)

    @staticmethod
    def _hz_to_bcd(hz):
        s = f"{int(hz):010d}"
        out = bytearray()
        for i in range(8, -1, -2):
            out.append((int(s[i]) << 4) | int(s[i + 1]))
        return bytes(out)

    def get_status(self):
        if not self.profile:
            return {"online": False, "freq": 0, "mode": "NO PROFILE"}

        proto = self.profile.get("protocol")
        if proto == "cm108":
            online = self.hid_fd is not None or self.connect(self.profile)
            return {"online": online, "freq": 146520000, "mode": "DIGIRIG LITE"}

        resp_f = self._civ_cmd([0x03])
        if not resp_f or len(resp_f) < 11 or resp_f[4] != 0x03:
            return {"online": False, "freq": 0, "mode": "OFFLINE"}

        try:
            freq = self._bcd_to_hz(resp_f[5:10])
        except ValueError:
            freq = 0

        resp_m = self._civ_cmd([0x04])
        mode_map = {
            0x00: "LSB", 0x01: "USB", 0x02: "AM", 0x03: "CW",
            0x04: "RTTY", 0x05: "FM", 0x07: "CW-R", 0x08: "RTTY-R"
        }
        mode = "UNK"
        if resp_m and len(resp_m) >= 7 and resp_m[4] == 0x04:
            mode = mode_map.get(resp_m[5], "UNK")
            resp_d = self._civ_cmd([0x1A, 0x06])
            if resp_d and len(resp_d) >= 8 and resp_d[6] == 0x01:
                mode += "-D"

        return {"online": True, "freq": freq, "mode": mode}

    def set_freq(self, hz):
        if self.profile.get("protocol") != "icom":
            return False
        resp = self._civ_cmd(b"\x05" + self._hz_to_bcd(hz))
        return bool(resp and resp[4] == 0xFB)

    def set_mode(self, mode_str):
        if self.profile.get("protocol") != "icom":
            return False
        m = mode_str.upper()
        data_on = m.endswith("-D") or m == "DATA-U"
        base = "USB" if m == "DATA-U" else m.replace("-D", "")
        codes = {"LSB": 0x00, "USB": 0x01, "AM": 0x02, "CW": 0x03, "RTTY": 0x04, "FM": 0x05}
        if base not in codes:
            return False
        self._civ_cmd([0x06, codes[base], 0x01])
        self._civ_cmd([0x1A, 0x06, 0x01 if data_on else 0x00, 0x01 if data_on else 0x00])
        return True

    def set_ptt(self, tx_on):
        ptt_mode = self.profile.get("ptt_mode")
        if ptt_mode == "cm108":
            if self.hid_fd is None and not self.connect(self.profile):
                return False
            with self.lock:
                try:
                    state = 0x04 if tx_on else 0x00
                    os.write(self.hid_fd, bytes([0x00, 0x00, state, 0x04, 0x00]))
                    return True
                except Exception:
                    self.disconnect_unlocked()
                    return False

        if ptt_mode == "civ":
            resp = self._civ_cmd([0x1C, 0x00, 0x01 if tx_on else 0x00])
            return bool(resp and resp[4] == 0xFB)
        return False
