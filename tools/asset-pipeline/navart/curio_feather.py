"""Painted Перо Жар-птицы curio (owner 2026-11-30: the feather was a flat
orange rhombus). Draws the feather with PIL: a curved quill, soft wisps off
its lower half, a dense vane of barbs from gold at the quill to ember red at
the edge, a flame eye near the tip, an ink rim. Saves
assets/art/props/curio_zhar_pero.webp (CurioProp draws it, sprite_h tall).

    python3 tools/asset-pipeline/navart/curio_feather.py

Deterministic (fixed seed).
"""
import os
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, '..', '..', '..', 'assets', 'art', 'props', 'curio_zhar_pero.webp')
PREVIEW = '/tmp/curio_zhar_pero_preview.jpg'
import numpy as np, math
from PIL import Image, ImageDraw, ImageFilter
W,H=480,1200
S=Image.new('RGBA',(W,H),(0,0,0,0))
WS=Image.new('RGBA',(W,H),(0,0,0,0))
d=ImageDraw.Draw(WS,'RGBA')
def spine(t):  # t 0 bottom .. 1 tip
    x=W*0.46+math.sin(t*math.pi*0.85)*38-t*t*30
    y=H*0.97-t*H*0.9
    return np.array([x,y])
def tang(t):
    a,b=spine(max(t-0.002,0)),spine(min(t+0.002,1)); v=b-a; return v/np.linalg.norm(v)
def lerp(c1,c2,u): return tuple(int(c1[i]+(c2[i]-c1[i])*u) for i in range(4))
GOLD=(255,214,110,255); ORG=(255,122,30,255); RED=(178,30,14,255); DEEP=(110,14,8,255)
def barbcol(u):
    return lerp(GOLD,ORG,u/0.45) if u<0.45 else (lerp(ORG,RED,(u-0.45)/0.4) if u<0.85 else lerp(RED,DEEP,(u-0.85)/0.15))
def width(t):
    if t<0.36: return 0
    k=(t-0.36)/0.64
    return math.sin(k**0.7*math.pi)*150
rng=np.random.default_rng(7)
# loose wisps of the lower part
for t in np.linspace(0.1,0.4,46):
    for side in (1,-1):
        p0=spine(t); tg=tang(t); n=np.array([-tg[1],tg[0]])*side
        ln=80+ (t-0.1)*380 + rng.uniform(-15,15)
        pts=[]
        for u in np.linspace(0,1,14):
            q=p0+n*ln*u+tg*(ln*0.25*u)-np.array([0,-1])*(ln*0.35*u*u)
            pts.append(tuple(q))
        for j in range(len(pts)-1):
            u=j/(len(pts)-1)
            c=barbcol(0.05+0.5*u); c=(c[0],c[1],c[2],int(255*(1-u*0.45)))
            d.line([pts[j],pts[j+1]],fill=c,width=max(3,int(7*(1-u))+2))
d=ImageDraw.Draw(S,'RGBA')
# the vane: dense barbs
for t in np.linspace(0.36,0.995,700):
    w=width(t)
    for side,ws in ((1,1.0),(-1,0.82)):
        p0=spine(t); tg=tang(t); n=np.array([-tg[1],tg[0]])*side
        ln=w*ws*(1+rng.uniform(-0.03,0.03)+0.05*math.sin(t*70+side)-0.22*max(0,math.sin(t*17+side*2))**12)
        if ln<2: continue
        pts=[tuple(p0+n*ln*u+tg*(ln*0.45*u*u)) for u in np.linspace(0,1,10)]
        for j in range(len(pts)-1):
            u=j/(len(pts)-1)
            d.line([pts[j],pts[j+1]],fill=barbcol(u),width=3)
# the eye
e=spine(0.8)+np.array([4,0])
for r,c in ((70,(255,206,80,255)),(58,(255,150,30,255)),(44,(220,60,20,255)),(30,(120,20,10,255)),(18,(40,8,6,255))):
    d.ellipse([e[0]-r,e[1]-r*1.15,e[0]+r,e[1]+r*1.15],fill=c)
d.ellipse([e[0]-18,e[1]-30,e[0]-6,e[1]-16],fill=(255,250,220,230))
S=S.filter(ImageFilter.GaussianBlur(1.2))
WS=WS.filter(ImageFilter.GaussianBlur(1.0))
# the quill
q=[tuple(spine(t)) for t in np.linspace(0,0.99,120)]
for j in range(len(q)-1):
    t=j/len(q); wdt=int(14*(1-t)+3)
    d2=ImageDraw.Draw(S); d2.line([q[j],q[j+1]],fill=(14,10,8,255),width=wdt+5)
for j in range(len(q)-1):
    t=j/len(q); wdt=int(14*(1-t)+3)
    ImageDraw.Draw(S).line([q[j],q[j+1]],fill=lerp((255,244,210,255),(255,200,120,255),t),width=wdt)
# ink rim: dilate alpha
a=np.asarray(S)[...,3]
from scipy import ndimage
rim=ndimage.grey_dilation(a,size=(9,9))
out=np.zeros((H,W,4),np.uint8); out[...,:3]=(14,10,8); out[...,3]=(rim*0.85).astype(np.uint8)
base=Image.fromarray(out,'RGBA'); base.alpha_composite(WS); base.alpha_composite(S)
bb=base.getbbox(); base=base.crop(bb)
base=base.resize((base.width*360//base.height,360),Image.LANCZOS)
base.save(OUT,'WEBP',quality=92,method=6)
bg=Image.new('RGBA',base.size,(40,40,70,255)); bg.alpha_composite(base); bg.convert('RGB').save(PREVIEW)
print(base.size)
