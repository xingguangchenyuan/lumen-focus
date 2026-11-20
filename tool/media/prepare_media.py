"""Reproducible, offline-runtime media for Lumen Focus.
Photos: Unsplash License, https://unsplash.com/license (retrieved 2026-11-19).
Original procedural gradients and sound recordings generated here: CC0-1.0.
Run with Python + numpy + Pillow. Only the optional first photo build uses network.
"""
from pathlib import Path
from concurrent.futures import ThreadPoolExecutor
from urllib.request import Request, urlopen
from io import BytesIO
import json, wave
import numpy as np
from PIL import Image, ImageOps, ImageEnhance, ImageFilter

ROOT = Path(__file__).resolve().parents[2]
WALL = ROOT / 'assets/wallpapers'
AUDIO = ROOT / 'assets/audio'
WALL.mkdir(parents=True, exist_ok=True)
(WALL / 'thumbs').mkdir(exist_ok=True)
AUDIO.mkdir(parents=True, exist_ok=True)
# CDN identifiers remain in the manifest so every shipped image has provenance.
PHOTOS = [
 ('blue_hour','photo-1475924156734-496f6cac6ec1','nature'),
 ('alpine_lake','photo-1470770841072-f978cf4d019e','nature'),
 ('misty_ridge','photo-1470071459604-3b5ec3a7fe05','nature'),
 ('starlit_peak','photo-1519681393784-d120267933ba','nature'),
 ('quiet_coast','photo-1507525428034-b723cf961d3e','nature'),
 ('forest_light','photo-1441974231531-c6227db76b6e','nature'),
 ('desert_lines','photo-1509316785289-025f5b846b35','minimal'),
 ('cloud_study','photo-1476231682828-37e571bc172f','minimal'),
 ('rainy_street','photo-1519608487953-e999c86e7455','city'),
 ('city_lights','photo-1519501025264-65ba15a82390','city'),
 ('tokyo_evening','photo-1480714378408-67cf0d13bc1b','city'),
 ('mountain_air','photo-1464822759023-fed622ff2c3b','nature'),
]

def save_image(name, image):
 image = ImageOps.fit(image.convert('RGB'), (1080, 1920), method=Image.Resampling.LANCZOS)
 image.save(WALL / (name + '.jpg'), quality=82, optimize=True, progressive=True)
 ImageOps.fit(image, (216,384), method=Image.Resampling.LANCZOS).save(WALL/'thumbs'/(name+'.jpg'), quality=72, optimize=True)

def photo(item):
 name, identifier, category = item
 dest = WALL / (name+'.jpg')
 url = f'https://images.unsplash.com/{identifier}?auto=format&fit=crop&w=1080&h=1920&q=85'
 if not dest.exists():
  data = urlopen(Request(url, headers={'User-Agent':'LumenFocusMediaBuild/1.0'}), timeout=90).read()
  image = Image.open(BytesIO(data)).convert('RGB')
  if name == 'blue_hour':
   # Split-tone the real sunset photograph: indigo sky and a warm quiet horizon.
   image = ImageOps.fit(image, (1080,1920), method=Image.Resampling.LANCZOS)
   a = np.asarray(image).astype(np.float32)/255
   h,w,_ = a.shape
   yy=np.linspace(0,1,h)[:,None,None]
   dark=np.array([.07,.09,.23])[None,None,:]
   peach=np.array([.94,.62,.48])[None,None,:]
   horizon=np.exp(-((yy-.47)/.18)**2)
   grade=dark*(1-horizon)+peach*horizon
   lum=(a*np.array([.2126,.7152,.0722])).sum(axis=2,keepdims=True)
   a=np.clip(a*.52+grade*.35+lum*.10,0,1)
   image=Image.fromarray((a*255).astype('uint8'))
  save_image(name,image)
 return {'id':name, 'category':category, 'source':url, 'license':'Unsplash License', 'licenseUrl':'https://unsplash.com/license', 'modified':name=='blue_hour'}


def gradient(name,stops):
 h,w=1920,1080
 ys=np.linspace(0,1,h)
 out=np.zeros((h,w,3),dtype=np.float32)
 for i in range(len(stops)-1):
  p,c=stops[i]; q,d=stops[i+1]
  t=np.clip((ys-p)/(q-p),0,1)
  mask=(ys>=p)&(ys<=q)
  out[mask,:,:]=(np.array(c)[None,None,:]*(1-t[mask,None,None])+np.array(d)[None,None,:]*t[mask,None,None])
 noise=np.random.default_rng(742).normal(0,.65,(h,w,1))
 save_image(name,Image.fromarray(np.clip(out+noise,0,255).astype('uint8')))
 return {'id':name,'category':'gradient','source':'tool/media/prepare_media.py','license':'CC0-1.0','modified':False}


def audio():
 sr=22050; duration=16; n=sr*duration
 rng=np.random.default_rng(1024)
 t=np.arange(n)/sr
 freq=np.fft.rfftfreq(n,1/sr)
 def noise(slope=0, high=10000, low=20):
  phase=rng.uniform(0,2*np.pi,len(freq))
  mag=np.zeros_like(freq)
  mask=(freq>=low)&(freq<=high)
  mag[mask]=np.maximum(freq[mask],1)**(-slope/2)
  z=np.fft.irfft(mag*np.exp(1j*phase),n)
  return z/(np.std(z)+1e-8)
 def pad_events(number, minhz,maxhz, length, amount=1):
  # Circular placement ensures the tail before t=0 matches the end of the file.
  z=np.zeros(n)
  for _ in range(number):
   count=int(sr*length); tt=np.arange(count)/sr
   hz=rng.uniform(minhz,maxhz)
   burst=np.sin(2*np.pi*hz*tt)*np.exp(-tt/(length/6))*np.minimum(tt/.005,1)
   start=rng.integers(n)
   np.add.at(z,(start+np.arange(count))%n,burst*amount*rng.uniform(.3,1))
  return z
 rain=noise(.15,10000,150)*.18+noise(1.4,1600,50)*.05
 ocean=noise(1.2,6500,35)*(.16+.10*np.sin(2*np.pi*3*t/duration))
 forest=noise(1.5,3500,80)*.07+pad_events(20,1700,3800,.28,.12)
 fire=noise(1.8,5000,30)*.12+pad_events(110,300,2600,.06,.28)
 wind=noise(2,3200,20)*(.14+.06*np.sin(2*np.pi*2*t/duration))
 river=noise(.5,9500,70)*.16+noise(1.8,1200,30)*.04
 # Cafe is deliberately abstract (no voices, words or copyrighted recordings).
 cafe=noise(1.6,1600,90)*.08+pad_events(38,350,1100,.16,.10)
 keyboard=noise(1.5,1800,80)*.035+pad_events(95,400,2200,.035,.35)
 brown=noise(2,9000,20)*.18
 pink=noise(1,10000,20)*.16
 def write(name,z):
  peak=np.max(np.abs(z)); z=z*min(1,.89/max(peak,1e-6))
  with wave.open(str(AUDIO/(name+'.wav')),'wb') as f:
   f.setnchannels(1); f.setsampwidth(2); f.setframerate(sr)
   f.writeframes((np.clip(z,-1,1)*32767).astype('<i2').tobytes())
 for name,z in [('rain',rain),('ocean',ocean),('forest',forest),('fire',fire),('wind',wind),('river',river),('cafe',cafe),('keyboard',keyboard),('brown',brown),('pink',pink)]:
  write(name,z)
 def tone(name,notes,seconds):
  tt=np.arange(int(sr*seconds))/sr; z=np.zeros_like(tt)
  for hz,at in notes:
   dt=np.maximum(0,tt-at)
   env=(tt>=at)*np.minimum(dt/.015,1)*np.exp(-dt/1.0)
   z+=(np.sin(2*np.pi*hz*dt)+.2*np.sin(2*np.pi*hz*2.01*dt))*env*.18
  z*=np.minimum((seconds-tt)/.15,1)
  write(name,z)
 tone('chime',[(659.25,0),(987.77,.23),(1318.5,.48)],2.8)
 tone('bell',[(880,0),(1760,0),(2637,0)],2.4)
 tone('bowl',[(220,0),(442,.02),(661,.04)],3.6)
 tt=np.arange(int(sr*.055))/sr
 write('tick',np.sin(2*np.pi*1300*tt)*np.exp(-tt*140)*.16)
 return [{'id':name,'file':name+'.wav','license':'CC0-1.0','source':'Original procedural synthesis in tool/media/prepare_media.py','loopSeconds':16 if name not in ['chime','bell','bowl','tick'] else None} for name in ['rain','ocean','forest','fire','wind','river','cafe','keyboard','brown','pink','chime','bell','bowl','tick']]

if __name__=='__main__':
 with ThreadPoolExecutor(max_workers=5) as executor:
  wallpapers=list(executor.map(photo,PHOTOS))
 wallpapers += [gradient('peach_haze',[(0,(30,39,70)),(.48,(176,137,151)),(.7,(246,191,162)),(1,(105,108,137))]),gradient('violet_tide',[(0,(25,28,65)),(.55,(98,83,131)),(1,(183,152,168))])]
 manifest={'wallpapers':wallpapers,'audio':audio()}
 (ROOT/'tool/media/media_manifest.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2),encoding='utf8')
 print(json.dumps({'wallpapers':len(wallpapers),'audio':14,'wallpaperBytes':sum(p.stat().st_size for p in WALL.rglob('*.jpg')),'audioBytes':sum(p.stat().st_size for p in AUDIO.glob('*.wav'))},indent=2))
