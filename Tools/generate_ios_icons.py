#!/usr/bin/env python3
"""Resize the existing Mac icon without inventing a new image or including concept artwork."""
from pathlib import Path
import json
import subprocess
import tempfile
root=Path(__file__).resolve().parents[1]
output=root/'Resources/iOSAssets.xcassets/AppIcon.appiconset'
output.mkdir(parents=True,exist_ok=True)
with tempfile.TemporaryDirectory(prefix='lingo-icon-') as temp:
 source=Path(temp)/'Source.iconset'
 subprocess.run(['iconutil','-c','iconset',str(root/'Resources/Lingoholism.icns'),'-o',str(source)],check=True)
 original=source/'icon_512x512@2x.png'
 images=[]
 for size,scales in [(20,[2,3]),(29,[2,3]),(40,[2,3]),(60,[2,3]),(1024,[1])]:
  for scale in scales:
   filename=f'Icon-{size}@{scale}x.png'
   subprocess.run(['sips','-z',str(size*scale),str(size*scale),str(original),'--out',str(output/filename)],check=True,stdout=subprocess.DEVNULL)
   images.append({'size':f'{size}x{size}','idiom':'ios-marketing' if size==1024 else 'iphone','filename':filename,'scale':f'{scale}x'})
 (output/'Contents.json').write_text(json.dumps({'images':images,'info':{'version':1,'author':'xcode'}},indent=2)+'\n')
(output.parent/'Contents.json').write_text('{"info":{"version":1,"author":"xcode"}}\n')
