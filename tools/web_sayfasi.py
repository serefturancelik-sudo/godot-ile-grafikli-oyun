"""Web derlemesini tek klasörlük yayına hazırlar: motoru 32 MB altı parçalara böler, yükleme ekranını yazar."""
import os, re, shutil, json
R = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'build'); W, O = R+'/web', R+'/yayin'
shutil.rmtree(O, ignore_errors=True); os.makedirs(O)
src = open(W+'/index.html', encoding='utf8').read()
cfg = json.loads(re.search(r'GODOT_CONFIG = (\{.*?\});', src).group(1))
for f in ('index.js', 'index.pck', 'index.audio.worklet.js', 'index.audio.position.worklet.js'): shutil.copy(f'{W}/{f}', O)
shutil.copy(R+'/../assets/ui/logo.png', O+'/logo.png')
data = open(W+'/index.wasm', 'rb').read(); step = 20*1024*1024; parts = []
for i in range(0, len(data), step):
    parts.append(f'motor{len(parts)}.bin'); open(f'{O}/{parts[-1]}', 'wb').write(data[i:i+step])
cfg.update(canvasResizePolicy=2, ensureCrossOriginIsolationHeaders=False)
total = len(data)+os.path.getsize(W+'/index.pck')
open(O+'/index.html', 'w', encoding='utf8').write('''<!DOCTYPE html>
<html lang="tr"><head><meta charset="utf-8"><title>Nükleer Savaşı</title>
<meta name="claude:search" content="Nükleer Savaşı: tarayıcıda oynanan 3B üçüncü şahıs takım savaşı oyunu, Godot ile yapıldı. Blok askerler, roketatar, hava saldırısı, silo füzesi ve sığınak. Bilgisayarda klavye ve fareyle, telefonda dokunmatik denetimlerle oynanır.">
<meta name="viewport" content="width=device-width,initial-scale=1,user-scalable=no">
<style>
html,body{margin:0;height:100%;overflow:hidden;background:#29170d;color:#ffe9c4;color-scheme:dark;font:17px/1.5 "Fira Sans Condensed","Roboto Condensed",system-ui,sans-serif;touch-action:none}
canvas{display:block;outline:none}
#load{position:fixed;inset:0;display:grid;place-content:center;justify-items:center;gap:18px;padding:20px;text-align:center;background:radial-gradient(circle at 50% 38%,#8a4a1c,#29170d 70%)}
#load img{width:min(420px,70vw,80vh);height:auto}
#bar{width:min(420px,76vw);height:16px;border:3px solid #ffc04a;border-radius:10px;overflow:hidden}
#bar i{display:block;height:100%;width:0;background:#ffc04a}
p{margin:0;max-width:60ch}
</style></head><body><canvas id="canvas" tabindex="0">Tarayıcın canvas desteklemiyor.</canvas>
<div id="load"><img src="logo.png" alt="Nükleer Savaşı"><div id="bar" role="progressbar" aria-label="Yükleniyor"><i></i></div>
<p id="msg">Yükleniyor...</p><p>Bilgisayar: WASD, fare, 1-4 silah, B mağaza. Telefon: yan çevir, sol çubukla yürü.</p></div>
<script src="index.js"></script><script>
{
const PARTS=__PARTS__,TOTAL=__TOTAL__,real=window.fetch.bind(window),$=id=>document.getElementById(id);
// Motor dosyası parçalar hâlinde sunulur; burada tek akışta birleştirilir.
window.fetch=(u,o)=>{
  if(!String(u.url||u).endsWith('index.wasm'))return real(u,o);
  const body=new ReadableStream({async start(c){try{for(const p of PARTS){const r=await real(p);if(!r.ok)throw Error(p+' '+r.status);const d=r.body.getReader();for(;;){const{done,value}=await d.read();if(done)break;c.enqueue(value)}}c.close()}catch(e){c.error(e)}}});
  return Promise.resolve(new Response(body,{headers:{'Content-Type':'application/wasm'}}));
};
const fail=e=>{$('msg').textContent='Oyun başlatılamadı: '+(e&&e.message||e)};
const missing=Engine.getMissingFeatures({threads:false});
if(missing.length)fail('tarayıcında eksik özellik var ('+missing.join(', ')+')');
else new Engine(__CFG__).startGame({onProgress:n=>{const k=Math.min(100,Math.round(n/TOTAL*100));document.querySelector('#bar i').style.width=k+'%';$('msg').textContent=k<100?'Yükleniyor... %'+k:'Savaş alanı kuruluyor...'}}).then(()=>$('load').remove(),fail);
}
</script></body></html>'''.replace('__PARTS__', json.dumps(parts)).replace('__TOTAL__', str(total)).replace('__CFG__', json.dumps(cfg)))
print(os.listdir(O))
