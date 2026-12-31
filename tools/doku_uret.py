"""Oyunun tüm doku ve arayüz görsellerini matematikle üretir (numpy + Pillow)."""
import numpy as np, math, os
from PIL import Image, ImageDraw, ImageFont, ImageFilter
K = os.path.join(os.path.dirname(__file__), '..', 'assets'); N = 512
rng = np.random.default_rng(7)

def fbm(beta=1.8, lo=0, hi=1e9):
    f = np.hypot(*np.meshgrid(np.fft.fftfreq(N)*N, np.fft.fftfreq(N)*N)); f[0,0] = 1
    a = f**(-beta/2) * ((f >= lo) & (f <= hi)); a[0,0] = 0
    x = np.fft.ifft2(np.fft.fft2(rng.standard_normal((N,N)))*a).real
    lo_, hi_ = np.percentile(x, [1, 99]); return np.clip((x-lo_)/(hi_-lo_), 0, 1)

def worley(n):
    p = rng.random((n,2))*N; y, x = np.mgrid[0:N,0:N]
    d1 = np.full((N,N), 1e9); d2 = d1.copy()
    for a, b in p:
        dx = np.abs(x-a); dy = np.abs(y-b); d = np.hypot(np.minimum(dx,N-dx), np.minimum(dy,N-dy))
        d2 = np.where(d < d1, d1, np.minimum(d2, d)); d1 = np.minimum(d1, d)
    return d1, d2

def save(name, rgb, h=None, strength=2.0):
    Image.fromarray((np.clip(rgb,0,1)*255).astype('uint8')).save(f'{K}/textures/{name}.png')
    if h is not None:
        gx = (np.roll(h,-1,1)-np.roll(h,1,1))*strength; gy = (np.roll(h,-1,0)-np.roll(h,1,0))*strength
        n = np.dstack([-gx, gy, np.ones_like(h)]); n /= np.linalg.norm(n, axis=2, keepdims=True)
        Image.fromarray(((n*.5+.5)*255).astype('uint8')).save(f'{K}/textures/{name}_n.png')

def col(v, a, b): v = v[...,None]; return np.array(a)*(1-v)+np.array(b)*v
yy, xx = np.mgrid[0:N,0:N]

# Beton: lekeler, gözenekler ve ince çatlaklar
big, fine = fbm(2.6), fbm(.9); d1, d2 = worley(9); crack = np.clip(1-(d2-d1+fbm(2)*14-7)/2.0, 0, 1)*(fbm(2.4) > .55)
pores = (fbm(.2, 40) > .93)*1.
save('concrete', col(big*.65+fine*.35, (.60,.59,.57), (.84,.83,.80))*(1-.35*crack-.14*pores)[...,None], fine*.8-crack*1.2-pores*.7, 1.6)
# Sıva
s = fbm(2.2)*.6+fbm(.8)*.4
save('plaster', col(s, (.70,.68,.64), (.97,.95,.91)), fbm(.7), 1.0)
# Tuğla
bw, bh = 64, 32; row = yy//bh; bx = (xx+(row%2)*32) % N
mort = np.minimum.reduce([bx%bw, bw-1-bx%bw, yy%bh, bh-1-yy%bh]); m = np.clip((mort-1)/2.5, 0, 1)
tone = rng.random((N//bh, N//bw))[row, bx//bw]
save('brick', col(m, (.55,.52,.48), (1,1,1))*np.where(m[...,None] > .3, col(tone*.7+fbm(1)*.3, (.48,.24,.18), (.72,.40,.30)), 1), m+fbm(1)*.4, 2.2)
# Asfalt
g = rng.random((N,N)); g = np.array(Image.fromarray((g*255).astype('uint8')).filter(ImageFilter.GaussianBlur(.8)))/255.
g = (g-g.mean())/g.std()*.13+.5; d1, d2 = worley(7); ck = np.clip(1-(d2-d1+fbm(2)*20-10)/2.2, 0, 1)*(fbm(2.4) > .5)
save('asphalt', col(np.clip(g*.6+fbm(2.4)*.4,0,1), (.20,.20,.21), (.42,.41,.40))*(1-.5*ck)[...,None], g*1.6-ck*1.5, 1.6)
# Toprak + çim
d1, _ = worley(260); st = np.clip(1-d1/8, 0, 1)*(fbm(2) > .5)
save('dirt', col(fbm(2)*.6+fbm(.9)*.4, (.38,.27,.18), (.66,.51,.36))*(1+.22*st)[...,None], fbm(1.3)+st*.9, 2.2)
gr = fbm(1.0); im = Image.new('L', (N,N), 90); d = ImageDraw.Draw(im)
for _ in range(9000):
    x, y = rng.random(2)*N; a = rng.normal(-math.pi/2, .6); l = rng.uniform(6,15); c = int(rng.uniform(60,255))
    for ox in (-N,0,N):
        for oy in (-N,0,N):
            if -20 < x+ox < N+20 and -20 < y+oy < N+20: d.line([x+ox,y+oy,x+ox+math.cos(a)*l,y+oy+math.sin(a)*l], fill=c, width=2)
b = np.array(im)/255.
save('grass', col(b*.7+gr*.3, (.16,.24,.09), (.50,.60,.25)), b, 1.5)
# Boyalı metal
scr = fbm(1.4)*.5+fbm(.7)*.5; worn = np.clip((fbm(2.2)-.80)*8, 0, 1)
save('metal', col(scr, (.80,.80,.80), (1,1,1))*(1-.28*worn)[...,None], fbm(.8)*.25-worn*.5, .9)
# Ahşap kasa
pl = yy//64; grain = np.array(Image.fromarray((rng.random((N,N))*255).astype('uint8')).resize((N,N)))/255.
grain = np.real(np.fft.ifft2(np.fft.fft2(grain)*np.exp(-(np.fft.fftfreq(N)[None,:]*N/6)**2)*np.exp(-(np.fft.fftfreq(N)[:,None]*N/90)**2)))
grain = np.clip((grain-grain.min())/(np.ptp(grain)),0,1); gap = np.clip(np.minimum(yy%64, 63-yy%64)/3, 0, 1)
save('wood', col(grain, (.42,.29,.17), (.80,.61,.40))*(.82+.2*rng.random(8)[pl])[...,None]*(.3+.7*gap)[...,None], grain*.6+gap, 1.6)
# Çuval bezi
w = (np.sin(xx*2*np.pi/8)*np.sin(yy*2*np.pi/8)*.5+.5)
save('burlap', col(w*.4+fbm(1.8)*.6, (.62,.52,.37), (.93,.83,.63)), w, 1.2)
# Kamuflaj: üst üste binen gürültü eşikleri (piksel desenli)
def camo(name, c):
    px = lambda t: np.kron(t[::8,::8], np.ones((8,8)))
    o = np.ones((N,N,3))*np.array(c[0])
    for k, th in ((1,.52),(2,.60),(3,.70)): o = np.where((px(fbm(2.7, 2))>th)[...,None], np.array(c[k]), o)
    save(name, o*(.9+.14*w)[...,None], w, .8)
camo('camo_green', [(.47,.49,.31),(.29,.36,.20),(.40,.31,.20),(.14,.16,.11)])
camo('camo_desert', [(.80,.70,.52),(.65,.53,.37),(.88,.81,.66),(.46,.37,.26)])
# İkaz şeridi
hz = ((xx+yy)//64 % 2)
save('hazard', col(hz*1., (.07,.07,.07), (1,.76,.05)))
# Duman/patlama gürültüsü
save('noise', np.dstack([fbm(2.2), fbm(1.8, 3), fbm(2.6)]))

# ---- Şeffaf çıkartmalar ----
S = 512
def trefoil(d, cx, cy, r, c):
    for k in range(3): a = -120+120*k; d.pieslice([cx-r,cy-r,cx+r,cy+r], a, a+60, fill=c)
def rad(name, tri):
    im = Image.new('RGBA', (S*2,S*2), (255,196,0,0)); d = ImageDraw.Draw(im); Y=(255,200,10,255); B=(18,18,18,255); c=S
    if tri:
        d.polygon([(c,60),(S*2-60,S*2-110),(60,S*2-110)], fill=B); d.polygon([(c,150),(S*2-135,S*2-155),(135,S*2-155)], fill=Y); cy, r = 640, 215
    else:
        d.ellipse([20,20,S*2-20,S*2-20], fill=B); d.ellipse([75,75,S*2-75,S*2-75], fill=Y); cy, r = c, 370
    trefoil(d, c, cy, r, B); q=r*.27; d.ellipse([c-q,cy-q,c+q,cy+q], fill=Y); q=r*.18; d.ellipse([c-q,cy-q,c+q,cy+q], fill=B)
    im.resize((S//2,S//2), Image.LANCZOS).save(f'{K}/textures/{name}.png')
rad('rad_round', 0); rad('rad_tri', 1)

def face(name, kind):
    im = Image.new('RGBA', (S,S), (30,22,18,0)); d = ImageDraw.Draw(im); B=(28,22,20,255)
    if kind == 'shades':
        d.rounded_rectangle([60,150,238,262], 42, fill=(12,12,14,255)); d.rounded_rectangle([274,150,452,262], 42, fill=(12,12,14,255)); d.rectangle([225,168,287,190], fill=(12,12,14,255))
        d.polygon([(90,170),(150,170),(110,235),(84,215)], fill=(90,100,115,255)); d.arc([190,350,322,440], 200, 340, fill=B, width=15)
    else:
        for x in (165,347):
            d.ellipse([x-27,150,x+27,250], fill=B); d.ellipse([x-6,166,x+12,192], fill=(255,255,255,255))
        if kind == 'smile': d.arc([150,215,362,400], 25, 155, fill=B, width=17)
        if kind == 'grin':
            d.pieslice([145,230,367,430], 0, 180, fill=B); d.rectangle([172,332,340,358], fill=(255,255,255,255))
            d.line([120,118,205,135], fill=B, width=17); d.line([392,118,307,135], fill=B, width=17)
        if kind == 'angry':
            d.line([110,110,212,148], fill=B, width=20); d.line([402,110,300,148], fill=B, width=20); d.arc([185,335,327,430], 200, 340, fill=B, width=17)
    im.resize((256,256), Image.LANCZOS).save(f'{K}/textures/face_{name}.png')
for k in ('smile','grin','angry','shades'): face(k, k)

def soft(name, fn):
    y, x = (np.mgrid[0:256,0:256]-127.5)/127.5; a = np.clip(fn(x,y),0,1)
    Image.fromarray((np.dstack([np.ones((256,256,3)), a])*255).astype('uint8')).save(f'{K}/textures/{name}.png')
nz = np.array(Image.fromarray((fbm(2.4)*255).astype('uint8')).resize((256,256)))/255.
soft('glow', lambda x,y: np.clip(1-np.hypot(x,y),0,1)**2.2)
soft('smoke', lambda x,y: np.clip(1-np.hypot(x,y),0,1)**.9*np.clip(nz*1.7-.25,0,1)*1.3)
soft('flash', lambda x,y: np.clip(1-np.hypot(x,y),0,1)**1.4*(.45+.9*np.abs(np.cos(np.arctan2(y,x)*3.5))**5))
im = Image.new('RGBA', (512,512), (150,170,80,0)); d = ImageDraw.Draw(im)
for i in range(46):
    x = rng.uniform(70,442); h = rng.uniform(190,470); t = x+rng.normal(0,75); q = rng.uniform(5,10); s = rng.uniform(.65,1.1)
    c = (int(140*s),int(158*s),int(66*s),255); mx=(x*2+t)/3; d.polygon([(x-q,512),(x+q,512),(mx+q*.7,512-h*.55),(t,512-h),(mx-q*.7,512-h*.55)], fill=c)
im.resize((256,256), Image.LANCZOS).save(f'{K}/textures/tuft.png')

# ---- Logo ve simgeler ----
F = lambda s: ImageFont.truetype(f'{K}/fonts/FiraSansCondensed-Black.ttf', s)
W, H = 1500, 900; im = Image.new('RGBA', (W,H), (0,0,0,0))
def big_text(t, y, size, cx):
    f = F(size); l = Image.new('L', (W,H), 0); ImageDraw.Draw(l).text((cx,y), t, font=f, fill=255, anchor='mm'); return l
def grow(l, r): return Image.fromarray(((np.array(l.filter(ImageFilter.GaussianBlur(r/2)))>14)*255).astype('uint8')).filter(ImageFilter.GaussianBlur(1.2))
l1, l2 = big_text('NÜKLEER', 235, 330, 730), big_text('SAVAŞI', 525, 330, 640)
tx = Image.fromarray(np.maximum(np.array(l1), np.array(l2)))
def fill(m, c, off=(0,0)):
    global im
    la = Image.new('RGBA', (W,H), (0,0,0,0)); la.paste(Image.new('RGBA',(W,H),c), off, m); im = Image.alpha_composite(im, la)
# radyasyon rozeti
rb = Image.new('L',(W,H),0); ImageDraw.Draw(rb).ellipse([1135,400,1425,690], fill=255)
sil = Image.fromarray(np.maximum(np.array(tx), np.array(rb)))
o = grow(sil, 46); i_ = grow(sil, 30)
fill(o.filter(ImageFilter.GaussianBlur(14)), (40,15,0,150), (0,22)); fill(o, (255,186,48,255), (0,8)); fill(i_, (66,32,16,255), (0,8))
for k in range(18, 0, -1): fill(tx, (176,84,8,255), (0,k))
gy = np.linspace(0,1,H)[:,None]
ga = np.zeros((H,W,4), 'uint8')
for y in range(H):
    t = ((y-110)%290)/250.; t = min(max(t,0),1); c = np.array((255,232,96))*(1-t)+np.array((255,146,18))*t; ga[y,:,:3] = c; ga[y,:,3] = 255
la = Image.new('RGBA',(W,H),(0,0,0,0)); la.paste(Image.fromarray(ga), (0,0), tx); im = Image.alpha_composite(im, la)
hi = Image.fromarray(np.clip(np.array(tx).astype(int)-np.roll(np.array(tx),6,0),0,255).astype('uint8')); fill(hi, (255,250,205,230))
d = ImageDraw.Draw(im); d.ellipse([1150,415,1410,675], fill=(255,196,20,255)); trefoil(d,1280,545,108,(45,24,12,255))
d.ellipse([1253,518,1307,572], fill=(255,196,20,255)); d.ellipse([1263,528,1297,562], fill=(45,24,12,255))
rib = [(330,722),(1170,722),(1138,775),(1170,832),(330,832),(362,775)]
d.polygon([(a+(8 if a>750 else -8),b+(8 if b>775 else -8)) for a,b in rib], fill=(255,170,40,255)); d.polygon(rib, fill=(62,32,18,255))
d.text((750,778), 'NUKES & BATTLES', font=F(82), fill=(255,226,160,255), anchor='mm')
im.crop(im.getbbox()).save(f'{K}/ui/logo.png')

def icon(name, svg):
    open(f'{K}/ui/{name}.svg','w').write(f'<svg xmlns="http://www.w3.org/2000/svg" width="96" height="96" viewBox="0 0 24 24" fill="none" stroke="#fff" stroke-width="2.3" stroke-linecap="round" stroke-linejoin="round">{svg}</svg>')
F1 = 'fill="#fff" stroke="none"'
icon('play', f'<path d="M6 3.5v17l15-8.5z" fill="#fff"/>')
icon('cart', '<path d="M2 3h3l2.6 11.5h10.8L21 7H6"/><circle cx="9" cy="19" r="1.6" fill="#fff"/><circle cx="17" cy="19" r="1.6" fill="#fff"/>')
icon('bag', '<path d="M5 9a7 7 0 0 1 14 0v11H5z"/><path d="M9 3.5a3 3 0 0 1 6 0M8.500 14h7v6h-7zM9 9h6"/>')
icon('trophy', '<path d="M7 3h10v7a5 5 0 0 1-10 0zM7 5H3c0 4 1.500 5.500 4 6M17 5h4c0 4-1.500 5.500-4 6M12 15v4M8 21h8"/>')
icon('gear', '<circle cx="12" cy="12" r="3.2"/><path d="M12 2v3.500M12 18.500V22M2 12h3.500M18.500 12H22M5 5l2.400 2.400M16.600 16.600 19 19M19 5l-2.400 2.400M7.400 16.600 5 19"/><circle cx="12" cy="12" r="6.500"/>')
icon('heart', f'<path d="M12 21C4 15 2 11 2 8a5 5 0 0 1 10-1.500A5 5 0 0 1 22 8c0 3-2 7-10 13z" {F1}/>')
icon('home', '<path d="M3 11.500 12 4l9 7.500M6 10v10h12V10"/>')
icon('rifle', f'<g transform="rotate(-35 12 12)"><path d="M1 10h13V8.500h1.500V10H23v1.600h-7V13h-3l1 5h-2.500l-1-5H8l-1.500 3H1z" {F1}/></g>')
icon('launcher', f'<g transform="rotate(-35 12 12)"><path d="M0 8.500 4 10h11v-1l4-1.500 4 3.500-4 3.500-4-1.500v-1h-4l.5 4H9.500L9 12H4l-4 1.500z" {F1}/></g>')
icon('plane', f'<path d="M12 1.500c1.200 0 1.800 1.500 1.800 3.500v3.500L23 14v2.200l-9.200-2.700v4.500l3 2.200V22L12 20.800 7.200 22v-1.800l3-2.200v-4.500L1 16.200V14l9.200-5.500V5c0-2 .6-3.500 1.800-3.500z" {F1}/>')
icon('missile', f'<path d="M12 1c3 2.500 3.500 5 3.500 8v6l3.500 4v3l-4.500-2h-5L5 22v-3l3.500-4V9C8.500 6 9 3.500 12 1z" {F1}/>')
icon('skull', f'<path d="M12 2a9 9 0 0 0-9 9c0 3 1.500 5 3.500 6v4h11v-4c2-1 3.500-3 3.500-6a9 9 0 0 0-9-9zM8.500 14a2.300 2.300 0 1 1 0-4.600 2.300 2.300 0 0 1 0 4.600zm7 0a2.300 2.300 0 1 1 0-4.600 2.300 2.300 0 0 1 0 4.600z" {F1}/>')
def coin(name, a, b, t, hexa=False):
    p = '<polygon points="24,3 42,13.500 42,34.500 24,45 6,34.500 6,13.500" fill="%s" stroke="%s" stroke-width="3"/>' if hexa else '<circle cx="24" cy="24" r="20.500" fill="%s" stroke="%s" stroke-width="3.500"/>'
    open(f'{K}/ui/{name}.svg','w').write(f'<svg xmlns="http://www.w3.org/2000/svg" width="96" height="96" viewBox="0 0 48 48">{p%(a,b)}{t}</svg>')
coin('coin','#ffc93c','#b9770e','<circle cx="24" cy="24" r="14.500" fill="none" stroke="#dd9a1c" stroke-width="2"/><path d="M29.500 18.500c-1-2-3-2.800-5.500-2.800-3.200 0-5.500 1.500-5.500 4.200 0 5.500 11.200 2.700 11.200 8.300 0 2.700-2.400 4.300-5.700 4.300-3 0-5-1.200-6-3.300M24 12.500v23" fill="none" stroke="#8d5606" stroke-width="3.200" stroke-linecap="round"/>')
coin('xp','#38b6ff','#0b5f9e','<path d="M12 31l12-10 12 10M12 22l12-10 12 10" fill="none" stroke="#fff" stroke-width="4.500" stroke-linecap="round" stroke-linejoin="round"/>', True)
