#!/usr/bin/env python3
"""Écrit le plan de montage de la bande-annonce (plan.json), lu par montage.gd (images) et mix.py (son)."""
import json, sys

shots, texts, sounds, music = [], [], [], []
T = 0.0
W, Y, R, C = "ffffff", "ffe14a", "ff5468", "8ff0ff"

def shot(d, clip=None, at=0, fx="", speed=1.0):
    """Un plan de d secondes ; fx parmi gris, zoom, flash, secousse, noir, barres, haut (cadrage)."""
    global T
    shots.append(dict(t=T, d=d, clip=clip, at=at, fx=fx, speed=speed)); T += d
def text(t, d, s, y, size=30, color=W, style="slam", x=480, align=0):
    texts.append(dict(t=t, d=d, s=s, x=x, y=y, size=size, color=color, style=style, align=align))
def snd(t, name, vol=0.8, pitch=1.0): sounds.append(dict(t=t, name=name, vol=vol, pitch=pitch))
def mus(t, end, name, start=0.0, vol=0.8): music.append(dict(t=t, end=end, name=name, start=start, vol=vol))

# 1. Le ton grave
snd(0.3, "@braam", 0.9)
shot(3.3, "intro-brother", 10, "barres fondu")
text(0.6, 2.7, "DANS UN MONDE\nOÙ TOUT LE MONDE\nPREND L'ASCENSEUR…", 190, 24, W, "type", 60, -1)
snd(T, "@braam", 1.0, 0.89)
shot(2.5, "intro-brother", 110, "barres")
text(T - 2.4, 2.3, "UN HOMME A PRIS\nL'ESCALIER.", 210, 24, Y, "type", 60, -1)
shot(1.9)
text(T - 1.6, 1.6, "(L'ascenseur était en panne.)", 280, 17, "c9cbe0", "fixe"); snd(T - 1.6, "error", 0.5)

# 2. Comédie, 144 à la minute
b = 60 / 144
m0 = T
def hit(d, clip, at, s, color=W, size=40, y=470, fx="flash", sound="boom1", vol=0.55):
    t = T
    shot(d, clip, at, fx + (" bas" if y > 400 else "")); text(t + 0.04, d - 0.04, s, y, size, color)
    if sound: snd(t, sound, vol)
hit(3 * b, "62", 0, "100 ÉTAGES.", Y, 54, 290)
for c, at in (("16", 0), ("29", 30), ("23", 0), ("36", 0)):
    shot(b * 0.75, c, at, "flash"); snd(T - b * 0.75, "click", 0.5)
text(T - 3 * b, 3 * b, "100 MINI-JEUX.", 290, 54, Y); snd(T - 3 * b, "boom2", 0.5)
shot(3 * b); text(T - 3 * b, 3 * b, "0 ASCENSEUR.", 290, 54, R); snd(T - 3 * b, "boom3", 0.6)
shot(3 * b); text(T - 3 * b, 3 * b, "IL SERA…", 290, 40, W)
hit(4 * b, "68", 0, "FOOTBALLEUR.", sound="kick", vol=0.9)
hit(3 * b, "55", 0, "CUISINIER.", sound="pot1", vol=0.9)
hit(3 * b, "67", 0, "JONGLEUR.", sound="swish1", vol=0.9)
hit(4 * b, "66", 38, "GRENOUILLE.", "7dff8a", sound="jump", vol=0.9)
hit(4 * b, "32", 0, "DÉMINEUR.", sound="tick", vol=0.9)
hit(4 * b, "32", 50, "ANCIEN DÉMINEUR.", R, fx="boum gris", sound="bigboom", vol=1.0)
hit(4 * b, "64", 0, "MILLIONNAIRE.", Y, sound="coin", vol=0.9)
hit(4 * b, "64", 50, "FAUCHÉ.", "b8b8c8", fx="gris", sound="lose", vol=0.7)
mus(m0, T, "wood", 0.239, 1.6)

# 3. Pourquoi monte-t-il ?
shot(1.9); text(T - 1.7, 1.7, "MAIS POURQUOI MONTE-T-IL ?", 285, 28, W, "type")
n0 = T
def why(d, clip, at, a, c="", late=1.3):
    t = T
    shot(d, clip, at, "barres fondu")
    text(t + 0.15, d - 0.2, a, 170, 21, W, "type", 50, -1)
    if c: text(t + late, d - late - 0.05, c, 290, 18, Y, "fixe", 50, -1); snd(t + late, "pluck1", 0.6)
why(3.2, "intro-brother", 112, "POUR VENGER SON\nFRÈRE, NOYÉ À L'ÉTAGE\n« GRENOUILLE EXPRESS ».", "(Il a appris à nager.\nUn peu.)", 1.9)
why(3.0, "summit-wishes", 0, "POUR EXAUCER\nTROIS VŒUX.", "(Deux concernent\nle fromage.)")
why(2.6, "intro-cat", 0, "POUR RÉCUPÉRER\nSON CHAT.", "(Le chat va bien.)")
why(3.0, "intro-pizza", 0, "POUR LIVRER\nUNE PIZZA.", "(Il est en retard.)")
mus(n0, T, "neon", 0.0, 1.0)

# 4. Les dieux
shot(1.9); text(T - 1.8, 1.8, "FACE À LUI :\nDES DIEUX TERRIFIANTS", 270, 28, W); snd(T - 1.8, "@braam", 0.9)
g0 = T
def god(clip, at, name, job, sound):
    t = T
    shot(2.25, clip, at, "zoom bas flash"); text(t + 0.05, 2.15, name, 462, 30, Y); text(t + 0.45, 1.75, job, 502, 17, W, "fixe"); snd(t, sound, 0.8)
god("29", 0, "PIF-PAF", "dieu des nez en patate", "hit1")
god("51", 0, "MAMIE TUILE", "déesse des tuiles qui tombent mal", "chip1")
god("74", 0, "BELZÉBOF", "seigneur de la flemme éternelle", "magic")
mus(g0, T, "neon", 11 * 60 / 87 * 2, 1.0)

# 5. L'épique, 143 à la minute
shot(1.5); text(T - 1.4, 1.4, "IL N'A PEUR DE RIEN.", 285, 34, W); snd(T - 1.4, "boom1", 0.7)
k = 60 / 143
f0 = T
def cut(n, *clips):
    for c in clips:
        at = 0
        if isinstance(c, tuple): c, at = c
        shot(n * k, c, at, "flash barres zoom")
def word(s, n=2): text(T, n * k, s, 290, 60, Y)
word("IL SAUTE !"); cut(2, "60")
word("IL TIRE !"); cut(2, "0")
word("IL COGNE !"); cut(2, "56")
cut(1, "28", "42", "9", "19")
word("IL TRIE DES\nCARTES !", 4); cut(4, "31"); shots[-1]["fx"] += " sombre"
cut(1, "72", "50", "45", "5")
cut(1, "97", "91", "25", "77")
cut(0.5, "3", "23", "17", "96", "88", "10", "16", "36")
mus(f0, T, "fight", 0.409, 0.55)

# 6. La chute
snd(T, "lose", 0.9)
shot(3.0, "over-bet", 0, "")
shot(1.6); text(T - 1.3, 1.3, "Bon. On recommence.", 285, 20, W, "fixe"); snd(T - 1.3, "tick", 0.7)

# 7. Le titre
t = T
snd(t, "bigboom", 0.9); snd(t + 0.1, "fanfare", 0.9)
shot(5.4, "summit-glory", 0, "flash")
text(t + 0.1, 5.3, "THE TEMPLE OF\nARCADE GODS", 190, 40, Y, "slam", 50, -1)
text(t + 1.3, 4.1, "100 jeux. 16 destins.\nDes genoux en miettes.", 330, 18, W, "type", 52, -1)
text(t + 3.0, 2.4, "Bientôt sur PC, Mac et téléphone.\nJamais dans un ascenseur.", 420, 15, W, "fixe", 52, -1)
mus(t + 2.2, T, "wood", 0.239, 1.3)

# 8. Après le générique
shot(0.7)
t = T
shot(4.7, "stairs-68", 0, "haut"); [snd(t + 0.467 * i, "step%d" % (i % 3 + 1), 0.8) for i in range(1, 9)]
shot(2.6); text(T - 2.4, 2.4, "Plus que 99 étages.", 262, 22, Y, "fixe"); snd(T - 2.4, "door", 0.8)
text(T - 1.5, 1.5, "Musique : Kevin MacLeod (incompetech.com), CC BY 4.0", 480, 10, "9a9cb8", "fixe")

json.dump(dict(length=T, shots=shots, texts=texts, sounds=sounds, music=music), open(sys.argv[1], "w"), ensure_ascii=False, indent=1)
print("%.1f s, %d plans" % (T, len(shots)))
