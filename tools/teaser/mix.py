#!/usr/bin/env python3
"""Mixe musiques, bruitages du montage et bruitages entendus pendant le tournage : mix.py plan.json clips sortie.wav"""
import glob, json, os, subprocess, sys, wave
import numpy as np
SR = 48000
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets")
plan = json.load(open(sys.argv[1])); clips = sys.argv[2]
N = int(plan["length"] * SR)
sfx, mus = np.zeros((N, 2)), np.zeros((N, 2))
cache = {}

def load(path, rate=1.0):
    if (path, rate) not in cache:
        raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-ac", "2", "-ar", str(int(SR / rate)), "-f", "f32le", "-"], capture_output=True, check=True).stdout
        cache[path, rate] = np.frombuffer(raw, np.float32).reshape(-1, 2).astype(float)
    return cache[path, rate]

def braam(pitch):
    """Le grand coup de corne des bandes-annonces."""
    t = np.arange(int(2.8 * SR)) / SR
    x = np.zeros_like(t)
    for f in (55, 55.4, 82.5, 110.3, 27.5):
        for h in range(1, 14):
            x += np.sin(2 * np.pi * f * pitch * h * t + h) / h * np.exp(-h * (0.10 + 0.5 * t / 2.8))
    x *= np.minimum(1, t / 0.03) * np.exp(-t * 1.3) * np.minimum(1, (2.8 - t) / 0.3)
    return np.repeat((np.tanh(x * 0.9) * 0.6)[:, None], 2, 1)

def put(buf, x, t, vol):
    i = int(t * SR); m = min(len(x), N - i)
    if i >= 0 and m > 0: buf[i:i + m] += x[:m] * vol

def find(name):
    for p in (f"{ROOT}/sounds/{name}.ogg", f"{ROOT}/sounds/{name}1.ogg"):
        if os.path.exists(p): return p

for s in plan["sounds"]:
    put(sfx, braam(s["pitch"]) if s["name"] == "@braam" else load(find(s["name"]), s["pitch"]), s["t"], s["vol"])
# Les vrais bruits du jeu, plus bas.
for s in plan["shots"]:
    f = f"{clips}/{s['clip']}.txt"
    if not s["clip"] or not s["clip"].isdigit() or not os.path.exists(f): continue
    for l in open(f):
        i, name = l.split(); u = (int(i) - s["at"]) / 30
        if 0 < u < s["d"] and name != "engine" and find(name): put(sfx, load(find(name)), s["t"] + u, 0.3)
for m in plan["music"]:
    x = load(f"{ROOT}/music/{m['name']}.mp3")[int(m["start"] * SR):][:int((m["end"] - m["t"]) * SR)].copy()
    k = int(0.06 * SR); x[-k:] *= np.linspace(1, 0, k)[:, None]
    put(mus, x, m["t"], m["vol"])
y = np.tanh((mus * 0.8 + sfx * 0.8) * 0.95)
y[-SR // 4:] *= np.linspace(1, 0, SR // 4)[:, None]
print("crête %.2f, moyenne musique %.3f, bruitages %.3f" % (abs(y).max(), mus.std(), sfx.std()))
with wave.open(sys.argv[3], "wb") as w:
    w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR); w.writeframes((y * 32000).astype("<i2").tobytes())
