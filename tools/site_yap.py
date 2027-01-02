"""Siteyi build/site klasöründe toplar: tanıtım sayfası + tarayıcı oyunu (oyna/) + indirmeler (indir/).
Önce bütün sürümler dışa aktarılmalı, ESP32 dosyaları build/esp32 içinde olmalı. Çıktı gh-pages dalına yüklenir."""
import os, shutil, subprocess, sys, zipfile
R = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'); B = R+'/build'; O = B+'/site'
subprocess.run([sys.executable, R+'/tools/web_sayfasi.py'], check=True, stdout=subprocess.DEVNULL)
shutil.rmtree(O, ignore_errors=True)
for d in ('resim', 'indir'): os.makedirs(f'{O}/{d}')
shutil.copytree(B+'/yayin', O+'/oyna')
shutil.copy(B+'/android/NukleerSavasi.apk', O+'/indir')
with zipfile.ZipFile(O+'/indir/NukleerSavasi_Windows.zip', 'w', zipfile.ZIP_DEFLATED) as z:
    for f in sorted(os.listdir(B+'/windows')): z.write(f'{B}/windows/{f}', f'NukleerSavasi/{f}')
for f in ('NukleerSavasi_amd64.deb', 'NukleerSavasi_arm64.deb', 'NukleerSavasi.dmg'): shutil.copy(f'{B}/paket/{f}', O+'/indir')  # tools/paketle.py yapar
shutil.copytree(R+'/site/esp32', O+'/esp32'); shutil.copytree(B+'/esp32', O+'/esp32', dirs_exist_ok=True)
for f in ('ui/logo.png', 'ui/icon.png', 'fonts/FiraSansCondensed-Black.ttf', 'fonts/FiraSansCondensed-Bold.ttf'): shutil.copy(f'{R}/assets/{f}', O+'/resim')
for src, dst in {'kapak': 'menu', 'harita_kasaba': 'kasaba', 'harita_col': 'col', 'harita_kar': 'kar', 'lobi': 'lobi'}.items(): shutil.copy(f'{R}/ekran_goruntuleri/{src}.jpg', f'{O}/resim/{dst}.jpg')
shutil.copy(R+'/site/tanitim.jpg', O+'/resim')
if os.path.exists(B+'/video/tanitim.mp4'): shutil.copytree(B+'/video', O+'/video')  # 40 MB: yalnız gh-pages dalında durur
else: print('UYARI: build/video/tanitim.mp4 yok, gh-pages dalındaki video/ klasörünü silme')
mb = lambda f: str(round(os.path.getsize(f'{O}/indir/{f}')/1e6))
page = open(R+'/site/index.html', encoding='utf8').read().replace('__APK__', mb('NukleerSavasi.apk')).replace('__WIN__', mb('NukleerSavasi_Windows.zip')).replace('__MAC__', mb('NukleerSavasi.dmg')).replace('__LX__', mb('NukleerSavasi_amd64.deb')).replace('__LA__', mb('NukleerSavasi_arm64.deb'))
open(O+'/index.html', 'w', encoding='utf8').write(page); open(O+'/.nojekyll', 'w').close()
for d, _, fs in os.walk(O):
    for f in fs: print(os.path.getsize(d+'/'+f)//1024, 'KB', os.path.relpath(d+'/'+f, O))
