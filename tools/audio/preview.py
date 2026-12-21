# Usage: python tools/audio/preview.py  (run inside a folder that has out/ with the generated WAVs)
# Preview: rev 1000 -> 8000 rpm on throttle in 4 s, then coast down to 1500 in 4 s,
# mixed the way the game does it (two nearest loops, pitch-shifted, crossfaded).
import numpy as np, wave, struct
SR=44100
def load(p):
    w=wave.open(p); x=np.frombuffer(w.readframes(w.getnframes()),'<i2')/32767.0; return x
loops={(r,on):load(f"out/engine_{'on' if on else 'off'}_{r}.wav") for r in range(1000,9000,1000) for on in (True,False)}
pos={k:0.0 for k in loops}
T=9.0; N=int(T*SR); out=np.zeros(N)
blk=256
for b in range(0,N,blk):
    t=b/SR
    if t<0.5: rpm=1000; thr=0.0
    elif t<4.5: rpm=1000+7000*((t-0.5)/4.0)**0.8; thr=1.0
    else: rpm=8000-6500*min(1,(t-4.5)/4.0); thr=0.0
    lo=int(np.clip(rpm//1000*1000,1000,7000)); hi=lo+1000; f=np.clip((rpm-lo)/1000,0,1)
    for (r,on),x in loops.items():
        w=(1-f if r==lo else (f if r==hi else 0))*(thr if on else 1-thr)
        if w<=0: 
            continue
        pitch=rpm/r
        idx=(pos[(r,on)]+np.arange(blk)*pitch)%len(x)
        i0=idx.astype(int); fr=idx-i0
        seg=x[i0]*(1-fr)+x[(i0+1)%len(x)]*fr
        out[b:b+blk]+=w*seg[:min(blk,N-b)]
    for k in pos:
        pos[k]=(pos[k]+blk*rpm/k[0])%len(loops[k])
out/=np.max(np.abs(out))*1.05
w=wave.open("engine_preview.wav","wb"); w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes((out*32767).astype('<i2').tobytes()); w.close()
print("ok")
