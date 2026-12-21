# PROTOTYPE. python grid.py <ortho prefix> '[[x, y, z], ...]': a 5 cm grid and the joints over ortho.py's renders
import sys
from PIL import Image, ImageDraw
pre=sys.argv[1]; marks=eval(sys.argv[2]) if len(sys.argv)>2 else []
ims=[]
for n,flip in (("front",True),("right",False)):
    im=Image.open(f"{pre}_{n}.png").convert("RGB"); W,H=im.size; s=H/2.0
    dr=ImageDraw.Draw(im)
    for k in range(0,41):
        g=k*0.05; y=H-int((g)*s)-0
        dr.line([(0,y),(W,y)],fill=(255,255,0) if k%2==0 else (120,120,60),width=1)
        if k%2==0: dr.text((3,y-12),f"{g:.1f}",fill=(255,255,0))
    for k in range(-13,14):
        g=k*0.05; x=W//2+int(g*s)
        dr.line([(x,0),(x,H)],fill=(0,255,255) if k%2==0 else (60,120,120),width=1)
        if k%2==0: dr.text((x+2,3),f"{-g if flip else g:.1f}",fill=(0,255,255))
    for m in marks:
        x,y,z=m; hx = x if flip else z
        X=W//2+int(hx*s); Y=H-int(y*s); dr.ellipse([X-6,Y-6,X+6,Y+6],outline=(255,0,0),width=3)
    ims.append(im)
o=Image.new("RGB",(ims[0].width*2,ims[0].height)); o.paste(ims[0],(0,0)); o.paste(ims[1],(ims[0].width,0)); o.save(f"{pre}_grid.png")
