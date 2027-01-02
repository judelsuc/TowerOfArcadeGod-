#!/usr/bin/env python3
"""Joue beaucoup de variations d'un jeu : sweep.py <famille> [nombre=100] [en parallèle=4]
Le robot doit gagner presque partout, l'immobile ne jamais gagner. Affiche les variations perdues avec leurs règles à revoir."""
import concurrent.futures as cf, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import run
fam = sys.argv[1]; n = int(sys.argv[2]) if len(sys.argv) > 2 else 100; par = int(sys.argv[3]) if len(sys.argv) > 3 else 4
step = max(1, 100 // n)
with cf.ThreadPoolExecutor(par) as ex:
    rs = list(ex.map(lambda a: run.play(fam, a[1], a[0], 200), [(s, m) for s in range(0, n * step, step) for m in ("bot", "idle")]))
bots = [r for r in rs if r["mode"] == "bot"]; idle = [r for r in rs if r["mode"] == "idle"]
t = sorted(r["t"] for r in bots if r["res"] == "WON")
print(f"{fam}: robot {len(t)}/{len(bots)} ({t[0] if t else 0:.0f}-{t[-1] if t else 0:.0f} s, médiane {t[len(t)//2] if t else 0:.0f})")
print(" robot ne gagne pas :", [(r["seed"], r["res"], r["t"]) for r in bots if r["res"] != "WON"])
print(" immobile gagne :", [r["seed"] for r in idle if r["res"] == "WON"], " perd avant 3 s :", [r["seed"] for r in idle if r["res"] == "LOST" and r["t"] < 3])
print(" erreurs :", sorted({e for r in rs for e in r["errs"]})[:5])
