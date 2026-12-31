#!/usr/bin/env python3
"""Teste un ou plusieurs jeux dans le vrai Godot.

  tests/run.py snake tetris      jeux choisis
  tests/run.py --all             tous les jeux
  tests/run.py --shots snake     ajoute des images dans tests/out/ (xvfb-run nécessaire)

Un jeu est OK si : le robot gagne sur les 5 seeds ; ne rien faire ne gagne jamais et
ne perd pas avant 3 s ; aucune erreur de script ni gel, y compris avec des touches au hasard.
"""
import argparse, concurrent.futures as cf, os, re, subprocess, sys
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
GODOT = os.environ.get("GODOT", "godot")
SEEDS = [1, 2, 3, 4, 5]
MIN_IDLE = 3.0

def families():
    src = open(f"{ROOT}/core/style_registry.gd").read()
    return re.findall(r'"(\w+)"', re.search(r"FAMILIES := \[(.*?)\]", src)[1])

def play(fam, mode, seed, secs, shots=None):
    cmd = ["nice", "-n", "15", GODOT, "--audio-driver", "Dummy", "--fixed-fps", "60", "--path", ROOT]
    if shots:
        os.makedirs(shots, exist_ok=True)
        cmd = ["xvfb-run", "-a", "-s", "-screen 0 960x580x24"] + cmd + ["--rendering-method", "gl_compatibility"]
    else:
        cmd.append("--headless")
    cmd += ["res://tests/play.tscn", "--", fam, mode, str(seed), str(secs)] + ([shots] if shots else [])
    env = dict(os.environ, OMP_NUM_THREADS="1", LP_NUM_THREADS="2", XDG_DATA_HOME=f"{ROOT}/tests/out/data")
    try:
        p = subprocess.run(cmd, capture_output=True, text=True, errors="replace", timeout=240, env=env)
        out = p.stdout + p.stderr
    except subprocess.TimeoutExpired:
        return dict(mode=mode, seed=seed, res="GEL", t=0.0, errs=[], used=set())
    errs = sorted(set(re.findall(r"(?:SCRIPT |USER )?ERROR: (?!\d+ resources|.*leaked)(.*?\n\s+at: .*)", out)))
    m = re.search(r"^RESULT \S+ \S+ (\w+) ([\d.]+) score=\S+ used=(\S*)", out, re.M)
    if not m:
        return dict(mode=mode, seed=seed, res="PLANTE", t=0.0, errs=errs or [out[-600:]], used=set())
    return dict(mode=mode, seed=seed, res=m[1], t=float(m[2]), errs=errs, used=set(m[3].split(",")) - {""},
                snd={k: int(v) for k, v in re.findall(r"(\w+):(\d+)", (re.search(r"^SOUNDS (.*)", out, re.M) or [0, ""])[1])})

def check(fam, pool, secs):
    has_bot = os.path.exists(f"{ROOT}/tests/bots/{fam}.gd")
    jobs = [pool.submit(play, fam, "bot", s, secs) for s in SEEDS] if has_bot else []
    jobs += [pool.submit(play, fam, "idle", s, min(secs, 120)) for s in SEEDS]
    jobs += [pool.submit(play, fam, "random", s, 60) for s in SEEDS[:3]]
    return fam, has_bot, jobs

JINGLES = {"win", "lose", "life"}
OWN_MUSIC = {"rhythm", "rythmemachine"}  # ils fabriquent leurs sons

def sounds(runs):
    """Sons d'un jeu joué par le robot : {nom: nombre}, nombre par seconde."""
    tot = {}
    runs = [r for r in runs if r["mode"] == "bot" and "snd" in r]
    for r in runs:
        for k, v in r["snd"].items(): tot[k] = tot.get(k, 0) + v
    return tot, sum(tot.values()) / max(1.0, sum(r["t"] for r in runs))

def verdict(fam, has_bot, runs):
    bad = [] if has_bot else ["pas de robot"]
    for r in runs:
        tag = f"{r['mode']}#{r['seed']}"
        if r["res"] in ("GEL", "PLANTE"): bad.append(f"{tag} {r['res']}")
        if r["errs"]: bad.append(f"{tag} erreur: {r['errs'][0]}")
        if r["mode"] == "bot" and r["res"] in ("LOST", "TIMEOUT"): bad.append(f"{tag} {r['res']} à {r['t']} s")
        if r["mode"] == "idle" and r["res"] == "WON": bad.append(f"{tag} gagne sans jouer")
        if r["mode"] == "idle" and r["res"] == "LOST" and r["t"] < MIN_IDLE: bad.append(f"{tag} perd en {r['t']} s")
    snd, rate = sounds(runs)
    if has_bot and fam not in OWN_MUSIC and len(set(snd) - JINGLES) < 2: bad.append(f"presque muet : {snd}")
    if rate > 11.0: bad.append(f"trop de bruits : {rate:.1f} par seconde")
    return bad

if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("games", nargs="*"); ap.add_argument("--all", action="store_true")
    ap.add_argument("--shots", action="store_true"); ap.add_argument("-j", type=int, default=3)
    ap.add_argument("--secs", type=float, default=300); ap.add_argument("--table", help="écrit un tableau markdown")
    ap.add_argument("--sounds", action="store_true", help="liste les bruitages joués par le robot")
    a = ap.parse_args()
    games = families() if a.all else a.games
    if not games: ap.error("donner des jeux ou --all")
    unknown = set(games) - set(families())
    if unknown: ap.error(f"jeux inconnus : {unknown}")
    if not os.path.isdir(f"{ROOT}/.godot/imported"):
        subprocess.run([GODOT, "--headless", "--path", ROOT, "--import"], capture_output=True)
    ko, rows = 0, []
    with cf.ThreadPoolExecutor(a.j) as pool:
        for fam, has_bot, jobs in [check(g, pool, a.secs) for g in games]:
            runs = [j.result() for j in jobs]
            bad = verdict(fam, has_bot, runs)
            bots = [r["t"] for r in runs if r["mode"] == "bot"]; idle = [r["t"] for r in runs if r["mode"] == "idle"]
            keys = ",".join(sorted(set().union(*[r["used"] for r in runs if r["mode"] == "bot"] or [set()])))
            info = f"robot {min(bots):.0f}-{max(bots):.0f} s, " if bots else ""
            print(f"{'KO' if bad else 'OK'} {fam:15} {info}inactif {min(idle):.0f}-{max(idle):.0f} s  touches: {keys}", flush=True)
            for b in bad: print("     - " + b)
            if a.sounds:
                snd, rate = sounds(runs)
                print(f"     sons {rate:.1f}/s : " + " ".join(f"{k}:{v}" for k, v in sorted(snd.items(), key=lambda x: -x[1])))
            ko += bool(bad); rows.append((fam, bad, bots, keys))
            if a.shots:
                play(fam, "bot" if has_bot else "random", 1, a.secs, f"{ROOT}/tests/out/{fam}")
    print(f"{len(games) - ko}/{len(games)} jeux OK")
    if a.table:
        with open(a.table, "w") as f:
            f.write("# État des jeux\n\nGénéré par `tests/run.py --all --table tests/STATUS.md`.\n\n| Jeu | État | Durée d'une victoire du robot | Touches utilisées |\n|---|---|---|---|\n")
            for fam, bad, bots, keys in rows:
                f.write(f"| {fam} | {'❌ ' + bad[0].splitlines()[0] if bad else '✅'} | {f'{min(bots):.0f}-{max(bots):.0f} s' if bots else '-'} | {keys} |\n")
    sys.exit(ko > 0)
