"""Pack the rendered pickle frames into the game's boot sheet: boot_sheet.py <frames dir> <out.png>"""
import sys,glob; from PIL import Image
f=[Image.open(p) for p in sorted(glob.glob(sys.argv[1]+'/f*.png'))]; b=[i.getbbox() for i in f]
x0,y0=min(q[0] for q in b)-2,min(q[1] for q in b)-2; x1,y1=max(q[2] for q in b)+2,max(q[3] for q in b)+2; w,h=x1-x0,y1-y0
o=Image.new('RGBA',(w*8,h*((len(f)+7)//8)))
for i,im in enumerate(f): o.paste(im.crop((x0,y0,x1,y1)),(i%8*w,i//8*h))
o.save(sys.argv[2],optimize=True)
s=f[0].width; u=s/2.86; print(len(f),'frames; CELL',w,h,'FOOT',round(s/2-.13*u-x0),round(s/2+1.36*u*.98769-x0*0-y0),o.size)
