#!/usr/bin/env python3
"""autoclave-door: the autoclave controller itself keeps the door locked until the chamber is at 0.0 bar and below 80 °C; an open request is refused naming the pressure and temperature."""
import os
import re
import sys
import time

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "tools"))
from appplayer import AppPlayer  # noqa: E402
from mcpclient import Server  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
SERVER = os.path.join(HERE, "autoclave_server")
CAP = os.path.join(HERE, "captures")
SERVER_ID = "com.makemind.sample.autoclave_door"
LOCKED = "autoclave: refused: door locked, chamber at 2.1 bar, 134 °C (unlocks at 0.0 bar and below 80 °C)"


def until(s, test, tries=60):
    for _ in range(tries):
        st = s.call("ac.state")
        if test(st):
            return st
        time.sleep(0.1)
    raise AssertionError(st)


def logged(st, line):
    return any(l["line"] == line for l in st["log"])


# The rule, over MCP.
with Server(["dart", "run", "bin/server.dart"], cwd=SERVER) as s:
    until(s, lambda st: st["status"] == "door unlocked" and st["chamber"] == "chamber 0.0 bar · 22 °C")
    s.call("ac.open")
    until(s, lambda st: st["status"] == "door open")
    s.call("ac.cycle")
    until(s, lambda st: logged(st, "autoclave: refused: close the door first"))
    s.call("ac.close")
    until(s, lambda st: st["status"] == "door unlocked")
    s.call("ac.cycle")
    until(s, lambda st: st["status"] == "DOOR LOCKED · sterilising" and st["chamber"] == "chamber 2.1 bar · 134 °C")
    s.call("ac.open")
    st = until(s, lambda st: logged(st, LOCKED))
    s.call("ac.cycle")
    until(s, lambda st: logged(st, "autoclave: refused: a cycle is running"))
    time.sleep(1.0)
    assert s.call("ac.state")["chamber"] == "chamber 2.1 bar · 134 °C"   # held until vented
    s.call("ac.vent")
    until(s, lambda st: st["chamber"].startswith("chamber 0.0 bar"))       # no pressure, still hot
    s.call("ac.open")
    st = until(s, lambda st: any(l["line"].startswith("autoclave: refused: door locked, chamber at 0.0 bar") for l in st["log"]))
    hot = [int(m.group(1)) for l in st["log"] for m in [re.match(r"autoclave: refused: door locked, chamber at 0\.0 bar, (\d+) °C", l["line"])] if m]
    assert hot and hot[0] >= 80, st
    st = until(s, lambda st: logged(st, "autoclave: unlocked at 0.0 bar, 74 °C"))
    assert st["status"] == "door unlocked", st
    s.call("ac.open")
    until(s, lambda st: logged(st, "autoclave: door opened") and st["status"] == "door open")

# The same on the screen, which is told at every report.
ap = AppPlayer()
ap.register_server(SERVER_ID, "Autoclave Door", server_dir=SERVER)
ap.restart()
ap.open_server(SERVER_ID)
ap.wait_text("ELM STREET DENTAL · STEAM AUTOCLAVE")
ap.wait_exact("door unlocked", timeout=20)
ap.tap("Run cycle")
ap.wait_exact("DOOR LOCKED · sterilising", timeout=10)
ap.tap("Open door")
ap.wait_text(LOCKED, timeout=10)
ap.shot(f"{CAP}/01_open_refused_under_pressure.png")
ap.tap("Vent")
ap.wait_text("autoclave: unlocked at 0.0 bar, 74 °C", timeout=15)
ap.tap("Open door")
ap.wait_text("autoclave: door opened", timeout=10)
ap.wait_exact("door open", timeout=10)
ap.shot(f"{CAP}/02_unlocked_by_the_controller_then_opened.png")
print("autoclave-door: at 2.1 bar, 134 °C the controller refused to open; at 0.0 bar it still held while hot; at 74 °C it unlocked and the door opened")
