"""Convertit les bruitages : tools/sounds.py <dossier des packs> <autre dossier> assets/sounds
Mono, silence de début retiré, volume égalisé. Les listes sans nom de fichier sont des bruits fabriqués.
Les packs à télécharger sont listés dans assets/sounds/SOURCE.md."""
import subprocess,sys,math,array,random,os,glob
R=44100; SRC,ART,OUT=sys.argv[1:4]; random.seed(3)
allf={}
for root in (SRC,ART):
    for d,_,fs in os.walk(root):
        for f in fs:
            if f.endswith(('.ogg','.mp3','.wav')): allf.setdefault(f,os.path.join(d,f))
def load(f):
    raw=subprocess.run(["ffmpeg","-loglevel","error","-i",allf[f],"-ac","1","-ar",str(R),"-f","f32le","-"],capture_output=True,check=True).stdout
    return list(array.array('f',raw[:len(raw)//4*4]))
def synth(f0,f1,dur,noise,smooth,decay=2.0,att=0.004):
    n=int(R*dur); out=[]; ph=0; z=0
    for i in range(n):
        k=i/n; ph+=(f0*(f1/f0)**k)/R
        z+=(random.uniform(-1,1)-z)*(smooth*(1-0.7*k))
        v=math.sin(ph*math.tau)*(1-noise)+z*noise*1.6
        out.append(v*min(1,i/(att*R))*(1-k)**decay)
    return out
M={ # nom : fichiers, volume visé (dB efficace, fenêtre 50 ms)
"jump":(["sfx_jump.ogg"],-20),"jump_high":(["sfx_jump-high.ogg"],-20),"coin":(["sfx_coin.ogg"],-20),"gem":(["sfx_gem.ogg"],-20),
"bump":(["sfx_bump.ogg"],-17),"hurt":(["sfx_hurt.ogg"],-16),"throw":(["sfx_throw.ogg"],-21),"magic":(["sfx_magic.ogg"],-21),"vanish":(["sfx_disappear.ogg"],-19),
"laser":(["laserRetro_000.ogg","laserSmall_000.ogg","laserSmall_003.ogg"],-24),"zap":(["laserRetro_002.ogg"],-25),"big_laser":(["laserLarge_000.ogg"],-18),
"boom":(["explosionCrunch_000.ogg","lowFrequency_explosion_001.ogg","explosionCrunch_002.ogg"],-14),"bigboom":(["explosionCrunch_004.ogg"],-12),
"metal":(["impactMetal_000.ogg","impactMetal_002.ogg","impactMetal_004.ogg"],-17),"slime":(["slime_000.ogg"],-20),
"click":(["click_001.ogg"],-20),"tap":(["tap-a.ogg"],-19),"switch":(["switch_002.ogg"],-20),"select":(["sfx_select.ogg"],-23),
"error":(["error_006.ogg"],-17),"ok":(["confirmation_001.ogg"],-19),"back":(["back_001.ogg"],-20),"drop":(["drop_002.ogg","drop_003.ogg"],-19),
"pluck":(["pluck_001.ogg","pluck_002.ogg"],-20),"tick":(["tick_001.ogg"],-22),"glass":(["glass_001.ogg"],-20),
"card":(["card-slide-1.ogg","card-slide-2.ogg","card-slide-3.ogg"],-19),"card_place":(["card-place-1.ogg","card-place-2.ogg"],-18),
"chip":(["chips-collide-1.ogg","chips-collide-2.ogg"],-19),"dice":(["dice-throw-1.ogg"],-17),
"slice":(["knifeSlice.ogg","knifeSlice2.ogg"],-18),"chop":(["chop.ogg"],-16),"door":(["doorOpen_1.ogg"],-18),"cloth":(["cloth1.ogg","cloth2.ogg"],-19),"pot":(["metalPot1.ogg","metalPot2.ogg"],-18),
"step":(["footstep00.ogg","footstep01.ogg","footstep02.ogg"],-22),"power":(["phaserUp4.mp3"],-19),"teleport":(["phaserUp6.mp3"],-19),"down":(["sfx_shieldDown.ogg"],-19),
"win":(["jingles_NES12.ogg"],-17),"lose":(["jingles_NES11.ogg"],-17),"life":(["jingles_NES09.ogg"],-17),"fanfare":(["jingles_STEEL02.ogg"],-15),
"gun":([synth(190,60,.16,.85,.75,3.5,.001),synth(170,55,.18,.85,.65,3.5,.001)],-20),
"hit":([synth(210,65,.13,.45,.4,2.2,.001),synth(180,55,.15,.5,.35,2.2,.001)],-15),
"kick":([synth(240,70,.12,.15,.3,2.0,.001)],-15),
"swish":([synth(900,300,.14,1.0,.35,1.5,.04),synth(900,300,.17,1.0,.28,1.5,.05)],-24),
"splash":([synth(500,120,.45,1.0,.5,2.0,.02)],-19),
"flap":([synth(300,520,.1,.75,.2,1.4,.02)],-20),
"skid":([synth(1300,1000,.22,.7,.8,1.2,.02)],-25),
}
os.makedirs(OUT,exist_ok=True); tot=0
miss=[f for v in M.values() for f in v[0] if isinstance(f,str) and f not in allf]
if miss: sys.exit("absents : "+" ".join(miss)+"\n"+" ".join(sorted(k for k in allf if any(m[:5].lower()==k[:5].lower() for m in miss))))
for name,(fs,db) in M.items():
    for j,f in enumerate(fs):
        x=load(f) if isinstance(f,str) else f
        pk=max(map(abs,x)); a=next(i for i,v in enumerate(x) if abs(v)>pk*.02); b=max(i for i,v in enumerate(x) if abs(v)>pk*.01)
        x=x[max(0,a-40):b+1]; w=int(R*.05)
        rms=max(math.sqrt(sum(v*v for v in x[i:i+w])/w) for i in range(0,max(1,len(x)-w//2),w//2))
        g=min(10**(db/20)/rms, .9/max(map(abs,x))); 
        n=len(x); fo=min(400,n//4); x=[v*g*min(1,(n-i)/fo) for i,v in enumerate(x)]
        x+= [0.0]*int(R*.02)
        out=f"{OUT}/{name}{j+1 if len(fs)>1 else ''}.ogg"
        subprocess.run(["ffmpeg","-y","-loglevel","error","-f","f32le","-ar",str(R),"-ac","1","-i","-","-map_metadata","-1","-c:a","libvorbis","-q:a","3",out],input=array.array('f',x).tobytes(),check=True)
        tot+=os.path.getsize(out)
        got=20*math.log10(max(rms*g,1e-9))
        if abs(got-db)>1.5: print(name,j+1,f"visé {db} obtenu {got:.1f}")
print(len(os.listdir(OUT)),"fichiers",tot//1024,"Ko")
