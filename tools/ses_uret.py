"""Tüm ses efektlerini ve müzikleri sentezler (numpy -> ffmpeg -> ogg)."""
import numpy as np, subprocess, os
K = os.path.join(os.path.dirname(__file__), '..', 'assets', 'audio'); R = 44100
rng = np.random.default_rng(3)
T = lambda s: np.arange(int(R*s))/R
def lp(x, fc):
    f = np.fft.rfftfreq(len(x), 1/R); return np.fft.irfft(np.fft.rfft(x)/(1+(f/fc)**2)**1.0, len(x))
def hp(x, fc): return x-lp(x, fc)
def nz(s): return rng.standard_normal(int(R*s))
def out(name, x, peak=.9, fade=True):
    x = x/np.max(np.abs(x))*peak
    if fade: n = min(900, len(x)//4); x[-n:] *= np.linspace(1,0,n)
    p = subprocess.run(['ffmpeg','-y','-loglevel','error','-f','s16le','-ar',str(R),'-ac','1','-i','-','-c:a','libvorbis','-q:a','4',f'{K}/{name}.ogg'], input=(x*32000).astype('<i2').tobytes(), check=True)
t = T(.32); out('shot', np.tanh(3*(lp(nz(.32),5200)*np.exp(-t*30)+np.sin(2*np.pi*(150*t-160*t*t))*np.exp(-t*22)*.9+hp(nz(.32),2500)*np.exp(-t*120))), .7)
t = T(.9); out('rocket', lp(nz(.9),1800)*(np.exp(-t*4)+.4*np.exp(-((t-.05)/.05)**2)*3)+np.sin(2*np.pi*90*t)*np.exp(-t*8), .8)
def boom(s, d, fc, sub):
    t = T(s); x = lp(nz(s), fc)*np.exp(-t*d*1.6)*2.2+lp(nz(s), 130)*np.exp(-t*d)*6+np.sin(2*np.pi*sub*(1-np.exp(-t*3))/3*3)*np.exp(-t*d*1.2)*1.2
    return np.tanh(1.7*x*np.minimum(1,t*300))
out('boom_small', boom(2.2,2.0,1500,55)); out('boom_medium', boom(4.5,.95,1000,42)); out('boom_big', boom(8.0,.5,750,34), .98)
t = T(4.); f = 420+230*np.sin(2*np.pi*t/4-np.pi/2); ph = 2*np.pi*np.cumsum(f)/R; out('siren', lp(np.sign(np.sin(ph))*.5+np.sin(ph),1600), .5, False)
t = T(.09); out('click', np.sin(2*np.pi*900*t)*np.exp(-t*60)+.5*np.sin(2*np.pi*1500*t)*np.exp(-t*90), .5)
t = T(.6); out('buy', sum(np.where(t>o, np.sin(2*np.pi*f*(t-o))*np.exp(-np.maximum(t-o,0)*9), 0) for f,o in ((988,0),(1319,.09),(1976,.18))), .5)
t = T(.28); out('deny', np.sign(np.sin(2*np.pi*130*t))*np.exp(-t*9), .3)
t = T(.08); out('hit', hp(nz(.08),1500)*np.exp(-t*70)+np.sin(2*np.pi*1800*t)*np.exp(-t*60), .5)
t = T(.25); out('hurt', lp(nz(.25),500)*np.exp(-t*18)+np.sin(2*np.pi*(120*t-100*t*t))*np.exp(-t*14), .7)
x = np.zeros(R*2)
for p in rng.random(26)*1.95: i = int(p*R); q = T(.006); x[i:i+len(q)] += hp(rng.standard_normal(len(q)),1500)[:len(x)-i]*np.exp(-q*700)
out('geiger', x, .6, False)
t = T(5.); out('jet', lp(nz(5),700)*np.exp(-((t-2.6)/1.3)**2)+.3*np.sin(2*np.pi*np.cumsum(190-22*t)/R)*np.exp(-((t-2.6)/1.1)**2), .8)
t = T(6.); out('launch', lp(nz(6),420)*np.minimum(1,t*2)*np.exp(-t*.3)+lp(nz(6),90)*4*np.exp(-t*.35), .9)
t = T(2.2); out('door', lp(nz(2.2),300)*.6*(1+np.sign(np.sin(2*np.pi*9*t)))*(t<1.9)+np.sin(2*np.pi*58*t)*(t>1.9)*np.exp(-np.maximum(t-1.9,0)*18)*4, .7)
# Müzik: akor + bas + davul dizisi, sonu başına kusursuz bağlanır
def song(name, bpm, chords, mel, drums, bars_len=4, peak=.55):
    b = 60/bpm; n = int(R*b*bars_len*len(chords)); x = np.zeros(n)
    hz = lambda m: 440*2**((m-69)/12)
    def add(at, sig): i = int(at*R); idx = (i+np.arange(len(sig)))%n; np.add.at(x, idx, sig)
    def brass(m, d, v): t = T(d); e = np.minimum(1,t*18)*np.minimum(1,(d-t)*9); s = sum(np.sin(2*np.pi*hz(m)*k*t+.12*np.sin(2*np.pi*5*t))/k**1.35 for k in range(1,8)); return s*e*v
    for i, ch in enumerate(chords):
        o = i*b*bars_len
        for m in ch: add(o, brass(m, b*bars_len*.98, .10))
        for q in range(bars_len*2): t = T(b*.42); add(o+q*b/2, np.tanh(2*np.sin(2*np.pi*hz(ch[0]-12)*t))*np.exp(-t*5)*.28)
        for q in range(bars_len):
            t = T(.35)
            if drums: add(o+q*b, np.sin(2*np.pi*(48*t+9*(1-np.exp(-t*28))))*np.exp(-t*11)*.75)
            for r in ((0,.5,.75) if q%2 else (.5,)):
                t = T(.13); add(o+(q+r)*b, hp(nz(.13),900)[:len(t)]*np.exp(-t*34)*(.13 if q%2 else .05))
    for at, d, m in mel: add(at*b, brass(m, d*b, .2))
    out(name, np.tanh(x*1.15), peak, False)
ch = [(50,57,62,65),(46,53,58,62),(53,57,60,65),(48,55,60,64)]
mel = [(0,1.5,74),(1.5,.5,72),(2,2,69),(4,1.5,70),(5.5,.5,69),(6,2,65),(8,1.5,72),(9.5,.5,74),(10,2,77),(12,1,76),(13,1,72),(14,2,67),
 (16,1.5,74),(17.5,.5,72),(18,2,69),(20,1,70),(21,1,74),(22,2,77),(24,1.5,81),(25.5,.5,79),(26,2,77),(28,1,76),(29,1,79),(30,2,76)]
song('music_menu', 104, ch*2, mel, True)
song('music_battle', 126, [(50,57,62),(50,57,62),(46,53,58),(48,55,60)]*2, [(0,.5,62),(1.5,.5,62),(3,.5,65),(8,.5,65),(9.5,.5,62),(12,1,60),(16,.5,69),(17.5,.5,67),(24,.5,65),(28,1,64),(30,1,60)], True, 4, .45)
song('music_victory', 118, [(53,57,60,65),(58,62,65,70),(60,64,67,72),(53,57,60,65)], [(0,.5,72),(.5,.5,72),(1,.5,72),(1.5,1.5,77),(4,1,74),(5,1,77),(6,2,82),(8,1,79),(9,1,76),(10,2,84),(12,3.5,81)], True)
# Kayma sürtünmesi ve başarım melodisi
t = T(.75); out('slide', hp(lp(nz(.75),2600),350)*np.minimum(1,t*30)*np.exp(-t*3.2)*(1+.35*np.sin(2*np.pi*31*t)), .55)
t = T(1.7); out('achieve', sum(np.where(t>o, (np.sin(2*np.pi*f*(t-o))+.35*np.sin(4*np.pi*f*(t-o))+.12*np.sin(6*np.pi*f*(t-o)))*np.exp(-np.maximum(t-o,0)*d), 0) for f,o,d in ((784,0,7),(988,.1,7),(1175,.2,6),(1568,.32,3),(1976,.32,3.5),(2349,.45,4)))+.05*hp(nz(1.7),6000)*np.where(t>.32,np.exp(-(t-.32)*4),0), .55)
