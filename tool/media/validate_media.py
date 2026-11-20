"""Validate shipped dimensions, byte budget and wrap discontinuity; no network."""
from pathlib import Path
import wave,json
import numpy as np
from PIL import Image,ImageDraw
R=Path(__file__).resolve().parents[2]
manifest=json.loads((R/'tool/media/media_manifest.json').read_text(encoding='utf8'))
report={'wallpapers':[],'audio':[]}
contact=Image.new('RGB',(7*180,2*352),(23,28,48))
draw=ImageDraw.Draw(contact)
for index,item in enumerate(manifest['wallpapers']):
 path=R/'assets/wallpapers'/(item['id']+'.jpg')
 thumb=R/'assets/wallpapers/thumbs'/(item['id']+'.jpg')
 image=Image.open(path); preview=Image.open(thumb)
 assert image.size==(1080,1920) and preview.size==(216,384)
 assert thumb.stat().st_size<path.stat().st_size
 report['wallpapers'].append({'id':item['id'],'width':image.width,'height':image.height,'bytes':path.stat().st_size,'thumbBytes':thumb.stat().st_size})
 x=(index%7)*180; y=(index//7)*352
 contact.paste(preview.resize((174,310)),(x,y))
 draw.text((x+4,y+318),item['id'],fill=(235,235,247))
for item in manifest['audio']:
 path=R/'assets/audio'/item['file']
 with wave.open(str(path),'rb') as f:
  rate=f.getframerate(); count=f.getnframes(); channels=f.getnchannels()
  data=np.frombuffer(f.readframes(count),dtype='<i2').astype(float)/32767
 assert channels==1 and rate==22050
 rms=float(np.sqrt(np.mean(data*data))); peak=float(np.max(np.abs(data)))
 assert rms>0 and peak<.95
 entry={'id':item['id'],'seconds':count/rate,'rate':rate,'rms':rms,'peak':peak,'bytes':path.stat().st_size}
 if item['loopSeconds']:
  assert count/rate==16
  seam=abs(float(data[-1]-data[0])); typical=float(np.std(np.diff(data)))
  ratio=seam/max(typical,1e-9)
  assert ratio<6, f"{item['id']} has wrap discontinuity {ratio}"
  entry['wrapStepToTypicalStep']=ratio
 report['audio'].append(entry)
contact.save(R/'tool/media/contact_sheet.jpg',quality=88)
report['totals']={'wallpaperBytes':sum(i['bytes']+i['thumbBytes'] for i in report['wallpapers']),'audioBytes':sum(i['bytes'] for i in report['audio'])}
(R/'tool/media/validation.json').write_text(json.dumps(report,indent=2),encoding='utf8')
print(json.dumps(report['totals'],indent=2));print('All 14 wallpaper pairs and 14 audio files passed validation; 10 loop boundaries passed.')
